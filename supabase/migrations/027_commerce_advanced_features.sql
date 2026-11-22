-- Annulations, points échangeables, suivi de livraison, variantes, avis vérifiés et statistiques.
-- À exécuter après 026_commerce_orders_delivery_loyalty.sql.

alter table public.commerce_orders
  add column if not exists points_used integer not null default 0 check (points_used >= 0),
  add column if not exists points_discount numeric(12, 3) not null default 0 check (points_discount >= 0),
  add column if not exists coupon_id uuid references public.commerce_coupons(id) on delete set null,
  add column if not exists coupon_uses_counted boolean not null default false,
  add column if not exists inventory_deducted boolean not null default false,
  add column if not exists points_restored boolean not null default false,
  add column if not exists cancellation_reason text,
  add column if not exists cancelled_by uuid references public.profiles(id),
  add column if not exists driver_name text,
  add column if not exists driver_phone text,
  add column if not exists completed_at timestamptz;

alter table public.commerce_orders drop constraint if exists commerce_orders_status_check;
alter table public.commerce_orders add constraint commerce_orders_status_check
  check (status in (
    'pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way',
    'completed', 'rejected', 'cancelled'
  ));
update public.commerce_orders o
   set coupon_id = c.id
  from public.commerce_coupons c
 where o.coupon_id is null and o.coupon_code = c.code and o.commerce_id = c.commerce_id;
update public.commerce_orders
   set inventory_deducted = true
 where status in ('accepted', 'preparing', 'ready', 'completed');
update public.commerce_orders
   set coupon_uses_counted = true
 where status in ('accepted', 'preparing', 'ready', 'completed') and coupon_id is not null;
update public.commerce_orders
   set completed_at = updated_at
 where status = 'completed' and completed_at is null;

create table if not exists public.commerce_product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.commerce_products(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  price numeric(12, 3) not null check (price >= 0),
  stock integer not null default 0 check (stock between 0 and 1000000),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists commerce_product_variants_active_name_idx
  on public.commerce_product_variants (product_id, lower(name)) where is_active;
create index if not exists commerce_product_variants_product_idx
  on public.commerce_product_variants (product_id, is_active);
alter table public.commerce_product_variants enable row level security;
drop policy if exists "variantes: lecture du propriétaire" on public.commerce_product_variants;
create policy "variantes: lecture du propriétaire" on public.commerce_product_variants
  for select to authenticated using (
    exists (select 1 from public.commerce_products p where p.id = product_id and p.commerce_id = auth.uid())
  );
drop policy if exists "variantes: lecture publique" on public.commerce_product_variants;
create policy "variantes: lecture publique" on public.commerce_product_variants
  for select to anon, authenticated using (
    is_active and exists (
      select 1 from public.commerce_products p
       where p.id = product_id and p.is_active and public.pro_is_public_commerce(p.commerce_id)
    )
  );
drop policy if exists "variantes: ajout commerçant" on public.commerce_product_variants;
create policy "variantes: ajout commerçant" on public.commerce_product_variants
  for insert to authenticated with check (
    exists (
      select 1 from public.commerce_products p
       where p.id = product_id and p.commerce_id = auth.uid()
         and exists (select 1 from public.professional_profiles pp
                      where pp.user_id = auth.uid() and pp.account_kind = 'commerce')
    )
  );
drop policy if exists "variantes: modification commerçant" on public.commerce_product_variants;
create policy "variantes: modification commerçant" on public.commerce_product_variants
  for update to authenticated using (
    exists (select 1 from public.commerce_products p where p.id = product_id and p.commerce_id = auth.uid())
  ) with check (
    exists (select 1 from public.commerce_products p where p.id = product_id and p.commerce_id = auth.uid())
  );

create table if not exists public.commerce_loyalty_ledger (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  order_id uuid not null references public.commerce_orders(id) on delete cascade,
  event text not null check (event in ('redeemed', 'restored', 'earned')),
  points_delta integer not null check (points_delta <> 0),
  created_at timestamptz not null default now(),
  unique (order_id, event)
);
create index if not exists commerce_loyalty_ledger_client_idx
  on public.commerce_loyalty_ledger (client_id, commerce_id, created_at desc);
alter table public.commerce_loyalty_ledger enable row level security;
drop policy if exists "fidélité: historique client" on public.commerce_loyalty_ledger;
create policy "fidélité: historique client" on public.commerce_loyalty_ledger
  for select to authenticated using (client_id = auth.uid());
insert into public.commerce_loyalty_ledger
  (commerce_id, client_id, order_id, event, points_delta)
select o.commerce_id, o.client_id, o.id, 'earned', o.points_earned
  from public.commerce_orders o
 where o.points_earned > 0
on conflict (order_id, event) do nothing;

create table if not exists public.commerce_reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.commerce_orders(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid references public.commerce_products(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  comment text check (comment is null or char_length(comment) <= 1000),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index if not exists commerce_reviews_shop_order_idx
  on public.commerce_reviews (order_id) where product_id is null;
create unique index if not exists commerce_reviews_product_order_idx
  on public.commerce_reviews (order_id, product_id) where product_id is not null;
create index if not exists commerce_reviews_public_idx
  on public.commerce_reviews (commerce_id, product_id, created_at desc) where not is_hidden;
alter table public.commerce_reviews enable row level security;
drop policy if exists "avis commerce: lecture publique" on public.commerce_reviews;
drop policy if exists "avis commerce: lecture client" on public.commerce_reviews;
create policy "avis commerce: lecture client" on public.commerce_reviews
  for select to authenticated using (client_id = auth.uid() or commerce_id = auth.uid());

create or replace function public.create_commerce_invoice(
  p_customer_name text,
  p_customer_phone text,
  p_items jsonb
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  item record;
  product public.commerce_products%rowtype;
  variant public.commerce_product_variants%rowtype;
  line_total numeric;
  invoice_total numeric := 0;
  invoice_items jsonb := '[]'::jsonb;
  invoice_id uuid;
  merchant_name text;
  price numeric;
  item_stock integer;
  variant_label text;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_customer_name, ''))) not between 1 and 120 then
    raise exception 'Le nom du client est obligatoire (120 caractères maximum).';
  end if;
  if p_customer_phone is not null and char_length(p_customer_phone) > 30 then
    raise exception 'Le numéro du client est trop long.';
  end if;
  if p_items is null then
    raise exception 'La facture doit contenir entre 1 et 50 produits.';
  end if;
  if jsonb_typeof(p_items) <> 'array' then
    raise exception 'La facture doit contenir entre 1 et 50 produits.';
  end if;
  if jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'La facture doit contenir entre 1 et 50 produits.';
  end if;
  select p.business_name into merchant_name from public.professional_profiles p
   where p.user_id = uid and p.account_kind = 'commerce' and p.status = 'approved'
   for update;
  if not found then raise exception 'Cette fonction est réservée aux commerçants approuvés.'; end if;
  if exists (
    select 1 from jsonb_to_recordset(p_items) as x(product_id text, variant_id text, quantity integer)
     where x.product_id is null
        or x.product_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        or (nullif(trim(x.variant_id), '') is not null
            and x.variant_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
        or x.quantity is null or x.quantity not between 1 and 1000000
  ) then raise exception 'Un produit, une variante ou une quantité est invalide.'; end if;

  for item in
    select x.product_id::uuid as product_id,
           nullif(trim(x.variant_id), '')::uuid as variant_id,
           sum(x.quantity)::integer as quantity
      from jsonb_to_recordset(p_items) as x(product_id text, variant_id text, quantity integer)
     group by x.product_id, nullif(trim(x.variant_id), '')
     order by x.product_id, nullif(trim(x.variant_id), '')
  loop
    select * into product from public.commerce_products p
     where p.id = item.product_id and p.commerce_id = uid and p.is_active for update;
    if not found then raise exception 'Un produit de la facture est introuvable ou archivé.'; end if;
    variant_label := null;
    if item.variant_id is not null then
      select * into variant from public.commerce_product_variants v
       where v.id = item.variant_id and v.product_id = item.product_id and v.is_active for update;
      if not found then raise exception 'Une variante de la facture est introuvable ou archivée.'; end if;
      price := variant.price;
      item_stock := variant.stock;
      variant_label := variant.name;
    else
      if exists (select 1 from public.commerce_product_variants v
                  where v.product_id = product.id and v.is_active) then
        raise exception 'Choisissez une variante pour chaque produit concerné.';
      end if;
      price := product.price;
      item_stock := product.stock;
    end if;
    if item_stock < item.quantity then
      raise exception 'Stock insuffisant pour « % » (disponible : %).', product.title, item_stock;
    end if;
    if item.variant_id is not null then
      update public.commerce_product_variants
         set stock = stock - item.quantity, updated_at = now()
       where id = variant.id;
    else
      update public.commerce_products set stock = stock - item.quantity, updated_at = now()
       where id = product.id;
    end if;
    line_total := round(price * item.quantity, 3);
    invoice_total := invoice_total + line_total;
    invoice_items := invoice_items || jsonb_build_array(jsonb_build_object(
      'product_id', product.id, 'variant_id', item.variant_id, 'variant_name', variant_label,
      'title', product.title, 'unit_price', price, 'quantity', item.quantity, 'total', line_total
    ));
  end loop;

  insert into public.commerce_invoices (commerce_id, seller_name, customer_name, customer_phone, items, total)
  values (uid, merchant_name, btrim(p_customer_name),
          nullif(btrim(coalesce(p_customer_phone, '')), ''), invoice_items, invoice_total)
  returning id into invoice_id;
  return invoice_id;
end $$;

drop function if exists public.create_commerce_order(uuid, text, text, text, text, text, jsonb, text);
create or replace function public.create_commerce_order(
  p_commerce uuid,
  p_fulfillment text,
  p_delivery_zone text,
  p_delivery_address text,
  p_customer_name text,
  p_customer_phone text,
  p_items jsonb,
  p_coupon_code text default null,
  p_points_to_redeem integer default 0
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  seller text;
  settings public.commerce_delivery_settings%rowtype;
  c public.commerce_coupons%rowtype;
  item record;
  product public.commerce_products%rowtype;
  variant public.commerce_product_variants%rowtype;
  snapshot jsonb := '[]'::jsonb;
  amount numeric := 0;
  reduction numeric := 0;
  points_reduction numeric := 0;
  shipping numeric := 0;
  order_id uuid;
  points_balance integer := 0;
  unit_price numeric;
  item_stock integer;
  variant_label text;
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
  if p_items is null then
    raise exception 'Le panier doit contenir entre 1 et 50 produits.';
  end if;
  if jsonb_typeof(p_items) <> 'array' then
    raise exception 'Le panier doit contenir entre 1 et 50 produits.';
  end if;
  if jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'Le panier doit contenir entre 1 et 50 produits.';
  end if;
  if coalesce(p_points_to_redeem, 0) < 0 then raise exception 'Nombre de points invalide.'; end if;
  select business_name into seller from public.professional_profiles where user_id = p_commerce;

  select * into settings from public.commerce_delivery_settings where commerce_id = p_commerce;
  if p_fulfillment = 'delivery' then
    if not found or not settings.enabled then raise exception 'La livraison n''est pas proposée par cette boutique.'; end if;
    if p_delivery_zone is null or not exists (
      select 1 from unnest(settings.zones) as z(zone_name)
       where lower(trim(z.zone_name)) = lower(trim(p_delivery_zone))
    ) then raise exception 'Cette zone de livraison n''est pas desservie.'; end if;
    if char_length(btrim(coalesce(p_delivery_address, ''))) not between 1 and 500 then
      raise exception 'Adresse de livraison obligatoire (500 caractères maximum).';
    end if;
    shipping := settings.delivery_fee;
  end if;

  if exists (
    select 1 from jsonb_to_recordset(p_items) as x(product_id text, variant_id text, quantity integer)
     where x.product_id is null
        or x.product_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        or (nullif(trim(x.variant_id), '') is not null
            and x.variant_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
        or x.quantity is null or x.quantity not between 1 and 1000000
  ) then raise exception 'Produit, variante ou quantité invalide.'; end if;

  for item in
    select x.product_id::uuid as product_id,
           nullif(trim(x.variant_id), '')::uuid as variant_id,
           sum(x.quantity)::integer as quantity
      from jsonb_to_recordset(p_items) as x(product_id text, variant_id text, quantity integer)
     group by x.product_id, nullif(trim(x.variant_id), '')
     order by x.product_id, nullif(trim(x.variant_id), '')
  loop
    select * into product from public.commerce_products p
     where p.id = item.product_id and p.commerce_id = p_commerce and p.is_active for update;
    if not found then raise exception 'Un produit n''est plus disponible.'; end if;
    variant_label := null;
    if item.variant_id is not null then
      select * into variant from public.commerce_product_variants v
       where v.id = item.variant_id and v.product_id = item.product_id and v.is_active for update;
      if not found then raise exception 'Une variante n''est plus disponible.'; end if;
      unit_price := variant.price;
      item_stock := variant.stock;
      variant_label := variant.name;
    else
      if exists (select 1 from public.commerce_product_variants v
                  where v.product_id = product.id and v.is_active) then
        raise exception 'Choisissez une variante pour chaque produit concerné.';
      end if;
      unit_price := product.price;
      item_stock := product.stock;
    end if;
    if item_stock < item.quantity then
      raise exception 'Stock insuffisant pour « % » (disponible : %).', product.title, item_stock;
    end if;
    amount := amount + round(unit_price * item.quantity, 3);
    snapshot := snapshot || jsonb_build_array(jsonb_build_object(
      'product_id', product.id, 'variant_id', item.variant_id, 'variant_name', variant_label,
      'title', product.title, 'unit_price', unit_price, 'quantity', item.quantity,
      'total', round(unit_price * item.quantity, 3)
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

  if coalesce(p_points_to_redeem, 0) > 0 then
    select a.points into points_balance from public.commerce_loyalty_accounts a
     where a.commerce_id = p_commerce and a.client_id = uid for update;
    if not found or p_points_to_redeem > points_balance then
      raise exception 'Votre solde de points est insuffisant.';
    end if;
    points_reduction := p_points_to_redeem::numeric / 100;
    if points_reduction > amount * 0.5 or points_reduction > amount - reduction then
      raise exception 'Les points couvrent au maximum 50 %% des produits et ne peuvent dépasser le solde à payer.';
    end if;
  end if;

  insert into public.commerce_orders (
    commerce_id, client_id, seller_name, customer_name, customer_phone,
    fulfillment, delivery_zone, delivery_address, items, subtotal,
    coupon_code, coupon_id, discount, points_used, points_discount, delivery_fee, total
  ) values (
    p_commerce, uid, seller, btrim(p_customer_name), btrim(p_customer_phone),
    p_fulfillment,
    case when p_fulfillment = 'delivery' then trim(p_delivery_zone) end,
    case when p_fulfillment = 'delivery' then trim(p_delivery_address) end,
    snapshot, amount, nullif(upper(trim(coalesce(p_coupon_code, ''))), ''),
    c.id, reduction, coalesce(p_points_to_redeem, 0), points_reduction, shipping,
    amount - reduction - points_reduction + shipping
  ) returning id into order_id;

  if coalesce(p_points_to_redeem, 0) > 0 then
    update public.commerce_loyalty_accounts
       set points = points - p_points_to_redeem, updated_at = now()
     where commerce_id = p_commerce and client_id = uid;
    insert into public.commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta)
    values (p_commerce, uid, order_id, 'redeemed', -p_points_to_redeem);
  end if;
  perform public.notify(p_commerce, 'commerce_order_new', jsonb_build_object('order_id', order_id, 'role', 'merchant'));
  return order_id;
end $$;

drop function if exists public.commerce_order_action(uuid, text);
create or replace function public.commerce_order_action(
  p_order uuid,
  p_action text,
  p_reason text default null,
  p_driver_name text default null,
  p_driver_phone text default null
) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o public.commerce_orders%rowtype;
  item record;
  product public.commerce_products%rowtype;
  next_status text;
  earned_points integer := 0;
  driver_name_clean text;
  driver_phone_clean text;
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
      when p_action = 'picked_up' and o.fulfillment = 'delivery' and o.status = 'ready'
           and o.driver_name is not null then 'picked_up'
      when p_action = 'on_the_way' and o.fulfillment = 'delivery' and o.status = 'picked_up'
           then 'on_the_way'
      when p_action = 'complete' and o.fulfillment = 'pickup' and o.status = 'ready' then 'completed'
      when p_action = 'complete' and o.fulfillment = 'delivery' and o.status = 'on_the_way' then 'completed'
      when p_action = 'cancel' and o.status in ('pending', 'accepted', 'preparing', 'ready') then 'cancelled'
    end;

    if p_action = 'assign_driver' then
      driver_name_clean := btrim(coalesce(p_driver_name, ''));
      driver_phone_clean := btrim(coalesce(p_driver_phone, ''));
      if o.fulfillment <> 'delivery' or o.status <> 'ready' then
        raise exception 'Un livreur ne peut être affecté qu’à une commande en livraison prête.';
      end if;
      if char_length(driver_name_clean) not between 1 and 120
         or char_length(driver_phone_clean) not between 8 and 30 then
        raise exception 'Nom et téléphone du livreur obligatoires.';
      end if;
      update public.commerce_orders
         set driver_name = driver_name_clean, driver_phone = driver_phone_clean, updated_at = now()
       where id = p_order;
      perform public.notify(o.client_id, 'commerce_order_status', jsonb_build_object(
        'order_id', p_order, 'status', 'driver_assigned', 'role', 'client'
      ));
      return;
    end if;
    if next_status is null then raise exception 'Action impossible pour cette commande.'; end if;

    if p_action = 'accept' then
      for item in
        select (x.value->>'product_id')::uuid as product_id,
               nullif(x.value->>'variant_id', '')::uuid as variant_id,
               (x.value->>'quantity')::integer as quantity
          from jsonb_array_elements(o.items) as x(value)
         order by x.value->>'product_id', x.value->>'variant_id'
      loop
        select * into product from public.commerce_products
         where id = item.product_id and commerce_id = o.commerce_id for update;
        if not found then raise exception 'Un produit de cette commande est introuvable.'; end if;
        if item.variant_id is not null then
          perform 1 from public.commerce_product_variants
           where id = item.variant_id and product_id = item.product_id and stock >= item.quantity
           for update;
          if not found then raise exception 'Stock insuffisant pour une variante de cette commande.'; end if;
          update public.commerce_product_variants
             set stock = stock - item.quantity, updated_at = now()
           where id = item.variant_id;
        else
          if product.stock < item.quantity then
            raise exception 'Stock insuffisant pour un produit de cette commande.';
          end if;
          update public.commerce_products set stock = stock - item.quantity, updated_at = now()
           where id = product.id;
        end if;
      end loop;
      if o.coupon_id is not null then
        update public.commerce_coupons set uses = uses + 1, updated_at = now()
         where id = o.coupon_id
           and (max_uses is null or uses < max_uses);
        if not found then raise exception 'Le code promo a atteint sa limite. Refusez cette commande ou contactez le client.'; end if;
      end if;
      update public.commerce_orders set inventory_deducted = true,
        coupon_uses_counted = (o.coupon_id is not null) where id = p_order;
    elsif p_action = 'complete' then
      earned_points := floor(o.subtotal - o.discount - o.points_discount)::integer;
      if earned_points > 0 then
        insert into public.commerce_loyalty_accounts (commerce_id, client_id, points, updated_at)
        values (o.commerce_id, o.client_id, earned_points, now())
        on conflict (commerce_id, client_id) do update
          set points = public.commerce_loyalty_accounts.points + excluded.points,
              updated_at = now();
        insert into public.commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta)
        values (o.commerce_id, o.client_id, p_order, 'earned', earned_points);
      end if;
    elsif p_action = 'cancel' or p_action = 'reject' then
      if p_action = 'cancel' and uid = o.commerce_id
         and char_length(btrim(coalesce(p_reason, ''))) not between 5 and 500 then
        raise exception 'Le motif d’annulation doit contenir entre 5 et 500 caractères.';
      end if;
      if o.inventory_deducted then
        for item in
          select (x.value->>'product_id')::uuid as product_id,
                 nullif(x.value->>'variant_id', '')::uuid as variant_id,
                 (x.value->>'quantity')::integer as quantity
            from jsonb_array_elements(o.items) as x(value)
           order by x.value->>'product_id', x.value->>'variant_id'
        loop
          if item.variant_id is not null then
            update public.commerce_product_variants
               set stock = stock + item.quantity, updated_at = now()
             where id = item.variant_id and product_id = item.product_id;
          else
            update public.commerce_products
               set stock = stock + item.quantity, updated_at = now()
             where id = item.product_id and commerce_id = o.commerce_id;
          end if;
        end loop;
      end if;
      if o.coupon_uses_counted and o.coupon_id is not null then
        update public.commerce_coupons
           set uses = greatest(uses - 1, 0), updated_at = now()
         where id = o.coupon_id;
      end if;
      if o.points_used > 0 and not o.points_restored then
        insert into public.commerce_loyalty_accounts (commerce_id, client_id, points, updated_at)
        values (o.commerce_id, o.client_id, o.points_used, now())
        on conflict (commerce_id, client_id) do update
          set points = public.commerce_loyalty_accounts.points + excluded.points,
              updated_at = now();
        insert into public.commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta)
        values (o.commerce_id, o.client_id, p_order, 'restored', o.points_used);
      end if;
    end if;
    update public.commerce_orders
       set status = next_status,
           points_earned = case when next_status = 'completed' then earned_points else points_earned end,
           cancellation_reason = case when next_status = 'cancelled' then nullif(btrim(p_reason), '') else cancellation_reason end,
           cancelled_by = case when next_status = 'cancelled' then uid else cancelled_by end,
           inventory_deducted = case when next_status in ('cancelled', 'rejected') then false else inventory_deducted end,
           coupon_uses_counted = case when next_status in ('cancelled', 'rejected') then false else coupon_uses_counted end,
           points_restored = case when next_status in ('cancelled', 'rejected') and o.points_used > 0 then true else points_restored end,
           completed_at = case when next_status = 'completed' then now() else completed_at end,
           updated_at = now()
     where id = p_order;
  else
    if p_action <> 'cancel' or o.status <> 'pending' then
      raise exception 'Vous ne pouvez annuler que les commandes en attente.';
    end if;
    if o.points_used > 0 and not o.points_restored then
      insert into public.commerce_loyalty_accounts (commerce_id, client_id, points, updated_at)
      values (o.commerce_id, o.client_id, o.points_used, now())
      on conflict (commerce_id, client_id) do update
        set points = public.commerce_loyalty_accounts.points + excluded.points,
            updated_at = now();
      insert into public.commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta)
      values (o.commerce_id, o.client_id, p_order, 'restored', o.points_used);
    end if;
    next_status := 'cancelled';
    update public.commerce_orders
       set status = next_status, cancellation_reason = nullif(btrim(p_reason), ''),
           cancelled_by = uid, points_restored = (o.points_used > 0), updated_at = now()
     where id = p_order;
  end if;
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
             o.items, o.subtotal, o.coupon_code, o.discount, o.points_discount,
             o.points_used, o.delivery_fee, o.total, o.points_earned, o.status,
             o.cancellation_reason, o.cancelled_by, o.driver_name, o.driver_phone,
             o.created_at, o.updated_at,
             exists (select 1 from public.commerce_reviews r
                      where r.order_id = o.id and r.product_id is null) as has_shop_review,
             coalesce((select jsonb_agg(r.product_id) from public.commerce_reviews r
                        where r.order_id = o.id and r.product_id is not null), '[]'::jsonb) as reviewed_product_ids
        from public.commerce_orders o
       where auth.uid() is not null
         and ((p_as = 'client' and o.client_id = auth.uid())
           or (p_as = 'merchant' and o.commerce_id = auth.uid()))
    ) x
$$;

create or replace function public.my_commerce_points_ledger(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'event', l.event, 'points_delta', l.points_delta, 'order_number', o.number,
    'created_at', l.created_at
  ) order by l.created_at desc), '[]'::jsonb)
    from public.commerce_loyalty_ledger l
    join public.commerce_orders o on o.id = l.order_id
   where l.commerce_id = p_commerce and l.client_id = auth.uid()
$$;

create or replace function public.submit_commerce_review(
  p_order uuid,
  p_product uuid,
  p_rating integer,
  p_comment text
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o public.commerce_orders%rowtype;
  review_id uuid;
begin
  select * into o from public.commerce_orders where id = p_order;
  if not found or uid is null or o.client_id <> uid then
    raise exception 'Commande introuvable.';
  end if;
  if o.status <> 'completed' then raise exception 'Vous pourrez évaluer cette commande une fois terminée.'; end if;
  if p_rating is null or p_rating not between 1 and 5 then raise exception 'La note doit être entre 1 et 5.'; end if;
  if p_comment is not null and char_length(p_comment) > 1000 then raise exception 'Commentaire trop long.'; end if;
  if p_product is not null and not exists (
    select 1 from jsonb_array_elements(o.items) as x(value)
     where (x.value->>'product_id')::uuid = p_product
  ) then raise exception 'Ce produit ne figure pas dans cette commande.'; end if;
  insert into public.commerce_reviews (order_id, commerce_id, client_id, product_id, rating, comment)
  values (p_order, o.commerce_id, uid, p_product, p_rating, nullif(btrim(coalesce(p_comment, '')), ''))
  returning id into review_id;
  perform public.notify(o.commerce_id, 'commerce_review_received',
    jsonb_build_object('order_id', p_order, 'product_id', p_product));
  return review_id;
end $$;

create or replace function public.commerce_review_summary(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'shop_rating', (select round(avg(r.rating)::numeric, 1) from public.commerce_reviews r
                     where r.commerce_id = p_commerce and r.product_id is null and not r.is_hidden
                       and public.pro_is_public_commerce(p_commerce)),
    'shop_count', (select count(*)::integer from public.commerce_reviews r
                    where r.commerce_id = p_commerce and r.product_id is null and not r.is_hidden
                      and public.pro_is_public_commerce(p_commerce)),
    'products', coalesce((select jsonb_agg(jsonb_build_object(
        'product_id', x.product_id, 'rating', round(x.rating::numeric, 1), 'count', x.count
      )) from (
        select r.product_id, avg(r.rating) as rating, count(*)::integer as count
          from public.commerce_reviews r
         where r.commerce_id = p_commerce and r.product_id is not null and not r.is_hidden
           and public.pro_is_public_commerce(p_commerce)
         group by r.product_id
      ) x), '[]'::jsonb),
    'latest', coalesce((select jsonb_agg(jsonb_build_object(
        'rating', r.rating, 'comment', r.comment, 'created_at', r.created_at,
        'product_id', r.product_id, 'product_name', r.product_name
      ) order by r.created_at desc)
        from (select cr.*, p.title as product_name
                from public.commerce_reviews cr
                left join public.commerce_products p on p.id = cr.product_id
               where cr.commerce_id = p_commerce and not cr.is_hidden
                 and public.pro_is_public_commerce(p_commerce)
               order by cr.created_at desc limit 10) r), '[]'::jsonb)
  )
$$;

create or replace function public.commerce_merchant_insights(p_low_stock integer default 5) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  result jsonb;
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id = uid and account_kind = 'commerce' and status = 'approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if p_low_stock is null or p_low_stock not between 0 and 1000 then
    raise exception 'Seuil de stock invalide.';
  end if;
  select jsonb_build_object(
    'pending_orders', (select count(*)::integer from public.commerce_orders
                        where commerce_id = uid and status in ('pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way')),
    'completed_orders', (select count(*)::integer from public.commerce_orders
                          where commerce_id = uid and status = 'completed'),
    'today_sales',
      coalesce((select sum(total) from public.commerce_orders
                 where commerce_id = uid and status = 'completed'
                   and completed_at >= date_trunc('day', now())), 0)
      + coalesce((select sum(total) from public.commerce_invoices
                   where commerce_id = uid and created_at >= date_trunc('day', now())), 0),
    'month_sales',
      coalesce((select sum(total) from public.commerce_orders
                 where commerce_id = uid and status = 'completed'
                   and completed_at >= date_trunc('month', now())), 0)
      + coalesce((select sum(total) from public.commerce_invoices
                   where commerce_id = uid and created_at >= date_trunc('month', now())), 0),
    'shop_rating', (select round(avg(r.rating)::numeric, 1) from public.commerce_reviews r
                     where r.commerce_id = uid and r.product_id is null and not r.is_hidden),
    'shop_review_count', (select count(*)::integer from public.commerce_reviews r
                           where r.commerce_id = uid and r.product_id is null and not r.is_hidden),
    'latest_reviews', coalesce((select jsonb_agg(jsonb_build_object(
       'rating', x.rating, 'comment', x.comment, 'created_at', x.created_at,
       'product_name', x.product_name
     ) order by x.created_at desc) from (
       select r.rating, r.comment, r.created_at, p.title as product_name
         from public.commerce_reviews r
         left join public.commerce_products p on p.id = r.product_id
        where r.commerce_id = uid and not r.is_hidden
        order by r.created_at desc limit 20
     ) x), '[]'::jsonb),
    'popular_products', coalesce((select jsonb_agg(jsonb_build_object(
       'title', x.title, 'variant_name', x.variant_name,
       'quantity', x.quantity, 'sales', x.sales
     ) order by x.quantity desc) from (
       select item.value->>'title' as title,
              nullif(item.value->>'variant_name', '') as variant_name,
              sum((item.value->>'quantity')::integer)::integer as quantity,
              sum((item.value->>'total')::numeric) as sales
         from (
           select o.items from public.commerce_orders o
            where o.commerce_id = uid and o.status = 'completed'
           union all
           select i.items from public.commerce_invoices i
            where i.commerce_id = uid
         ) sold
         cross join lateral jsonb_array_elements(sold.items) item(value)
        group by item.value->>'title', item.value->>'variant_name'
        order by sum((item.value->>'quantity')::integer) desc limit 5
     ) x), '[]'::jsonb),
    'low_stock', coalesce((select jsonb_agg(x.row_data order by x.stock, x.title) from (
       select p.title, p.stock, null::text as variant_name,
              jsonb_build_object('title', p.title, 'variant_name', null, 'stock', p.stock) as row_data
         from public.commerce_products p
        where p.commerce_id = uid and p.is_active and p.stock <= p_low_stock
          and not exists (select 1 from public.commerce_product_variants v
                           where v.product_id = p.id and v.is_active)
       union all
       select p.title, v.stock, v.name,
              jsonb_build_object('title', p.title, 'variant_name', v.name, 'stock', v.stock)
         from public.commerce_product_variants v
         join public.commerce_products p on p.id = v.product_id
        where p.commerce_id = uid and p.is_active and v.is_active and v.stock <= p_low_stock
     ) x), '[]'::jsonb)
  ) into result;
  return result;
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'create_commerce_invoice(text, text, jsonb)',
    'create_commerce_order(uuid, text, text, text, text, text, jsonb, text, integer)',
    'commerce_order_action(uuid, text, text, text, text)',
    'my_commerce_orders(text)',
    'my_commerce_points_ledger(uuid)',
    'submit_commerce_review(uuid, uuid, integer, text)',
    'commerce_merchant_insights(integer)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  revoke execute on function public.commerce_review_summary(uuid) from public;
  grant execute on function public.commerce_review_summary(uuid) to anon, authenticated;
end $$;
