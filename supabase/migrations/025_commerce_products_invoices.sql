-- Catalogue produits et factures de vente des commerces.
-- À exécuter après 024_houmti_v3.sql.

create table if not exists public.commerce_products (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 120),
  description text check (description is null or char_length(description) <= 1000),
  price numeric(12, 3) not null check (price >= 0),
  stock integer not null default 0 check (stock between 0 and 1000000),
  image_path text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists commerce_products_public_idx
  on public.commerce_products (commerce_id, is_active, title);

create or replace function public.pro_is_public_commerce(p_user_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.professional_profiles p
     where p.user_id = p_user_id
       and p.account_kind = 'commerce'
       and public.pro_is_public(p.user_id)
  )
$$;
revoke execute on function public.pro_is_public_commerce(uuid) from public;
grant execute on function public.pro_is_public_commerce(uuid) to anon, authenticated;

alter table public.commerce_products enable row level security;
drop policy if exists "produits: lecture du propriétaire" on public.commerce_products;
create policy "produits: lecture du propriétaire" on public.commerce_products
  for select to authenticated using (commerce_id = auth.uid());
drop policy if exists "produits: lecture publique du catalogue" on public.commerce_products;
create policy "produits: lecture publique du catalogue" on public.commerce_products
  for select to anon, authenticated using (is_active and public.pro_is_public_commerce(commerce_id));
drop policy if exists "produits: ajout par le commerçant" on public.commerce_products;
create policy "produits: ajout par le commerçant" on public.commerce_products
  for insert to authenticated with check (
    commerce_id = auth.uid()
    and exists (
      select 1 from public.professional_profiles p
       where p.user_id = commerce_id and p.account_kind = 'commerce'
    )
  );
drop policy if exists "produits: modification par le commerçant" on public.commerce_products;
create policy "produits: modification par le commerçant" on public.commerce_products
  for update to authenticated using (commerce_id = auth.uid())
  with check (
    commerce_id = auth.uid()
    and exists (
      select 1 from public.professional_profiles p
       where p.user_id = commerce_id and p.account_kind = 'commerce'
    )
  );

create sequence if not exists public.commerce_invoice_number_seq;
create table if not exists public.commerce_invoices (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default (
    'V-' || to_char(now(), 'YYYY') || '-' ||
    lpad(nextval('public.commerce_invoice_number_seq')::text, 6, '0')
  ),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  seller_name text not null,
  customer_name text not null check (char_length(btrim(customer_name)) between 1 and 120),
  customer_phone text check (customer_phone is null or char_length(customer_phone) <= 30),
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  total numeric(12, 3) not null check (total >= 0),
  created_at timestamptz not null default now()
);
create index if not exists commerce_invoices_commerce_date_idx
  on public.commerce_invoices (commerce_id, created_at desc);
alter table public.commerce_invoices enable row level security;
drop policy if exists "factures commerce: lecture par le commerçant" on public.commerce_invoices;
create policy "factures commerce: lecture par le commerçant" on public.commerce_invoices
  for select to authenticated using (commerce_id = auth.uid());

create or replace function public.create_commerce_invoice(
  p_customer_name text,
  p_customer_phone text,
  p_items jsonb
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  item record;
  product commerce_products%rowtype;
  line_total numeric;
  invoice_total numeric := 0;
  invoice_items jsonb := '[]'::jsonb;
  invoice_id uuid;
  merchant_name text;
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
    select 1 from jsonb_to_recordset(p_items) as x(product_id text, quantity integer)
     where x.product_id is null or x.product_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        or x.quantity is null or x.quantity not between 1 and 1000000
  ) then
    raise exception 'Un produit ou une quantité est invalide.';
  end if;

  for item in
    select x.product_id::uuid as product_id, sum(x.quantity)::integer as quantity
      from jsonb_to_recordset(p_items) as x(product_id text, quantity integer)
     group by x.product_id order by x.product_id
  loop
    select * into product from public.commerce_products p
     where p.id = item.product_id and p.commerce_id = uid and p.is_active
     for update;
    if not found then raise exception 'Un produit de la facture est introuvable ou archivé.'; end if;
    if product.stock < item.quantity then
      raise exception 'Stock insuffisant pour « % » (disponible : %).', product.title, product.stock;
    end if;

    update public.commerce_products
       set stock = stock - item.quantity, updated_at = now()
     where id = product.id;

    line_total := round(product.price * item.quantity, 3);
    invoice_total := invoice_total + line_total;
    invoice_items := invoice_items || jsonb_build_array(jsonb_build_object(
      'product_id', product.id,
      'title', product.title,
      'unit_price', product.price,
      'quantity', item.quantity,
      'total', line_total
    ));
  end loop;

  insert into public.commerce_invoices (commerce_id, seller_name, customer_name, customer_phone, items, total)
  values (
    uid,
    merchant_name,
    btrim(p_customer_name),
    nullif(btrim(coalesce(p_customer_phone, '')), ''),
    invoice_items,
    invoice_total
  )
  returning id into invoice_id;

  return invoice_id;
end $$;

revoke execute on function public.create_commerce_invoice(text, text, jsonb) from public, anon;
grant execute on function public.create_commerce_invoice(text, text, jsonb) to authenticated;
