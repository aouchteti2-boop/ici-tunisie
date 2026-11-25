-- 036 — Modules par catégorie : chaque type de commerce n'affiche que ce qui a du sens
--   ex. Lavage auto : réservation (pas de commande) ; Café : commande ; Pharmacie : appel + itinéraire.
-- L'admin peut changer le tableau dans le site (Catégories). Les règles sont aussi vérifiées côté serveur.
-- Peut être relancé sans risque.

alter table public.categories add column if not exists allow_orders boolean not null default true;
alter table public.categories add column if not exists allow_bookings boolean not null default true;
alter table public.categories add column if not exists allow_delivery boolean not null default true;

-- Valeurs de départ (seulement la première fois : on ne réécrit pas les choix de l'admin)
do $$
begin
  if not exists (select 1 from public.app_settings where key = 'category_modules_seeded') then
    update public.categories set
      allow_orders = slug not in ('lavage-auto', 'coiffure', 'pharmacies'),
      allow_bookings = slug in ('lavage-auto', 'coiffure', 'restaurants', 'cafes', 'autres-commerces'),
      allow_delivery = slug in ('restaurants', 'boulangeries', 'patisseries', 'epiceries', 'supermarches',
                                'fruits-legumes', 'boucheries', 'poissonneries', 'fleuristes', 'librairies',
                                'quincaillerie', 'telephonie', 'vetements', 'autres-commerces')
     where kind = 'commerce';
    insert into public.app_settings (key, value) values ('category_modules_seeded', 'true'::jsonb)
      on conflict (key) do nothing;
  end if;
end $$;

-- Ce qu'un commerce peut proposer : au moins une de ses catégories l'autorise
create or replace function public.commerce_capabilities(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'orders',   coalesce(bool_or(c.allow_orders), true),
    'bookings', coalesce(bool_or(c.allow_bookings), true),
    'delivery', coalesce(bool_or(c.allow_delivery), true))
    from public.professional_categories pc
    join public.categories c on c.id = pc.category_id and c.kind = 'commerce'
   where pc.user_id = p_commerce
$$;
revoke execute on function public.commerce_capabilities(uuid) from public;
grant execute on function public.commerce_capabilities(uuid) to anon, authenticated;

-- Contrôles serveur : une commande / une réservation / une livraison refusée si la catégorie ne la permet pas
create or replace function public.trg_check_commerce_order_module() returns trigger
language plpgsql security definer set search_path = public as $$
declare caps jsonb := public.commerce_capabilities(new.commerce_id);
begin
  if not (caps->>'orders')::boolean then
    raise exception 'Ce commerce ne prend pas de commandes en ligne. Appelez-le ou passez sur place.';
  end if;
  if new.fulfillment = 'delivery' and not (caps->>'delivery')::boolean then
    raise exception 'La livraison n''est pas proposée pour ce type de commerce.';
  end if;
  return new;
end $$;
drop trigger if exists check_commerce_order_module on public.commerce_orders;
create trigger check_commerce_order_module before insert on public.commerce_orders
  for each row execute function public.trg_check_commerce_order_module();

create or replace function public.trg_check_commerce_booking_module() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not (public.commerce_capabilities(new.commerce_id)->>'bookings')::boolean then
    raise exception 'Ce commerce ne prend pas de réservations.';
  end if;
  return new;
end $$;
drop trigger if exists check_commerce_booking_module on public.commerce_bookings;
create trigger check_commerce_booking_module before insert on public.commerce_bookings
  for each row execute function public.trg_check_commerce_booking_module();

-- Admin : changer les modules d'une catégorie
create or replace function public.admin_set_category_modules(p_id uuid, p_orders boolean, p_bookings boolean, p_delivery boolean)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('catalog');
  update categories
     set allow_orders = coalesce(p_orders, allow_orders),
         allow_bookings = coalesce(p_bookings, allow_bookings),
         allow_delivery = coalesce(p_delivery, allow_delivery) and coalesce(p_orders, allow_orders)
   where id = p_id;
  if not found then raise exception 'Catégorie introuvable.'; end if;
  perform public.admin_log(a, 'category_modules', 'category', p_id::text,
    jsonb_build_object('orders', p_orders, 'bookings', p_bookings, 'delivery', p_delivery));
  return 'ok';
end $$;
revoke execute on function public.admin_set_category_modules(uuid, boolean, boolean, boolean) from public, anon;
grant execute on function public.admin_set_category_modules(uuid, boolean, boolean, boolean) to authenticated;

-- La liste admin des catégories renvoie aussi les modules
create or replace function public.admin_list_categories() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('catalog', false);
  return jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'slug', c.slug, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'icon', c.icon, 'image_path', c.image_path,
        'sort_order', c.sort_order, 'is_active', c.is_active, 'kind', c.kind,
        'allow_orders', c.allow_orders, 'allow_bookings', c.allow_bookings, 'allow_delivery', c.allow_delivery,
        'pros', (select count(*) from professional_categories pc where pc.category_id = c.id),
        'documents', coalesce((select jsonb_agg(r.document_code) from category_document_requirements r where r.category_id = c.id), '[]'::jsonb),
        'subcategories', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name_fr', s.name_fr, 'name_ar', s.name_ar,
                            'sort_order', s.sort_order, 'is_active', s.is_active) order by s.sort_order, s.name_fr)
                            from subcategories s where s.category_id = c.id), '[]'::jsonb)
      ) order by c.kind desc, c.sort_order, c.name_fr) from categories c), '[]'::jsonb),
    'document_types', coalesce((select jsonb_agg(to_jsonb(d) order by d.sort_order) from document_types d), '[]'::jsonb)
  );
end $$;

-- Réservations de produits arrivées à échéance : traitées toutes les 10 minutes (le stock revient)
do $$
begin
  create extension if not exists pg_cron;
  begin
    perform cron.unschedule('houmti-expire-product-reservations');
  exception when others then null;
  end;
  perform cron.schedule('houmti-expire-product-reservations', '*/10 * * * *',
                        'select public.expire_commerce_product_reservations()');
exception when others then
  raise notice 'pg_cron indisponible : lancer expire_commerce_product_reservations() à la main.';
end $$;

-- Les fiches publiques suivent aussi les modules : pas de livraison / réservation si la catégorie ne les permet pas
create or replace function public.commerce_order_info(p_commerce uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare result jsonb; caps jsonb := public.commerce_capabilities(p_commerce);
begin
  if auth.uid() is null or not public.pro_is_public_commerce(p_commerce) then
    raise exception 'Boutique indisponible.';
  end if;
  select jsonb_build_object(
      'business_name', p.business_name,
      'orders_enabled', (caps->>'orders')::boolean,
      'delivery_enabled', coalesce(d.enabled, false) and (caps->>'delivery')::boolean,
      'delivery_fee', coalesce(d.delivery_fee, 0),
      'minimum_order', coalesce(d.minimum_order, 0),
      'zones', to_jsonb(coalesce(d.zones, '{}'::text[]))
    ) into result
    from public.professional_profiles p
    left join public.commerce_delivery_settings d on d.commerce_id = p.user_id
   where p.user_id = p_commerce;
  return result;
end $$;

create or replace function public.commerce_booking_info(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('accepts', p.accepts_bookings and public.pro_is_public(p.user_id)
                                       and (public.commerce_capabilities(p.user_id)->>'bookings')::boolean,
                            'minutes', p.booking_minutes, 'capacity', p.booking_capacity)
    from professional_profiles p where p.user_id = p_commerce and p.account_kind = 'commerce'
$$;
