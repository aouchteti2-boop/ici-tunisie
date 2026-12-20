-- LENA (nouvelle app) : conditions commerçant vérifiées, accord de vente pour l'achat depuis un lien,
-- raison du refus envoyée à la société, journal automatique de toutes les actions admin.
-- ------------------------------------------------------------------ 12. Conditions LENA pour les commerçants (texte + liste vérifiée par l'admin)
alter table mk.merchants add column if not exists terms_version int;
alter table mk.merchants add column if not exists terms_accepted_at timestamptz;
alter table mk.merchants add column if not exists checks jsonb not null default '{}'::jsonb;

insert into mk.settings (key, value) values ('merchant_terms', jsonb_build_object('version', 1,
  'text', 'En vendant sur LENA, le commerçant s''engage à : vendre des produits réels, conformes aux photos et à la description ; indiquer le vrai prix et le vrai stock ; confirmer ou refuser chaque commande rapidement ; préparer le colis et le remettre à la société de livraison choisie dans LENA (pas de livraison par ses propres moyens) ; accepter les retours prévus par l''accord de vente ; payer la commission LENA ; respecter les clients. LENA peut suspendre une boutique qui ne respecte pas ces conditions.',
  'conditions', jsonb_build_array('Pièce d''identité (CIN) du responsable', 'Patente ou registre de commerce', 'Adresse réelle vérifiée', 'Téléphone joignable (appel fait)', 'Photos réelles des produits', 'Accepte la livraison par une société LENA', 'Accepte la commission LENA')))
on conflict (key) do nothing;

create or replace function public.mk_terms() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('merchant', (select value from mk.settings where key = 'merchant_terms'),
                            'sale', (select value from mk.settings where key = 'agreement_terms'))
$$;

create or replace function public.mk_merchant_accept_terms(p_version int) returns void language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); v int := ((select value from mk.settings where key = 'merchant_terms')->>'version')::int;
begin
  if mid is null then raise exception 'Inscrivez d''abord votre boutique.'; end if;
  if p_version is distinct from v then raise exception 'Les conditions ont changé. Relisez-les.'; end if;
  update mk.merchants set terms_version = v, terms_accepted_at = now() where id = mid;
  insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', mid, 'terms_accepted', 'v' || v, auth.uid());
end $$;

create or replace function public.mk_admin_merchant_checks(p_id uuid, p_checks jsonb) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if jsonb_typeof(p_checks) <> 'object' then raise exception 'Valeur invalide.'; end if;
  update mk.merchants set checks = p_checks, updated_at = now() where id = p_id;
  if not found then raise exception 'Commerçant introuvable.'; end if;
end $$;

create or replace function public.mk_admin_terms_save(p_kind text, p_value jsonb) returns int language plpgsql security definer set search_path = mk, public as $$
declare k text := case p_kind when 'merchant' then 'merchant_terms' when 'sale' then 'agreement_terms' end; v int;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if k is null or jsonb_typeof(p_value) <> 'object' then raise exception 'Réglage invalide.'; end if;
  v := coalesce(((select value from mk.settings where key = k)->>'version')::int, 0) + 1;
  insert into mk.settings (key, value) values (k, p_value || jsonb_build_object('version', v))
  on conflict (key) do update set value = excluded.value;
  return v;
end $$;

-- Pas d'acceptation sans les conditions acceptées et toutes les vérifications cochées ; admin_merchants montre tout
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_admin_merchant_review(uuid, text, text, text, date)'::regprocedure);
  n := replace(d, '  update mk.merchants set status = p_status, verification = p_verification,',
    '  if p_status = ''approved'' and m.status <> ''approved'' then
    if m.terms_version is distinct from ((select value from mk.settings where key = ''merchant_terms'')->>''version'')::int then
      raise exception ''Le commerçant doit d''''abord accepter les conditions LENA.'';
    end if;
    if exists (select 1 from jsonb_array_elements_text((select value from mk.settings where key = ''merchant_terms'')->''conditions'') c
                where coalesce((m.checks->>c)::boolean, false) = false) then
      raise exception ''Cochez toutes les conditions avant d''''accepter.'';
    end if;
  end if;
  update mk.merchants set status = p_status, verification = p_verification,');
  if n = d then raise exception 'merchant_review: motif introuvable'; end if;
  execute n;

  d := pg_get_functiondef('public.mk_me()'::regprocedure);
  n := replace(d, '''subscribed_until'', m.subscribed_until) from mk.merchants m where m.owner_id',
    '''subscribed_until'', m.subscribed_until, ''terms_version'', m.terms_version, ''closed_until'', m.closed_until, ''closed_note'', m.closed_note) from mk.merchants m where m.owner_id');
  if n = d then raise exception 'mk_me merchant: motif introuvable'; end if;
  execute n;
end $$;

create or replace function public.mk_admin_merchant_terms(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select jsonb_build_object('terms_version', m.terms_version, 'terms_accepted_at', m.terms_accepted_at, 'checks', m.checks,
            'current', (select value from mk.settings where key = 'merchant_terms')) from mk.merchants m where m.id = p_id);
end $$;

-- ------------------------------------------------------------------ 13. Achat depuis un lien : accord de vente gardé avec la demande
alter table mk.product_requests add column if not exists agreement jsonb;

create or replace function mk.trg_request_agreement() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare terms jsonb := coalesce((select value from mk.settings where key = 'agreement_terms'), '{}');
begin
  if tg_op = 'INSERT' then
    new.agreement := jsonb_build_object('terms', terms, 'accepted_at', now(), 'item', new.title, 'link', new.link, 'shop', new.shop_name,
      'qty', new.qty, 'options', new.options, 'price', new.price, 'delivery_fee', new.delivery_fee, 'address', new.address, 'city', new.city);
  elsif new.status = 'confirmed' and old.status is distinct from 'confirmed' then
    new.agreement := coalesce(old.agreement, '{}') || jsonb_build_object('final_total', new.final_total, 'confirmed_at', now(), 'delivery_fee', new.delivery_fee);
  end if;
  return new;
end $$;
drop trigger if exists mk_requests_agreement on mk.product_requests;
create trigger mk_requests_agreement before insert or update of status on mk.product_requests for each row execute function mk.trg_request_agreement();

-- ------------------------------------------------------------------ 14. Refus à la livraison : la société reçoit aussi la raison
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_driver_step(uuid, text, text, numeric, text, text)'::regprocedure);
  n := replace(d, 'perform mk.notify((select owner_id from mk.companies where id = o.company_id), ''order_status'', jsonb_build_object(''order_id'', p_id, ''number'', o.number, ''status'', nxt));',
                  'perform mk.notify((select owner_id from mk.companies where id = o.company_id), ''order_status'', jsonb_build_object(''order_id'', p_id, ''number'', o.number, ''status'', nxt, ''reason'', p_reason));');
  if n = d then raise exception 'driver_step: motif introuvable'; end if;
  execute n;
end $$;

-- ------------------------------------------------------------------ 15. Chaque action de l'administration est gardée dans le journal LENA
do $$
declare r record; d text; n text; args text;
begin
  for r in select p.oid, p.proname, p.proargnames, p.pronargs from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where s.nspname = 'public' and p.proname like 'mk_admin_%' and p.provolatile = 'v' and p.prolang = (select oid from pg_language where lanname = 'plpgsql')
              and p.proname not in ('mk_admin_support_thread') loop
    d := pg_get_functiondef(r.oid);
    continue when d like '%mk.alog(%';
    select coalesce(string_agg(format('%L, %I', a, a), ', '), '') into args
      from unnest(r.proargnames[1:r.pronargs]) a where a like 'p\_%' and a not in ('p_image', 'p_checks', 'p_value', 'p_platform');
    n := regexp_replace(d, E'\nbegin\n', format(E'\nbegin\n  perform mk.alog(%L, %L, null, left(jsonb_build_object(%s)::text, 480));\n',
                        replace(r.proname, 'mk_admin_', ''), 'admin', args));
    if n = d then raise exception 'journal: % sans begin', r.proname; end if;
    execute n;
  end loop;
end $$;

do $$ declare f text; begin
  foreach f in array array['public.mk_merchant_accept_terms(int)', 'public.mk_admin_merchant_checks(uuid, jsonb)', 'public.mk_admin_terms_save(text, jsonb)', 'public.mk_admin_merchant_terms(uuid)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
grant execute on function public.mk_terms() to anon, authenticated;
revoke all on function mk.trg_request_agreement() from public, anon, authenticated;
