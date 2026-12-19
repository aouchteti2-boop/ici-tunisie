-- LENA : appel obligatoire (nouveau client / grosse commande), enlèvement des retours par le livreur,
-- stock et photo par variante, position du livreur en direct le jour de la livraison.

-- ================================================================ 5. Appel obligatoire avant d'accepter
create or replace function mk.trg_call_required() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare on_ boolean := coalesce((select (value->>'call_required')::boolean from mk.settings where key = 'protection'), true);
        lim numeric := mk.setting_num('protection', 'call_above', 150);
        first_order boolean;
begin
  if not on_ or old.status <> 'pending_merchant' or new.status not in ('accepted', 'awaiting_assignment') then return new; end if;
  if exists (select 1 from mk.accounts where user_id = new.client_id and phone_checked_at is not null) then return new; end if;
  first_order := not exists (select 1 from mk.orders x where x.client_id = new.client_id and x.status = 'delivered' and x.id <> new.id);
  if first_order or new.total >= lim then
    raise exception 'Appelez d''abord le client pour confirmer la commande (%). Puis appuyez sur « Numéro confirmé ».',
      case when first_order then 'nouveau client' else 'commande de ' || new.total || ' DT' end;
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_call_required on mk.orders;
create trigger mk_orders_call_required before update of status on mk.orders for each row execute function mk.trg_call_required();

-- ================================================================ 7. Retour : la société envoie un livreur chercher le colis chez le client
create or replace function public.mk_company_return_dispatch(p_id uuid, p_driver uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; cid uuid := mk.my_company('manager');
begin
  select * into o from mk.orders where id = p_id and company_id = cid for update;
  if o.id is null then raise exception 'Colis introuvable.'; end if;
  if o.status <> 'returning' then raise exception 'Ce colis n''est pas en retour.'; end if;
  if not exists (select 1 from mk.company_members where company_id = cid and user_id = p_driver and role = 'driver' and active) then raise exception 'Livreur introuvable.'; end if;
  update mk.orders set driver_id = p_driver, updated_at = now() where id = p_id;
  perform mk.event(p_id, 'return_dispatched', 'company', (select name from mk.company_members where company_id = cid and user_id = p_driver));
  perform mk.notify(p_driver, 'return_pickup', jsonb_build_object('order_id', p_id, 'number', o.number, 'address', o.address, 'governorate', o.governorate));
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'return_dispatched'));
end $$;

create or replace function public.mk_driver_return_picked(p_id uuid, p_proof text) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_id and driver_id = auth.uid() for update;
  if o.id is null then raise exception 'Colis introuvable.'; end if;
  if o.status <> 'returning' then raise exception 'Ce colis n''est pas en retour.'; end if;
  if exists (select 1 from mk.order_events where order_id = p_id and status = 'return_picked') then raise exception 'Déjà récupéré.'; end if;
  perform mk.event(p_id, 'return_picked', 'driver', p_proof);
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'return_picked'));
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'return_picked'));
end $$;

-- ================================================================ 9. Stock et photo par variante
-- variants = [{"label": "M / Rouge", "price": 45, "stock": 3, "image": "chemin"}] ; "stock" absent = pas de stock par variante
create or replace function mk.variant_add(p_items jsonb, p_sign int) returns void language plpgsql security definer set search_path = mk, public as $$
declare it jsonb;
begin
  for it in select * from jsonb_array_elements(p_items) loop
    if nullif(it->>'variant', '') is null then continue; end if;
    update mk.products p set variants = (
      select jsonb_agg(case when v->>'label' = it->>'variant' and v ? 'stock'
                            then jsonb_set(v, '{stock}', to_jsonb(greatest(0, coalesce((v->>'stock')::int, 0) + p_sign * (it->>'qty')::int)))
                            else v end order by ord)
        from jsonb_array_elements(p.variants) with ordinality x(v, ord))
     where p.id = (it->>'product_id')::uuid and jsonb_array_length(p.variants) > 0;
  end loop;
end $$;

-- Stock du produit = somme des variantes quand elles ont un stock
create or replace function mk.trg_products_variant_stock() returns trigger language plpgsql as $$
begin
  if jsonb_typeof(new.variants) = 'array' and exists (select 1 from jsonb_array_elements(new.variants) v where v ? 'stock') then
    new.stock := (select coalesce(sum(greatest(0, coalesce((v->>'stock')::int, 0))), 0) from jsonb_array_elements(new.variants) v where v ? 'stock');
  end if;
  return new;
end $$;
drop trigger if exists mk_products_variant_stock on mk.products;
create trigger mk_products_variant_stock before insert or update on mk.products for each row execute function mk.trg_products_variant_stock();

-- À la commande : la variante doit avoir assez de stock
create or replace function mk.trg_orders_variant_check() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare it jsonb; s int;
begin
  for it in select * from jsonb_array_elements(new.items) loop
    if nullif(it->>'variant', '') is null then continue; end if;
    select (v->>'stock')::int into s from mk.products p, jsonb_array_elements(p.variants) v
     where p.id = (it->>'product_id')::uuid and v->>'label' = it->>'variant' and v ? 'stock' limit 1;
    if s is not null and s < (it->>'qty')::int then
      raise exception 'Stock insuffisant pour « % (%) » : il en reste %.', it->>'name', it->>'variant', s;
    end if;
  end loop;
  return new;
end $$;
drop trigger if exists mk_orders_variant_check on mk.orders;
create trigger mk_orders_variant_check before insert on mk.orders for each row execute function mk.trg_orders_variant_check();

-- Acceptée : stock de la variante réservé ; annulée après acceptation : rendu (et stock produit rendu si l'admin annule)
create or replace function mk.trg_orders_variant_move() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare it jsonb;
begin
  if old.status = 'pending_merchant' and new.status in ('accepted', 'awaiting_assignment') then
    perform mk.variant_add(new.items, -1);
  elsif new.status = 'cancelled' and old.status in ('accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver') then
    perform mk.variant_add(new.items, 1);
    if new.reason = 'admin' then
      for it in select * from jsonb_array_elements(new.items) loop
        update mk.products set stock = stock + (it->>'qty')::int, sold = greatest(0, sold - (it->>'qty')::int) where id = (it->>'product_id')::uuid;
      end loop;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_variant_move on mk.orders;
create trigger mk_orders_variant_move after update of status on mk.orders for each row when (new.status is distinct from old.status) execute function mk.trg_orders_variant_move();

create or replace function mk.trg_orders_variant_restock() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if old.restocked_at is null and new.restocked_at is not null then perform mk.variant_add(new.items, 1); end if;
  return new;
end $$;
drop trigger if exists mk_orders_variant_restock on mk.orders;
create trigger mk_orders_variant_restock after update of restocked_at on mk.orders for each row execute function mk.trg_orders_variant_restock();

-- ================================================================ 11. Position du livreur en direct (jour de livraison seulement)
create table if not exists mk.driver_locations (
  driver_id uuid primary key references auth.users(id) on delete cascade,
  lat double precision not null, lng double precision not null,
  at timestamptz not null default now()
);
alter table mk.driver_locations enable row level security;

create or replace function public.mk_driver_location(p_lat double precision, p_lng double precision) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if not exists (select 1 from mk.company_members where user_id = auth.uid() and role = 'driver' and active) then raise exception 'Réservé aux livreurs.'; end if;
  if p_lat not between -90 and 90 or p_lng not between -180 and 180 then raise exception 'Position invalide.'; end if;
  insert into mk.driver_locations (driver_id, lat, lng, at) values (auth.uid(), p_lat, p_lng, now())
  on conflict (driver_id) do update set lat = excluded.lat, lng = excluded.lng, at = now();
end $$;

create or replace function public.mk_driver_location_stop() returns void language sql security definer set search_path = mk, public as $$
  delete from mk.driver_locations where driver_id = auth.uid()
$$;

-- Le client (et le commerçant, la société, l'admin) voient le livreur seulement pendant la livraison, position de moins de 15 min
create or replace function public.mk_order_live(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders; v text; l mk.driver_locations;
begin
  v := (public.mk_order(p_order))->>'viewer';
  select * into o from mk.orders where id = p_order;
  if v is null or o.id is null or o.driver_id is null or o.status not in ('picked_up', 'in_transit', 'out_for_delivery', 'returning') then return null; end if;
  select * into l from mk.driver_locations where driver_id = o.driver_id and at > now() - interval '15 minutes';
  if l.driver_id is null then return null; end if;
  return jsonb_build_object('lat', l.lat, 'lng', l.lng, 'at', l.at);
end $$;

do $$ declare f text; begin
  foreach f in array array['public.mk_company_return_dispatch(uuid, uuid)', 'public.mk_driver_return_picked(uuid, text)',
    'public.mk_driver_location(double precision, double precision)', 'public.mk_driver_location_stop()', 'public.mk_order_live(uuid)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function mk.variant_add(jsonb, int) from public, anon, authenticated;
