-- LENA (nouvelle app) : après l'acceptation du commerçant, le colis est proposé à toutes les sociétés de livraison
-- qui couvrent la ville du client ; la première qui accepte le prend. Le commerçant peut toujours choisir lui-même,
-- ou régler « toujours confier à ma société habituelle ».

alter table mk.merchants add column if not exists always_preferred boolean not null default false;

create table if not exists mk.offer_declines (
  order_id uuid not null references mk.orders(id) on delete cascade,
  company_id uuid not null references mk.companies(id) on delete cascade,
  reason text,
  at timestamptz not null default now(),
  primary key (order_id, company_id)
);
alter table mk.offer_declines enable row level security;

-- Une société peut livrer ce colis : approuvée, couvre la ville, même monde (démo / réel)
create or replace function mk.company_eligible(c mk.companies, o mk.orders) returns boolean language sql stable security definer set search_path = mk, public as $$
  select c.status = 'approved'
     and (cardinality(c.governorates) = 0 or o.governorate = any(c.governorates))
     and c.is_demo = coalesce((select m.is_demo from mk.merchants m where m.id = o.merchant_id), false)
$$;

-- Dès que la commande attend une société : société habituelle (si réglé) ou proposition à toutes
create or replace function mk.trg_order_offer() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; c mk.companies; n int := 0;
begin
  select * into m from mk.merchants where id = new.merchant_id;
  if m.always_preferred and m.preferred_company is not null then
    select * into c from mk.companies where id = m.preferred_company;
    if c.id is not null and mk.company_eligible(c, new) then
      update mk.orders set company_id = c.id, driver_id = null, status = 'assigned_company', updated_at = now() where id = new.id;
      perform mk.event(new.id, 'assigned_company', 'system', c.name || ' (société habituelle)');
      perform mk.notify(c.owner_id, 'parcel_new', jsonb_build_object('order_id', new.id, 'number', new.number, 'governorate', new.governorate));
      perform mk.notify(new.client_id, 'order_status', jsonb_build_object('order_id', new.id, 'number', new.number, 'status', 'assigned_company'));
      return null;
    end if;
  end if;
  for c in select x.* from mk.companies x where mk.company_eligible(x, new) loop
    perform mk.notify(c.owner_id, 'parcel_offer', jsonb_build_object('order_id', new.id, 'number', new.number,
      'governorate', new.governorate, 'city', new.city, 'merchant', m.name));
    n := n + 1;
  end loop;
  perform mk.event(new.id, 'offered', 'system', n || ' société(s)');
  if n = 0 then
    perform mk.notify_admins('offer_declined_all', jsonb_build_object('order_id', new.id, 'number', new.number, 'governorate', new.governorate));
  end if;
  return null;
end $$;
drop trigger if exists mk_orders_offer on mk.orders;
create trigger mk_orders_offer after update of status on mk.orders for each row
  when (new.status = 'awaiting_assignment' and old.status is distinct from 'awaiting_assignment')
  execute function mk.trg_order_offer();

-- Société : colis disponibles
create or replace function public.mk_company_offers() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare c mk.companies;
begin
  select * into c from mk.companies where id = mk.my_company('manager');
  if c.id is null then raise exception 'Réservé au responsable de la société.'; end if;
  if c.status <> 'approved' then return '[]'::jsonb; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'merchant', m.name, 'merchant_address', m.address,
      'merchant_governorate', m.governorate, 'governorate', o.governorate, 'city', o.city, 'cod', o.cod_expected, 'fee', o.delivery_fee,
      'items', jsonb_array_length(coalesce(o.items, '[]'::jsonb)), 'waiting_since', o.updated_at,
      'price', coalesce((c.prices->>o.governorate)::numeric, (c.prices->>'default')::numeric)) order by o.updated_at), '[]')
    from mk.orders o join mk.merchants m on m.id = o.merchant_id
   where o.status = 'awaiting_assignment' and mk.company_eligible(c, o)
     and not exists (select 1 from mk.offer_declines d where d.order_id = o.id and d.company_id = c.id));
end $$;

create or replace function public.mk_company_take(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare c mk.companies; o mk.orders;
begin
  select * into c from mk.companies where id = mk.my_company('manager');
  if c.id is null then raise exception 'Réservé au responsable de la société.'; end if;
  if c.status <> 'approved' then raise exception 'Votre société doit être approuvée.'; end if;
  select * into o from mk.orders where id = p_id for update;
  if o.id is null then raise exception 'Colis introuvable.'; end if;
  if o.status <> 'awaiting_assignment' then raise exception 'Ce colis a déjà été pris par une autre société.'; end if;
  if not mk.company_eligible(c, o) then raise exception 'Cette société ne livre pas à % .', o.governorate; end if;
  update mk.orders set company_id = c.id, driver_id = null, status = 'assigned_company', updated_at = now() where id = p_id;
  perform mk.event(p_id, 'assigned_company', 'company', c.name);
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'parcel_taken', jsonb_build_object('order_id', p_id, 'number', o.number, 'company', c.name));
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'assigned_company'));
end $$;

create or replace function public.mk_company_decline(p_id uuid, p_reason text) returns void language plpgsql security definer set search_path = mk, public as $$
declare c mk.companies; o mk.orders;
begin
  select * into c from mk.companies where id = mk.my_company('manager');
  if c.id is null then raise exception 'Réservé au responsable de la société.'; end if;
  select * into o from mk.orders where id = p_id;
  if o.id is null or o.status <> 'awaiting_assignment' then raise exception 'Colis introuvable.'; end if;
  insert into mk.offer_declines (order_id, company_id, reason) values (p_id, c.id, left(btrim(coalesce(p_reason, '')), 200))
  on conflict (order_id, company_id) do nothing;
  perform mk.event(p_id, 'offer_declined', 'company', c.name || coalesce(' : ' || nullif(btrim(p_reason), ''), ''));
  if not exists (select 1 from mk.companies x where mk.company_eligible(x, o)
                  and not exists (select 1 from mk.offer_declines d where d.order_id = o.id and d.company_id = x.id)) then
    perform mk.notify_admins('offer_declined_all', jsonb_build_object('order_id', p_id, 'number', o.number, 'governorate', o.governorate));
    perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'offer_declined_all', jsonb_build_object('order_id', p_id, 'number', o.number, 'governorate', o.governorate));
  end if;
end $$;

-- Tableau de bord société : nombre de colis disponibles
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_company_dashboard()'::regprocedure);
  n := replace(d, '''drivers'', (select coalesce(jsonb_agg(',
    '''offers'', (select count(*) from mk.orders o, mk.companies c where c.id = mk.my_company(''manager'') and o.status = ''awaiting_assignment''
                   and mk.company_eligible(c, o) and not exists (select 1 from mk.offer_declines d where d.order_id = o.id and d.company_id = c.id)),
    ''drivers'', (select coalesce(jsonb_agg(');
  if n = d then raise exception 'company_dashboard: motif introuvable'; end if;
  execute n;
end $$;

-- Commerçant : société habituelle
create or replace function public.mk_merchant_companies() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where id = mk.my_merchant();
  if m.id is null then raise exception 'Inscrivez d''abord votre boutique.'; end if;
  return jsonb_build_object('preferred', m.preferred_company, 'always', m.always_preferred,
    'companies', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone, 'governorates', c.governorates,
        'price', (c.prices->>'default')::numeric,
        'delivered', (select count(*) from mk.orders x where x.company_id = c.id and x.status = 'delivered')) order by c.name), '[]')
      from mk.companies c where c.status = 'approved' and c.is_demo = m.is_demo));
end $$;

create or replace function public.mk_merchant_company_pref(p_company uuid, p_always boolean) returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where id = mk.my_merchant();
  if m.id is null then raise exception 'Inscrivez d''abord votre boutique.'; end if;
  if p_company is not null and not exists (select 1 from mk.companies c where c.id = p_company and c.status = 'approved' and c.is_demo = m.is_demo) then
    raise exception 'Choisissez une société approuvée.';
  end if;
  update mk.merchants set preferred_company = p_company, always_preferred = coalesce(p_always, false) and p_company is not null where id = m.id;
end $$;

do $$ declare f text; begin
  foreach f in array array['public.mk_company_offers()', 'public.mk_company_take(uuid)', 'public.mk_company_decline(uuid, text)',
    'public.mk_merchant_companies()', 'public.mk_merchant_company_pref(uuid, boolean)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function mk.trg_order_offer() from public, anon, authenticated;
revoke all on function mk.company_eligible(mk.companies, mk.orders) from public, anon, authenticated;
