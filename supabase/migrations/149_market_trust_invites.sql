-- 149 : ce que LENA apporte au commerçant et à la société de livraison, engagement des sociétés,
--       invitation d'un commerçant par un client (achat par lien) et vente garantie.

-- ============ Engagement des sociétés de livraison
insert into mk.settings (key, value) values ('company_terms', jsonb_build_object('version', 1,
  'text', 'En travaillant avec LENA, la société de livraison s''engage à : prendre en charge les colis acceptés et les livrer dans les délais ; '
    || 'vérifier le code de livraison, prendre la photo et la signature du client ; enregistrer chaque refus ou absence dans l''application (jamais en dehors) ; '
    || 'attendre la réponse du client quand le commerçant fait une offre ; remettre l''argent encaissé au commerçant avec un reçu ; '
    || 'aider LENA à appliquer ses règles (litiges, preuves, retours). En échange, la société reçoit des colis de tous les commerçants LENA, partout en Tunisie. '
    || 'LENA peut suspendre une société qui ne respecte pas ces règles.',
  'conditions', jsonb_build_array('Registre de commerce / patente', 'Responsable joignable', 'Livreurs inscrits dans l''application', 'Accepte les règles de preuve (code, photo, signature)', 'Reçu pour chaque remise d''argent')))
on conflict (key) do nothing;

alter table mk.companies add column if not exists terms_version int;
alter table mk.companies add column if not exists terms_accepted_at timestamptz;

create or replace function public.mk_company_accept_terms(p_version int) returns void language plpgsql security definer set search_path = mk, public as $$
declare cid uuid := mk.my_company('manager'); v int := ((select value from mk.settings where key = 'company_terms')->>'version')::int;
begin
  if cid is null then raise exception 'Réservé aux sociétés de livraison.'; end if;
  if p_version is distinct from v then raise exception 'Les conditions ont changé : relisez-les.'; end if;
  update mk.companies set terms_version = v, terms_accepted_at = now() where id = cid;
  perform mk.alog('company_terms', 'company', cid::text, 'v' || v);
end $$;

create or replace function public.mk_terms() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('merchant', (select value from mk.settings where key = 'merchant_terms'),
                            'sale', (select value from mk.settings where key = 'agreement_terms'),
                            'company', (select value from mk.settings where key = 'company_terms'))
$$;

do $$ declare d text; begin
  d := pg_get_functiondef('public.mk_admin_terms_save(text, jsonb)'::regprocedure);
  if position('when ''company'' then' in d) = 0 then
    if position('when ''sale'' then ''agreement_terms'' end' in d) = 0 then raise exception 'mk_admin_terms_save : motif introuvable'; end if;
    execute replace(d, 'when ''sale'' then ''agreement_terms'' end', 'when ''sale'' then ''agreement_terms'' when ''company'' then ''company_terms'' end');
  end if;
  d := pg_get_functiondef('public.mk_me()'::regprocedure);
  if position('''terms_version'', c.terms_version' in d) = 0 then
    if position('''review_note'', c.review_note) from mk.companies c' in d) = 0 then raise exception 'mk_me : motif introuvable'; end if;
    execute replace(d, '''review_note'', c.review_note) from mk.companies c', '''review_note'', c.review_note, ''terms_version'', c.terms_version) from mk.companies c');
  end if;
end $$;

-- ============ Ce que LENA apporte (90 derniers jours)
create or replace function public.mk_merchant_benefits() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); since timestamptz := now() - interval '90 days'; r jsonb; plat numeric;
begin
  if mid is null then raise exception 'Réservé aux commerçants.'; end if;
  select jsonb_build_object(
      'orders', count(*),
      'delivered', count(*) filter (where status = 'delivered'),
      'refused', count(*) filter (where status in ('refused', 'failed', 'returning', 'returned')),
      'collected', coalesce(sum(total) filter (where status = 'delivered'), 0),
      'clients', count(distinct coalesce(phone8, client_id::text)),
      'returning_clients', (select count(*) from (select coalesce(phone8, client_id::text) k from mk.orders
                                where merchant_id = mid and status = 'delivered' group by 1 having count(*) >= 2) z))
    into r from mk.orders where merchant_id = mid and created_at > since;
  select round(100.0 * count(*) filter (where status in ('refused', 'failed', 'returning', 'returned')) / nullif(count(*) filter (where status in ('delivered', 'refused', 'failed', 'returning', 'returned')), 0), 1)
    into plat from mk.orders where created_at > since;
  return r || jsonb_build_object(
    'refused_pct', round(100.0 * (r->>'refused')::numeric / nullif((r->>'delivered')::numeric + (r->>'refused')::numeric, 0), 1),
    'platform_refused_pct', plat,
    'reliable_clients', (select count(distinct o.client_id) from mk.orders o where o.merchant_id = mid and o.created_at > since
                          and mk.refusal_count(o.client_id, o.phone8) = 0
                          and exists (select 1 from mk.orders x where x.client_id = o.client_id and x.status = 'delivered')),
    'risky_blocked', (select count(*) from mk.orders o where o.merchant_id = mid and o.created_at > since and mk.refusal_count(o.client_id, o.phone8) > 0),
    'rescued', (select count(*) from mk.rescue_offers ro join mk.orders o on o.id = ro.order_id where o.merchant_id = mid and ro.status = 'accepted' and ro.created_at > since),
    'disputes_solved', (select count(*) from mk.disputes d join mk.orders o on o.id = d.order_id where o.merchant_id = mid and d.status = 'resolved' and d.created_at > since),
    'companies', (select count(*) from mk.companies where status = 'approved'));
end $$;

create or replace function public.mk_company_benefits() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare cid uuid := mk.my_company('manager'); since timestamptz := now() - interval '90 days';
begin
  if cid is null then raise exception 'Réservé aux sociétés de livraison.'; end if;
  return (select jsonb_build_object(
      'parcels', count(*),
      'delivered', count(*) filter (where status = 'delivered'),
      'fees', coalesce(sum(delivery_fee) filter (where status = 'delivered'), 0),
      'cod', coalesce(sum(cod_collected) filter (where status = 'delivered'), 0),
      'merchants', count(distinct merchant_id),
      'governorates', count(distinct governorate),
      'rescued', (select count(*) from mk.rescue_offers ro join mk.orders o on o.id = ro.order_id where o.company_id = cid and ro.status = 'accepted' and ro.created_at > since),
      'shops_on_lena', (select count(*) from mk.merchants where status = 'approved'))
    from mk.orders where company_id = cid and created_at > since);
end $$;

-- ============ Invitation d'un commerçant par un client (achat par lien)
alter table mk.product_requests add column if not exists merchant_id uuid references mk.merchants(id) on delete set null;

create table if not exists mk.merchant_invites (
  code text primary key,
  request_id uuid not null references mk.product_requests(id) on delete cascade,
  created_by uuid not null,
  shop_name text,
  opened_at timestamptz,
  merchant_id uuid references mk.merchants(id) on delete set null,
  joined_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists mk_invites_request on mk.merchant_invites (request_id);
alter table mk.merchant_invites enable row level security;

create or replace function public.mk_request_invite(p_request uuid) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests; c text;
begin
  select * into r from mk.product_requests where id = p_request and client_id = auth.uid();
  if r.id is null then raise exception 'Demande introuvable.'; end if;
  if r.status not in ('open', 'found') then raise exception 'Étape impossible pour cette demande.'; end if;
  select code into c from mk.merchant_invites where request_id = r.id;
  if c is null then
    c := upper(substr(md5(random()::text || r.id::text || clock_timestamp()::text), 1, 8));
    insert into mk.merchant_invites (code, request_id, created_by, shop_name) values (c, r.id, auth.uid(), r.shop_name);
  end if;
  return jsonb_build_object('code', c, 'shop', r.shop_name, 'title', r.title);
end $$;

-- Public (le commerçant n'a pas encore de compte) : aucune donnée personnelle du client
create or replace function public.mk_invite_info(p_code text) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare i mk.merchant_invites; r mk.product_requests;
begin
  select * into i from mk.merchant_invites where code = upper(btrim(coalesce(p_code, '')));
  if i.code is null then return null; end if;
  select * into r from mk.product_requests where id = i.request_id;
  update mk.merchant_invites set opened_at = coalesce(opened_at, now()) where code = i.code;
  return jsonb_build_object('code', i.code, 'shop', i.shop_name, 'title', r.title, 'image', r.image, 'price', r.price, 'qty', r.qty,
    'governorate', r.governorate, 'joined', i.merchant_id is not null, 'status', r.status,
    'shops', (select count(*) from mk.merchants where status = 'approved'), 'companies', (select count(*) from mk.companies where status = 'approved'));
end $$;

create or replace function public.mk_invite_claim(p_code text) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare i mk.merchant_invites; mid uuid := mk.my_merchant(); r mk.product_requests; mname text;
begin
  if mid is null then raise exception 'Créez d''abord votre boutique.'; end if;
  select * into i from mk.merchant_invites where code = upper(btrim(coalesce(p_code, ''))) for update;
  if i.code is null then raise exception 'Invitation introuvable.'; end if;
  if i.merchant_id is not null and i.merchant_id <> mid then raise exception 'Invitation déjà utilisée.'; end if;
  if i.merchant_id is null then
    update mk.merchant_invites set merchant_id = mid, joined_at = now() where code = i.code;
    update mk.product_requests set merchant_id = mid, updated_at = now() where id = i.request_id returning * into r;
    select name into mname from mk.merchants where id = mid;
    perform mk.notify(r.client_id, 'invite_joined', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit'), 'shop', mname));
    perform mk.notify_admins('invite_joined', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit'), 'shop', mname));
  end if;
  return jsonb_build_object('request_id', i.request_id);
end $$;

-- Commerçant : demandes des clients qui l'ont invité
create or replace function public.mk_merchant_invited_requests() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'title', r.title, 'link', r.link, 'image', r.image, 'price', r.price, 'qty', r.qty,
      'options', r.options, 'note', r.note, 'city', r.city, 'governorate', r.governorate, 'status', r.status, 'final_total', r.final_total,
      'delivery_fee', r.delivery_fee, 'created_at', r.created_at) order by r.created_at desc), '[]')
    from mk.product_requests r where r.merchant_id = mk.my_merchant()
$$;

create or replace function public.mk_merchant_request_confirm(p_id uuid, p_total numeric, p_note text default null) returns void language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests; mid uuid := mk.my_merchant();
begin
  if mid is null or not exists (select 1 from mk.merchants where id = mid and status = 'approved') then raise exception 'Boutique pas encore validée par LENA.'; end if;
  if coalesce(p_total, 0) <= 0 then raise exception 'Indiquez le total final à payer à la livraison.'; end if;
  update mk.product_requests set status = 'confirmed', final_total = p_total, admin_note = coalesce(left(nullif(btrim(p_note), ''), 500), admin_note), updated_at = now()
   where id = p_id and merchant_id = mid and status in ('open', 'found') returning * into r;
  if r.id is null then raise exception 'Demande introuvable.'; end if;
  perform mk.notify(r.client_id, 'request_confirmed', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit'), 'total', r.final_total, 'note', r.admin_note));
  perform mk.notify_admins('request_confirmed', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit'), 'total', r.final_total));
end $$;

-- Demandes du client : savoir si la boutique a rejoint LENA
do $$ declare d text; begin
  d := pg_get_functiondef('public.mk_my_requests()'::regprocedure);
  if position('''merchant_id'', r.merchant_id' in d) = 0 then
    if position('''agreement'', r.agreement)' in d) = 0 then raise exception 'mk_my_requests : motif introuvable'; end if;
    execute replace(d, '''agreement'', r.agreement)', '''agreement'', r.agreement, ''merchant_id'', r.merchant_id)');
  end if;
end $$;

-- ============ Droits
do $$ declare f text; begin
  foreach f in array array['public.mk_company_accept_terms(int)', 'public.mk_merchant_benefits()', 'public.mk_company_benefits()',
    'public.mk_request_invite(uuid)', 'public.mk_invite_claim(text)', 'public.mk_merchant_invited_requests()', 'public.mk_merchant_request_confirm(uuid, numeric, text)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function public.mk_invite_info(text) from public;
grant execute on function public.mk_invite_info(text) to anon, authenticated;
