-- LENA (nouvelle app) : index des clés étrangères, limites anti-abus, ménage quotidien.

-- 1. Index sur toutes les clés étrangères du schéma mk qui n'en ont pas
do $$
declare r record;
begin
  for r in
    select c.conrelid::regclass as tbl, cl.relname as tname, c.conkey,
           (select string_agg(quote_ident(a.attname), ', ' order by k.ord) from unnest(c.conkey) with ordinality k(n, ord)
              join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.n) as cols,
           (select string_agg(a.attname, '_' order by k.ord) from unnest(c.conkey) with ordinality k(n, ord)
              join pg_attribute a on a.attrelid = c.conrelid and a.attnum = k.n) as colnames
      from pg_constraint c
      join pg_class cl on cl.oid = c.conrelid
      join pg_namespace n on n.oid = c.connamespace
     where c.contype = 'f' and n.nspname = 'mk'
       and not exists (select 1 from pg_index i where i.indrelid = c.conrelid
                         and (i.indkey::int2[])[0:array_length(c.conkey, 1) - 1] = c.conkey)
  loop
    execute format('create index if not exists %I on %s (%s)', left('mk_fk_' || r.tname || '_' || r.colnames, 63), r.tbl, r.cols);
  end loop;
end $$;

-- 2. Limiteur générique (par utilisateur, par action)
create table if not exists mk.throttle_hits (
  user_id uuid not null,
  key text not null,
  at timestamptz not null default now()
);
create index if not exists mk_throttle_hits_lookup on mk.throttle_hits (user_id, key, at);
alter table mk.throttle_hits enable row level security;
revoke all on mk.throttle_hits from anon, authenticated;

create or replace function mk.throttle(p_key text, p_max int, p_window interval) returns void
language plpgsql security definer set search_path = mk, public as $$
declare u uuid := auth.uid(); n int;
begin
  if u is null or mk.is_admin() then return; end if;
  select count(*) into n from mk.throttle_hits where user_id = u and key = p_key and at > now() - p_window;
  if n >= p_max then
    raise exception 'Trop de tentatives. Réessayez dans quelques minutes.';
  end if;
  insert into mk.throttle_hits (user_id, key) values (u, p_key);
end $$;
revoke all on function mk.throttle(text, int, interval) from public, anon, authenticated;

-- Injecte un appel au début d'une fonction plpgsql (une seule fois)
create or replace function mk.tmp164_inject(p_fn regprocedure, p_line text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(p_fn);
begin
  if position(p_line in d) > 0 then return; end if;
  if position(E'\nbegin\n' in d) = 0 then raise exception 'pas de begin dans %', p_fn; end if;
  d := regexp_replace(d, E'\nbegin\n', E'\nbegin\n' || p_line || E'\n');
  execute d;
end $$;

select mk.tmp164_inject('public.mk_report(text,uuid,text,text,text)'::regprocedure,
  '  perform mk.throttle(''report'', 6, interval ''10 minutes'');');
select mk.tmp164_inject('public.mk_place_order(uuid,jsonb,uuid,text,text,text)'::regprocedure,
  '  if not exists (select 1 from mk.orders where client_key = p_client_key and client_id = auth.uid()) then perform mk.throttle(''order'', 15, interval ''10 minutes''); end if;');

-- Codes promo : la vérification est une fonction SQL « stable » ; on l'enveloppe pour compter les essais
do $$
begin
  if to_regprocedure('mk.promo_check_core(uuid,text,numeric)') is null then
    alter function public.mk_promo_check(uuid, text, numeric) set schema mk;
    alter function mk.mk_promo_check(uuid, text, numeric) rename to promo_check_core;
  end if;
end $$;
create or replace function public.mk_promo_check(p_merchant uuid, p_code text, p_subtotal numeric) returns jsonb
language plpgsql security definer set search_path = mk, public as $$
begin
  perform mk.throttle('promo', 20, interval '10 minutes');
  -- Un code refusé ne lève pas d'erreur : sinon l'essai ne serait pas compté (annulation de la transaction)
  begin
    return mk.promo_check_core(p_merchant, p_code, p_subtotal);
  exception when others then
    return jsonb_build_object('error', sqlerrm);
  end;
end $$;
revoke all on function mk.promo_check_core(uuid, text, numeric) from public, anon, authenticated;
grant execute on function public.mk_promo_check(uuid, text, numeric) to anon, authenticated;

-- 3. Commandes en cours : plafond par client (en plus des 8 commandes / jour déjà en place)
update mk.settings set value = value || '{"max_open_orders": 6}' where key = 'protection' and not value ? 'max_open_orders';

do $$
declare d text := pg_get_functiondef('mk.trg_order_guard()'::regprocedure);
  marker text := '  if lim > 0 and new.phone8 is not null and not coalesce(m.is_demo, false) then';
  add text := $a$  if new.client_id is not null and not coalesce(m.is_demo, false) and coalesce((pr->>'max_open_orders')::int, 6) > 0
     and (select count(*) from mk.orders o where o.client_id = new.client_id
            and o.status in ('pending_merchant', 'accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery'))
         >= coalesce((pr->>'max_open_orders')::int, 6) then
    raise exception 'Vous avez déjà % commandes en cours. Attendez qu''une commande soit livrée avant d''en passer une nouvelle.', coalesce((pr->>'max_open_orders')::int, 6);
  end if;
$a$;
begin
  if position('max_open_orders' in d) > 0 then return; end if;
  if position(marker in d) = 0 then raise exception 'repère introuvable dans trg_order_guard'; end if;
  execute replace(d, marker, add || marker);
end $$;

drop function mk.tmp164_inject(regprocedure, text);

-- 4. Ménage quotidien : historique des tâches, compteurs, visiteurs anonymes inactifs
create or replace function mk.housekeeping() returns jsonb
language plpgsql security definer set search_path = mk, public as $$
declare n_cron int; n_thr int; n_anon int := 0; u record; r record; used boolean; refs jsonb := '[]';
begin
  with d as (delete from cron.job_run_details where end_time < now() - interval '14 days' returning 1) select count(*) into n_cron from d;
  with d as (delete from mk.throttle_hits where at < now() - interval '1 day' returning 1) select count(*) into n_thr from d;

  -- Toutes les colonnes qui peuvent pointer vers un compte : clés étrangères vers auth.users + colonnes « utilisateur » connues
  select coalesce(jsonb_agg(distinct jsonb_build_object('t', t, 'c', c)), '[]') into refs from (
    select c.conrelid::regclass::text t, a.attname::text c
      from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
     where c.contype = 'f' and c.confrelid = 'auth.users'::regclass and c.connamespace <> 'auth'::regnamespace
    union
    select format('%I.%I', table_schema, table_name), column_name::text
      from information_schema.columns
     where table_schema in ('public', 'mk') and data_type = 'uuid'
       and column_name in ('user_id', 'client_id', 'owner_id', 'reporter', 'author', 'sender', 'created_by', 'opened_by', 'driver_id', 'by_user', 'referred_by')
       and (table_schema, table_name) in (select schemaname, tablename from pg_tables)
  ) x;

  for u in select id from auth.users
            where is_anonymous and created_at < now() - interval '30 days'
              and coalesce(last_sign_in_at, created_at) < now() - interval '30 days'
            limit 500
  loop
    used := false;
    for r in select value->>'t' t, value->>'c' c from jsonb_array_elements(refs) loop
      execute format('select exists (select 1 from %s where %I = $1)', r.t, r.c) into used using u.id;
      exit when used;
    end loop;
    if not used then
      delete from auth.users where id = u.id;
      n_anon := n_anon + 1;
    end if;
  end loop;
  return jsonb_build_object('cron_rows', n_cron, 'throttle_rows', n_thr, 'anonymous_users', n_anon);
end $$;
revoke all on function mk.housekeeping() from public, anon, authenticated;

select cron.unschedule('lena-mk-housekeeping') where exists (select 1 from cron.job where jobname = 'lena-mk-housekeeping');
select cron.schedule('lena-mk-housekeeping', '47 3 * * *', 'select mk.housekeeping()');
