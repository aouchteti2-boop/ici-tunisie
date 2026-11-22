-- Commandes, livraison, coupons et fidélité des commerces.
-- À exécuter après 025_commerce_products_invoices.sql.

create table if not exists public.commerce_delivery_settings (
  commerce_id uuid primary key references public.professional_profiles(user_id) on delete cascade,
  enabled boolean not null default false,
  delivery_fee numeric(12, 3) not null default 0 check (delivery_fee >= 0),
  minimum_order numeric(12, 3) not null default 0 check (minimum_order >= 0),
  zones text[] not null default '{}',
  updated_at timestamptz not null default now()
);
alter table public.commerce_delivery_settings enable row level security;
drop policy if exists "livraison: lecture par le commerçant" on public.commerce_delivery_settings;
create policy "livraison: lecture par le commerçant" on public.commerce_delivery_settings
  for select to authenticated using (commerce_id = auth.uid());

create table if not exists public.commerce_coupons (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  code text not null check (code ~ '^[A-Z0-9_-]{3,24}$'),
  discount_type text not null check (discount_type in ('percent', 'fixed')),
  discount_value numeric(12, 3) not null check (discount_value > 0),
  minimum_subtotal numeric(12, 3) not null default 0 check (minimum_subtotal >= 0),
  max_uses integer check (max_uses is null or max_uses > 0),
  uses integer not null default 0 check (uses >= 0),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (commerce_id, code),
  check (discount_type <> 'percent' or discount_value <= 100),
  check (ends_at > starts_at)
);
alter table public.commerce_coupons enable row level security;
drop policy if exists "coupons: lecture par le commerçant" on public.commerce_coupons;
create policy "coupons: lecture par le commerçant" on public.commerce_coupons
  for select to authenticated using (commerce_id = auth.uid());

create sequence if not exists public.commerce_order_number_seq;
create table if not exists public.commerce_orders (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default (
    'C-' || to_char(now(), 'YYYY') || '-' ||
    lpad(nextval('public.commerce_order_number_seq')::text, 6, '0')
  ),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  seller_name text not null,
  customer_name text not null check (char_length(btrim(customer_name)) between 1 and 120),
  customer_phone text not null check (char_length(btrim(customer_phone)) between 1 and 30),
  fulfillment text not null check (fulfillment in ('pickup', 'delivery')),
  delivery_zone text,
  delivery_address text,
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  subtotal numeric(12, 3) not null check (subtotal >= 0),
  coupon_code text,
  discount numeric(12, 3) not null default 0 check (discount >= 0),
  delivery_fee numeric(12, 3) not null default 0 check (delivery_fee >= 0),
  total numeric(12, 3) not null check (total >= 0),
  points_earned integer not null default 0 check (points_earned >= 0),
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'preparing', 'ready', 'completed', 'rejected', 'cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (fulfillment = 'pickup' and delivery_zone is null and delivery_address is null and delivery_fee = 0)
    or (fulfillment = 'delivery' and delivery_zone is not null and delivery_address is not null)
  )
);
create index if not exists commerce_orders_merchant_idx
  on public.commerce_orders (commerce_id, created_at desc);
create index if not exists commerce_orders_client_idx
  on public.commerce_orders (client_id, created_at desc);
alter table public.commerce_orders enable row level security;
drop policy if exists "commandes: lecture par les parties" on public.commerce_orders;
create policy "commandes: lecture par les parties" on public.commerce_orders
  for select to authenticated using (client_id = auth.uid() or commerce_id = auth.uid());

create table if not exists public.commerce_loyalty_accounts (
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  points integer not null default 0 check (points >= 0),
  updated_at timestamptz not null default now(),
  primary key (commerce_id, client_id)
);
alter table public.commerce_loyalty_accounts enable row level security;
drop policy if exists "fidélité: lecture par le client" on public.commerce_loyalty_accounts;
create policy "fidélité: lecture par le client" on public.commerce_loyalty_accounts
  for select to authenticated using (client_id = auth.uid());

create or replace function public.set_commerce_delivery_settings(
  p_enabled boolean,
  p_delivery_fee numeric,
  p_minimum_order numeric,
  p_zones text[]
) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  clean_zones text[];
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id = uid and account_kind = 'commerce' and status = 'approved'
  ) then
    raise exception 'Réservé aux commerçants approuvés.';
  end if;
  if coalesce(p_delivery_fee, -1) < 0 or coalesce(p_minimum_order, -1) < 0 then
    raise exception 'Les frais et le minimum doivent être positifs ou nuls.';
  end if;
  if coalesce(cardinality(p_zones), 0) > 20 then raise exception 'Maximum 20 zones de livraison.'; end if;

  select coalesce(array_agg(trim(z) order by lower(trim(z))), '{}'::text[])
    into clean_zones
    from unnest(coalesce(p_zones, '{}'::text[])) as zones(z)
   where trim(z) <> '';
  if exists (
    select lower(z) from unnest(clean_zones) as zones(z)
     group by lower(z) having count(*) > 1
  ) then
    raise exception 'Les zones de livraison ne doivent pas être en double.';
  end if;
  if exists (select 1 from unnest(clean_zones) as zones(z) where char_length(z) > 80) then
    raise exception 'Une zone ne peut pas dépasser 80 caractères.';
  end if;
  if coalesce(p_enabled, false) and cardinality(clean_zones) = 0 then
    raise exception 'Ajoutez au moins une zone avant d''activer la livraison.';
  end if;

  insert into public.commerce_delivery_settings
    (commerce_id, enabled, delivery_fee, minimum_order, zones, updated_at)
  values (uid, coalesce(p_enabled, false), p_delivery_fee, p_minimum_order, clean_zones, now())
  on conflict (commerce_id) do update
    set enabled = excluded.enabled,
        delivery_fee = excluded.delivery_fee,
        minimum_order = excluded.minimum_order,
        zones = excluded.zones,
        updated_at = now();
end $$;

create or replace function public.save_commerce_coupon(
  p_id uuid,
  p_code text,
  p_discount_type text,
  p_discount_value numeric,
  p_minimum_subtotal numeric,
  p_max_uses integer,
  p_ends_at timestamptz,
  p_is_active boolean
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  coupon_id uuid;
  current_uses integer;
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id = uid and account_kind = 'commerce' and status = 'approved'
  ) then
    raise exception 'Réservé aux commerçants approuvés.';
  end if;
  if upper(trim(coalesce(p_code, ''))) !~ '^[A-Z0-9_-]{3,24}$' then
    raise exception 'Le code doit contenir 3 à 24 lettres, chiffres, tirets ou soulignés.';
  end if;
  if p_discount_type not in ('percent', 'fixed')
     or coalesce(p_discount_value, 0) <= 0
     or (p_discount_type = 'percent' and p_discount_value > 100)
     or coalesce(p_minimum_subtotal, -1) < 0
     or (p_max_uses is not null and p_max_uses < 1)
     or p_ends_at is null or p_ends_at <= now() then
    raise exception 'Paramètres de coupon invalides.';
  end if;

  if p_id is null then
    insert into public.commerce_coupons
      (commerce_id, code, discount_type, discount_value, minimum_subtotal, max_uses, ends_at, is_active)
    values
      (uid, upper(trim(p_code)), p_discount_type, p_discount_value, p_minimum_subtotal,
       p_max_uses, p_ends_at, coalesce(p_is_active, true))
    returning id into coupon_id;
  else
    select uses into current_uses from public.commerce_coupons
     where id = p_id and commerce_id = uid for update;
    if not found then raise exception 'Coupon introuvable.'; end if;
    if p_max_uses is not null and p_max_uses < current_uses then
      raise exception 'La limite ne peut pas être inférieure aux utilisations déjà comptabilisées.';
    end if;
    update public.commerce_coupons
       set code = upper(trim(p_code)),
           discount_type = p_discount_type,
           discount_value = p_discount_value,
           minimum_subtotal = p_minimum_subtotal,
           max_uses = p_max_uses,
           ends_at = p_ends_at,
           is_active = coalesce(p_is_active, false),
           updated_at = now()
     where id = p_id and commerce_id = uid
    returning id into coupon_id;
  end if;
  return coupon_id;
end $$;

create or replace function public.quote_commerce_coupon(
  p_commerce uuid,
  p_code text,
  p_subtotal numeric
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  c public.commerce_coupons%rowtype;
  reduction numeric;
begin
  if auth.uid() is null or not public.pro_is_public_commerce(p_commerce) then
    raise exception 'Boutique indisponible.';
  end if;
  if coalesce(p_subtotal, 0) <= 0 then raise exception 'Le panier est vide.'; end if;
  select * into c from public.commerce_coupons
   where commerce_id = p_commerce and code = upper(trim(coalesce(p_code, '')))
     and is_active and starts_at <= now() and ends_at > now()
     and (max_uses is null or uses < max_uses);
  if not found then raise exception 'Code promo invalide ou expiré.'; end if;
  if p_subtotal < c.minimum_subtotal then
    raise exception 'Le minimum d’achat pour ce code est de % TND.', c.minimum_subtotal;
  end if;
  reduction := case when c.discount_type = 'percent'
                    then round(p_subtotal * c.discount_value / 100, 3)
                    else least(p_subtotal, c.discount_value) end;
  return jsonb_build_object('code', c.code, 'discount', reduction);
end $$;

create or replace function public.commerce_order_info(p_commerce uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare result jsonb;
begin
  if auth.uid() is null or not public.pro_is_public_commerce(p_commerce) then
    raise exception 'Boutique indisponible.';
  end if;
  select jsonb_build_object(
      'business_name', p.business_name,
      'delivery_enabled', coalesce(d.enabled, false),
      'delivery_fee', coalesce(d.delivery_fee, 0),
      'minimum_order', coalesce(d.minimum_order, 0),
      'zones', to_jsonb(coalesce(d.zones, '{}'::text[]))
    ) into result
    from public.professional_profiles p
    left join public.commerce_delivery_settings d on d.commerce_id = p.user_id
   where p.user_id = p_commerce;
  return result;
end $$;

create or replace function public.create_commerce_order(
  p_commerce uuid,
  p_fulfillment text,
  p_delivery_zone text,
  p_delivery_address text,
  p_customer_name text,
  p_customer_phone text,
  p_items jsonb,
  p_coupon_code text default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  seller text;
  settings public.commerce_delivery_settings%rowtype;
  c public.commerce_coupons%rowtype;
  item record;
  product public.commerce_products%rowtype;
  snapshot jsonb := '[]'::jsonb;
  amount numeric := 0;
  reduction numeric := 0;
  shipping numeric := 0;
  order_id uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if uid = p_commerce then raise exception 'Vous ne pouvez pas commander dans votre propre boutique.'; end if;
  if not public.pro_is_public_commerce(p_commerce) then raise exception 'Cette boutique n''est plus disponible.'; end if;
  if p_fulfillment is null or p_fulfillment not in ('pickup', 'delivery') then
    raise exception 'Mode de retrait invalide.';
  end if;
  if char_length(btrim(coalesce(p_customer_name, ''))) not between 1 and 120
     or char_length(btrim(coalesce(p_customer_phone, ''))) not between 1 and 30 then
    raise exception 'Nom et téléphone du client obligatoires.';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'Le panier doit contenir entre 1 et 50 produits.';
  end if;
  if jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'Le panier doit contenir entre 1 et 50 produits.';
  end if;
  select business_name into seller from public.professional_profiles where user_id = p_commerce;

  select * into settings from public.commerce_delivery_settings where commerce_id = p_commerce;
  if p_fulfillment = 'delivery' then
    if not found or not settings.enabled then raise exception 'La livraison n''est pas proposée par cette boutique.'; end if;
    if p_delivery_zone is null or not exists (
      select 1 from unnest(settings.zones) as z(zone_name)
       where lower(trim(z.zone_name)) = lower(trim(p_delivery_zone))
    ) then
      raise exception 'Cette zone de livraison n''est pas desservie.';
    end if;
    if char_length(btrim(coalesce(p_delivery_address, ''))) not between 1 and 500 then
      raise exception 'Adresse de livraison obligatoire (500 caractères maximum).';
    end if;
    shipping := settings.delivery_fee;
  end if;

  if exists (
    select 1 from jsonb_to_recordset(p_items) as x(product_id text, quantity integer)
     where x.product_id is null or x.product_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        or x.quantity is null or x.quantity not between 1 and 1000000
  ) then
    raise exception 'Produit ou quantité invalide.';
  end if;

  for item in
    select x.product_id::uuid as product_id, sum(x.quantity)::integer as quantity
      from jsonb_to_recordset(p_items) as x(product_id text, quantity integer)
     group by x.product_id order by x.product_id
  loop
    select * into product from public.commerce_products p
     where p.id = item.product_id and p.commerce_id = p_commerce and p.is_active
     for update;
    if not found then raise exception 'Un produit n''est plus disponible.'; end if;
    if product.stock < item.quantity then
      raise exception 'Stock insuffisant pour « % » (disponible : %).', product.title, product.stock;
    end if;
    amount := amount + round(product.price * item.quantity, 3);
    snapshot := snapshot || jsonb_build_array(jsonb_build_object(
      'product_id', product.id, 'title', product.title,
      'unit_price', product.price, 'quantity', item.quantity,
      'total', round(product.price * item.quantity, 3)
    ));
  end loop;

  if p_fulfillment = 'delivery' and settings.minimum_order > amount then
    raise exception 'Le minimum de commande pour la livraison est de % TND.', settings.minimum_order;
  end if;

  if nullif(upper(trim(coalesce(p_coupon_code, ''))), '') is not null then
    select * into c from public.commerce_coupons
     where commerce_id = p_commerce and code = upper(trim(p_coupon_code))
       and is_active and starts_at <= now() and ends_at > now()
       and (max_uses is null or uses < max_uses);
    if not found then raise exception 'Code promo invalide ou expiré.'; end if;
    if amount < c.minimum_subtotal then raise exception 'Le minimum d’achat pour ce code n’est pas atteint.'; end if;
    reduction := case when c.discount_type = 'percent'
                      then round(amount * c.discount_value / 100, 3)
                      else least(amount, c.discount_value) end;
  end if;

  insert into public.commerce_orders (
    commerce_id, client_id, seller_name, customer_name, customer_phone,
    fulfillment, delivery_zone, delivery_address, items, subtotal,
    coupon_code, discount, delivery_fee, total
  ) values (
    p_commerce, uid, seller, btrim(p_customer_name), btrim(p_customer_phone),
    p_fulfillment,
    case when p_fulfillment = 'delivery' then trim(p_delivery_zone) end,
    case when p_fulfillment = 'delivery' then trim(p_delivery_address) end,
    snapshot, amount, nullif(upper(trim(coalesce(p_coupon_code, ''))), ''),
    reduction, shipping, amount - reduction + shipping
  ) returning id into order_id;

  perform public.notify(p_commerce, 'commerce_order_new', jsonb_build_object('order_id', order_id, 'role', 'merchant'));
  return order_id;
end $$;

create or replace function public.commerce_order_action(p_order uuid, p_action text) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o public.commerce_orders%rowtype;
  item record;
  product public.commerce_products%rowtype;
  next_status text;
  c public.commerce_coupons%rowtype;
  earned_points integer := 0;
begin
  select * into o from public.commerce_orders where id = p_order for update;
  if not found or uid is null or uid not in (o.client_id, o.commerce_id) then
    raise exception 'Commande introuvable.';
  end if;

  if uid = o.commerce_id then
    next_status := case
      when p_action = 'accept' and o.status = 'pending' then 'accepted'
      when p_action = 'reject' and o.status = 'pending' then 'rejected'
      when p_action = 'preparing' and o.status = 'accepted' then 'preparing'
      when p_action = 'ready' and o.status = 'preparing' then 'ready'
      when p_action = 'complete' and o.status = 'ready' then 'completed'
    end;
    if next_status is null then raise exception 'Action impossible pour cette commande.'; end if;

    if p_action = 'accept' then
      for item in
        select (x.value->>'product_id')::uuid as product_id,
               (x.value->>'quantity')::integer as quantity
          from jsonb_array_elements(o.items) as x(value)
         order by (x.value->>'product_id')
      loop
        select * into product from public.commerce_products
         where id = item.product_id and commerce_id = o.commerce_id
         for update;
        if not found or product.stock < item.quantity then
          raise exception 'Stock insuffisant pour un produit de cette commande.';
        end if;
        update public.commerce_products set stock = stock - item.quantity, updated_at = now()
         where id = product.id;
      end loop;

      if o.coupon_code is not null then
        select * into c from public.commerce_coupons
         where commerce_id = o.commerce_id and code = o.coupon_code
         for update;
        if not found or (c.max_uses is not null and c.uses >= c.max_uses) then
          raise exception 'Le code promo a atteint sa limite. Refusez cette commande ou contactez le client.';
        end if;
        update public.commerce_coupons set uses = uses + 1, updated_at = now() where id = c.id;
      end if;
    elsif p_action = 'complete' then
      earned_points := floor(o.subtotal - o.discount)::integer;
      insert into public.commerce_loyalty_accounts (commerce_id, client_id, points, updated_at)
      values (o.commerce_id, o.client_id, earned_points, now())
      on conflict (commerce_id, client_id) do update
        set points = public.commerce_loyalty_accounts.points + excluded.points,
            updated_at = now();
    end if;
  else
    if p_action <> 'cancel' or o.status <> 'pending' then
      raise exception 'Vous ne pouvez annuler que les commandes en attente.';
    end if;
    next_status := 'cancelled';
  end if;

  update public.commerce_orders
     set status = next_status,
         points_earned = case when next_status = 'completed' then earned_points else points_earned end,
         updated_at = now()
   where id = p_order;
  if uid = o.commerce_id then
    perform public.notify(o.client_id, 'commerce_order_status', jsonb_build_object(
      'order_id', p_order, 'status', next_status, 'role', 'client'
    ));
  else
    perform public.notify(o.commerce_id, 'commerce_order_status', jsonb_build_object(
      'order_id', p_order, 'status', next_status, 'role', 'merchant'
    ));
  end if;
end $$;

create or replace function public.my_commerce_orders(p_as text default 'client') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.id, o.number, o.commerce_id, o.client_id, o.seller_name, o.customer_name,
             o.customer_phone, o.fulfillment, o.delivery_zone, o.delivery_address,
             o.items, o.subtotal, o.coupon_code, o.discount, o.delivery_fee,
             o.total, o.points_earned, o.status, o.created_at, o.updated_at
        from public.commerce_orders o
       where auth.uid() is not null
         and ((p_as = 'client' and o.client_id = auth.uid())
           or (p_as = 'merchant' and o.commerce_id = auth.uid()))
    ) x
$$;

create or replace function public.my_commerce_points(p_commerce uuid) returns integer
language sql stable security definer set search_path = public as $$
  select coalesce((
    select a.points from public.commerce_loyalty_accounts a
     where a.commerce_id = p_commerce and a.client_id = auth.uid()
  ), 0)
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'set_commerce_delivery_settings(boolean, numeric, numeric, text[])',
    'save_commerce_coupon(uuid, text, text, numeric, numeric, integer, timestamptz, boolean)',
    'quote_commerce_coupon(uuid, text, numeric)',
    'commerce_order_info(uuid)',
    'create_commerce_order(uuid, text, text, text, text, text, jsonb, text)',
    'commerce_order_action(uuid, text)',
    'my_commerce_orders(text)',
    'my_commerce_points(uuid)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
