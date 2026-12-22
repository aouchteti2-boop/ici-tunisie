-- Automatisations du commerçant : « quand … et si … alors … ».
-- Déclencheurs : nouvelle commande, stock bas, colis refusé par le client.
-- Actions : prévenir l'équipe, accepter ou refuser la commande, masquer le produit.
-- Les événements sont mis en file par des déclencheurs, puis traités chaque minute par mk.rules_tick()
-- (accepter/refuser passe par mk_merchant_decide, avec les mêmes contrôles que dans l'application).

create table if not exists mk.merchant_rules (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  name text not null,
  trigger text not null check (trigger in ('order_new', 'stock_low', 'order_refused')),
  cond jsonb not null default '{}',
  action text not null check (action in ('notify', 'auto_accept', 'auto_reject', 'hide_product')),
  params jsonb not null default '{}',
  active boolean not null default true,
  runs int not null default 0,
  last_run_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists mk_merchant_rules_m on mk.merchant_rules (merchant_id, trigger) where active;
create table if not exists mk.rule_queue (
  id bigserial primary key,
  merchant_id uuid not null,
  trigger text not null,
  ref uuid not null,
  created_at timestamptz not null default now(),
  done_at timestamptz
);
create index if not exists mk_rule_queue_todo on mk.rule_queue (id) where done_at is null;
create table if not exists mk.rule_runs (
  id bigserial primary key,
  rule_id uuid references mk.merchant_rules(id) on delete cascade,
  merchant_id uuid not null,
  ref uuid,
  ok boolean not null default true,
  note text,
  created_at timestamptz not null default now()
);
create index if not exists mk_rule_runs_m on mk.rule_runs (merchant_id, id desc);
alter table mk.merchant_rules enable row level security;
alter table mk.rule_queue enable row level security;
alter table mk.rule_runs enable row level security;
revoke all on mk.merchant_rules, mk.rule_queue, mk.rule_runs from anon, authenticated;

-- File d'attente : seulement si la boutique a au moins une règle active pour ce déclencheur
create or replace function mk.trg_rules_orders() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare k text;
begin
  k := case when tg_op = 'INSERT' and new.status = 'pending_merchant' then 'order_new'
            when tg_op = 'UPDATE' and new.status = 'refused' and old.status is distinct from 'refused' then 'order_refused' end;
  if k is not null and exists (select 1 from mk.merchant_rules r where r.merchant_id = new.merchant_id and r.trigger = k and r.active) then
    insert into mk.rule_queue (merchant_id, trigger, ref) values (new.merchant_id, k, new.id);
  end if;
  return null;
end $$;
drop trigger if exists mk_rules_orders on mk.orders;
create trigger mk_rules_orders after insert or update of status on mk.orders for each row execute function mk.trg_rules_orders();

create or replace function mk.trg_rules_products() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.stock < old.stock and new.active
     and exists (select 1 from mk.merchant_rules r where r.merchant_id = new.merchant_id and r.trigger = 'stock_low' and r.active
                   and new.stock <= coalesce((r.cond->>'stock_at_most')::int, 3) and old.stock > coalesce((r.cond->>'stock_at_most')::int, 3)) then
    insert into mk.rule_queue (merchant_id, trigger, ref) values (new.merchant_id, 'stock_low', new.id);
  end if;
  return null;
end $$;
drop trigger if exists mk_rules_products on mk.products;
create trigger mk_rules_products after update of stock on mk.products for each row execute function mk.trg_rules_products();

-- Texte avec {number}, {total}, {customer}, {governorate}, {product}, {stock}
create or replace function mk.rule_text(tpl text, v jsonb) returns text language plpgsql immutable as $$
declare k text; s text := coalesce(tpl, '');
begin
  for k in select jsonb_object_keys(v) loop s := replace(s, '{' || k || '}', coalesce(v->>k, '')); end loop;
  return s;
end $$;

create or replace function mk.rules_tick() returns int language plpgsql security definer set search_path = mk, public as $$
declare q mk.rule_queue; r mk.merchant_rules; o mk.orders; p mk.products; m mk.merchants; v jsonb; ok boolean; note text; n int := 0;
        refusals int; decided boolean; u uuid; c jsonb;
begin
  for q in select * from mk.rule_queue where done_at is null order by id limit 200 for update skip locked loop
    select * into m from mk.merchants where id = q.merchant_id;
    o := null; p := null; decided := false;
    if q.trigger in ('order_new', 'order_refused') then
      select * into o from mk.orders where id = q.ref;
      refusals := (select count(*) from mk.orders x where o.phone8 is not null and x.phone8 = o.phone8 and x.status = 'refused' and x.id <> o.id);
      v := jsonb_build_object('number', o.number, 'total', o.total, 'customer', o.customer_name, 'governorate', o.governorate, 'refusals', refusals);
    else
      select * into p from mk.products where id = q.ref;
      v := jsonb_build_object('product', p.name, 'stock', p.stock);
    end if;
    if m.id is not null and (o.id is not null or p.id is not null) then
      for r in select * from mk.merchant_rules where merchant_id = q.merchant_id and trigger = q.trigger and active order by created_at loop
        c := r.cond;
        -- Conditions
        if o.id is not null then
          if c ? 'min_total' and o.total < (c->>'min_total')::numeric then continue; end if;
          if c ? 'max_total' and o.total > (c->>'max_total')::numeric then continue; end if;
          if jsonb_typeof(c->'governorates') = 'array' and jsonb_array_length(c->'governorates') > 0
             and not (c->'governorates' ? coalesce(o.governorate, '')) then continue; end if;
          if c ? 'min_refusals' and refusals < (c->>'min_refusals')::int then continue; end if;
          if c ? 'max_refusals' and refusals > (c->>'max_refusals')::int then continue; end if;
        end if;
        if p.id is not null and p.stock > coalesce((c->>'stock_at_most')::int, 3) then continue; end if;
        ok := true; note := null;
        begin
          if r.action = 'notify' then
            for u in select m.owner_id union select mm.user_id from mk.merchant_members mm where mm.merchant_id = m.id and mm.active and mm.role in ('manager', 'orders', 'stock')
                       and (q.trigger <> 'stock_low' or mm.role in ('manager', 'stock')) and (q.trigger = 'stock_low' or mm.role in ('manager', 'orders')) loop
              perform mk.notify(u, 'rule_alert', jsonb_build_object('rule', r.name, 'order_id', o.id, 'product_id', p.id,
                'message', left(mk.rule_text(coalesce(nullif(r.params->>'message', ''), r.name), v), 300)));
            end loop;
            note := 'notify';
          elsif r.action in ('auto_accept', 'auto_reject') then
            if decided or o.status <> 'pending_merchant' then continue; end if;
            perform set_config('request.jwt.claims', json_build_object('sub', m.owner_id, 'role', 'authenticated')::text, true);
            perform set_config('lena.source', 'systeme', true);
            perform public.mk_merchant_decide(o.id, r.action = 'auto_accept',
              case when r.action = 'auto_reject' then coalesce(nullif(r.params->>'reason', ''), 'Commande refusée automatiquement par la boutique.') end);
            perform set_config('request.jwt.claims', '', true);
            decided := true; note := r.action;
          elsif r.action = 'hide_product' and p.id is not null then
            perform set_config('lena.source', 'systeme', true);
            update mk.products set active = false, updated_at = now() where id = p.id and active;
            note := 'hide_product';
          else
            continue;
          end if;
        exception when others then
          ok := false; note := left(sqlerrm, 300);
          perform set_config('request.jwt.claims', '', true);
          perform mk.notify(m.owner_id, 'rule_alert', jsonb_build_object('rule', r.name, 'order_id', o.id, 'error', true,
            'message', left('« ' || r.name || ' » : ' || sqlerrm, 300)));
        end;
        insert into mk.rule_runs (rule_id, merchant_id, ref, ok, note) values (r.id, m.id, q.ref, ok, note);
        update mk.merchant_rules set runs = runs + 1, last_run_at = now() where id = r.id;
        n := n + 1;
      end loop;
    end if;
    update mk.rule_queue set done_at = now() where id = q.id;
  end loop;
  delete from mk.rule_queue where done_at < now() - interval '7 days';
  delete from mk.rule_runs where created_at < now() - interval '90 days';
  return n;
end $$;
revoke all on function mk.rules_tick() from public, anon, authenticated;

-- Règles du commerçant (propriétaire seulement)
create or replace function public.mk_merchant_rules() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  return jsonb_build_object(
    'rules', (select coalesce(jsonb_agg(to_jsonb(r) - 'merchant_id' order by r.created_at), '[]') from mk.merchant_rules r where r.merchant_id = m),
    'runs', (select coalesce(jsonb_agg(jsonb_build_object('rule', r.name, 'ok', x.ok, 'note', x.note, 'at', x.created_at, 'ref', x.ref) order by x.id desc), '[]')
               from (select * from mk.rule_runs where merchant_id = m order by id desc limit 30) x left join mk.merchant_rules r on r.id = x.rule_id),
    'governorates', (select coalesce(jsonb_agg(distinct o.governorate), '[]') from mk.orders o where o.merchant_id = m and o.governorate is not null));
end $$;

create or replace function public.mk_merchant_rule_save(p_id uuid, p_name text, p_trigger text, p_cond jsonb, p_action text, p_params jsonb, p_active boolean)
returns uuid language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant(); c jsonb := '{}'; pa jsonb := '{}'; rid uuid; g jsonb;
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  if coalesce(btrim(p_name), '') = '' then raise exception 'Donnez un nom à la règle.'; end if;
  if p_trigger not in ('order_new', 'stock_low', 'order_refused') or p_action not in ('notify', 'auto_accept', 'auto_reject', 'hide_product') then
    raise exception 'Règle invalide.';
  end if;
  if p_action in ('auto_accept', 'auto_reject') and p_trigger <> 'order_new' then raise exception 'Accepter ou refuser se fait seulement sur une nouvelle commande.'; end if;
  if p_action = 'hide_product' and p_trigger <> 'stock_low' then raise exception 'Masquer un produit se fait seulement quand le stock est bas.'; end if;
  if p_action = 'auto_reject' and coalesce((p_cond->>'min_refusals')::int, 0) < 1 and not (p_cond ? 'min_total' or p_cond ? 'max_total' or jsonb_array_length(coalesce(p_cond->'governorates', '[]')) > 0) then
    raise exception 'Un refus automatique doit avoir au moins une condition.';
  end if;
  -- Conditions gardées : nombres positifs et liste de gouvernorats
  if (p_cond->>'min_total') ~ '^\d+(\.\d+)?$' then c := c || jsonb_build_object('min_total', (p_cond->>'min_total')::numeric); end if;
  if (p_cond->>'max_total') ~ '^\d+(\.\d+)?$' then c := c || jsonb_build_object('max_total', (p_cond->>'max_total')::numeric); end if;
  if (p_cond->>'min_refusals') ~ '^\d{1,2}$' then c := c || jsonb_build_object('min_refusals', (p_cond->>'min_refusals')::int); end if;
  if (p_cond->>'max_refusals') ~ '^\d{1,2}$' then c := c || jsonb_build_object('max_refusals', (p_cond->>'max_refusals')::int); end if;
  if (p_cond->>'stock_at_most') ~ '^\d{1,4}$' then c := c || jsonb_build_object('stock_at_most', (p_cond->>'stock_at_most')::int); end if;
  if jsonb_typeof(p_cond->'governorates') = 'array' then
    select coalesce(jsonb_agg(left(x, 40)), '[]') into g from (select distinct jsonb_array_elements_text(p_cond->'governorates') x limit 24) s;
    c := c || jsonb_build_object('governorates', g);
  end if;
  if coalesce(btrim(p_params->>'message'), '') <> '' then pa := pa || jsonb_build_object('message', left(btrim(p_params->>'message'), 240)); end if;
  if coalesce(btrim(p_params->>'reason'), '') <> '' then pa := pa || jsonb_build_object('reason', left(btrim(p_params->>'reason'), 240)); end if;
  if p_id is null then
    if (select count(*) from mk.merchant_rules where merchant_id = m) >= 20 then raise exception 'Maximum 20 règles.'; end if;
    insert into mk.merchant_rules (merchant_id, name, trigger, cond, action, params, active)
      values (m, left(btrim(p_name), 80), p_trigger, c, p_action, pa, coalesce(p_active, true)) returning merchant_rules.id into rid;
  else
    update mk.merchant_rules set name = left(btrim(p_name), 80), trigger = p_trigger, cond = c, action = p_action, params = pa,
      active = coalesce(p_active, active), updated_at = now() where merchant_rules.id = p_id and merchant_id = m returning merchant_rules.id into rid;
    if rid is null then raise exception 'Règle introuvable.'; end if;
  end if;
  return rid;
end $$;

create or replace function public.mk_merchant_rule_delete(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  delete from mk.merchant_rules where id = p_id and merchant_id = m;
  if not found then raise exception 'Règle introuvable.'; end if;
end $$;

revoke all on function public.mk_merchant_rules(), public.mk_merchant_rule_save(uuid, text, text, jsonb, text, jsonb, boolean), public.mk_merchant_rule_delete(uuid) from public, anon;
grant execute on function public.mk_merchant_rules(), public.mk_merchant_rule_save(uuid, text, text, jsonb, text, jsonb, boolean), public.mk_merchant_rule_delete(uuid) to authenticated;

select cron.schedule('lena-mk-rules', '* * * * *', 'select mk.rules_tick()');

-- Correctif 176 : mk.notify ajoute déjà le préfixe « mk_ »
do $do$
declare r record; d text;
begin
  for r in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('mk_merchant_team_add', 'mk_merchant_team_update') loop
    d := pg_get_functiondef(r.oid);
    if position('''mk_team_' in d) > 0 then execute replace(d, '''mk_team_', '''team_'); end if;
  end loop;
end $do$;
