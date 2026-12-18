-- 121 : Nouvelle application LENA (écosystème) — étape 1, dans un espace séparé « mk ».
-- Clients, commerçants, sociétés de livraison, livreurs, administration.
-- Tout passe par des fonctions public.mk_* (sécurisées) ; les tables mk.* n'ont aucun accès direct.
-- Rien de l'application Lena actuelle n'est modifié. Mêmes comptes de connexion (auth.users).

create schema if not exists mk;
revoke all on schema mk from public, anon, authenticated;

-- ---------------------------------------------------------------- Réglages
create table if not exists mk.settings (key text primary key, value jsonb not null, updated_at timestamptz not null default now());
insert into mk.settings (key, value) values
  ('platform', '{"default_delivery_fee": 7, "require_subscription": false, "currency": "TND"}'),
  ('governorates', '["Ariana","Béja","Ben Arous","Bizerte","Gabès","Gafsa","Jendouba","Kairouan","Kasserine","Kébili","Le Kef","Mahdia","La Manouba","Médenine","Monastir","Nabeul","Sfax","Sidi Bouzid","Siliana","Sousse","Tataouine","Tozeur","Tunis","Zaghouan"]'),
  ('agreement_terms', '{"delivery":"Livraison à l''adresse indiquée par une société de livraison partenaire. Paiement à la livraison. Le client vérifie le produit à la réception.","returns":"Retour ou échange sous 3 jours si le produit ne correspond pas à la commande, dans son état d''origine.","warranty":"Garantie selon le vendeur ou le fabricant."}')
on conflict (key) do nothing;

create or replace function mk.is_admin() returns boolean language sql stable security definer set search_path = public as $$
  select public.admin_role_any() is not null
$$;
create or replace function mk.phone8(p text) returns text language sql immutable as $$
  select case when length(regexp_replace(coalesce(p, ''), '\D', '', 'g')) >= 8 then right(regexp_replace(p, '\D', '', 'g'), 8) end
$$;

-- ---------------------------------------------------------------- Comptes clients
create table if not exists mk.accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  phone8 text,
  phone_verified_at timestamptz,
  language text default 'fr',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists mk_accounts_phone8 on mk.accounts (phone8) where phone_verified_at is not null;

create table if not exists mk.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  label text, address text not null, city text, governorate text, instructions text,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

-- Codes SMS : seul le serveur (fonction d'envoi) les crée ; jamais lisibles par l'application
create table if not exists mk.phone_codes (
  user_id uuid primary key references auth.users(id) on delete cascade,
  phone text not null,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  sent_count int not null default 1,
  window_start timestamptz not null default now()
);

-- ---------------------------------------------------------------- Commerçants
create table if not exists mk.merchants (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users(id),
  name text not null,
  description text,
  phone text not null,
  email text,
  address text,
  governorate text,
  legal jsonb not null default '{}',          -- RNE, matricule fiscal…
  socials jsonb not null default '{}',        -- facebook, instagram, tiktok, website
  logo_path text, cover_path text,
  status text not null default 'pending' check (status in ('pending', 'under_review', 'approved', 'rejected', 'suspended')),
  verification text not null default 'pending' check (verification in ('pending', 'under_review', 'approved', 'rejected', 'suspended', 'expired')),
  verified_at timestamptz,
  review_note text,
  subscribed_until date,
  plan text,
  policies jsonb not null default '{}',       -- delivery, returns, warranty
  preferred_company uuid,
  rating numeric, ratings_count int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists mk.merchant_documents (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  kind text not null, path text not null,
  created_at timestamptz not null default now()
);
create table if not exists mk.review_events (   -- historique des vérifications (commerçants et sociétés)
  id uuid primary key default gen_random_uuid(),
  target text not null check (target in ('merchant', 'company')),
  target_id uuid not null,
  status text not null, note text, by_user uuid,
  created_at timestamptz not null default now()
);

create table if not exists mk.categories (
  id serial primary key, slug text unique not null, name_fr text not null, name_ar text not null, name_en text not null,
  icon text, sort int not null default 0
);
insert into mk.categories (slug, name_fr, name_ar, name_en, icon, sort) values
  ('fashion', 'Mode', 'ملابس', 'Fashion', 'checkroom', 1),
  ('shoes', 'Chaussures', 'صبابط', 'Shoes', 'ice_skating', 2),
  ('beauty', 'Beauté', 'تجميل', 'Beauty', 'spa', 3),
  ('electronics', 'Électronique', 'إلكترونيك', 'Electronics', 'devices', 4),
  ('home', 'Maison', 'الدار', 'Home', 'chair', 5),
  ('kids', 'Enfants', 'صغار', 'Kids', 'child_care', 6),
  ('food', 'Épicerie', 'مواد غذائية', 'Grocery', 'local_grocery_store', 7),
  ('other', 'Autres', 'أخرى', 'Other', 'category', 99)
on conflict (slug) do nothing;

create table if not exists mk.products (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  category_id int references mk.categories(id),
  name text not null check (char_length(btrim(name)) between 2 and 120),
  description text,
  specs jsonb not null default '[]',          -- [{"k":"Matière","v":"Coton"}]
  variants jsonb not null default '[]',       -- [{"label":"M / Noir","price":null,"stock":3}]
  price numeric not null check (price > 0),
  old_price numeric,
  images text[] not null default '{}',
  stock int not null default 0 check (stock >= 0),
  active boolean not null default true,
  sold int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists mk_products_merchant on mk.products (merchant_id);
create index if not exists mk_products_search on mk.products using gin (to_tsvector('simple', name || ' ' || coalesce(description, '')));

-- ---------------------------------------------------------------- Sociétés de livraison et livreurs
create table if not exists mk.companies (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id),
  name text not null,
  legal jsonb not null default '{}',
  phone text not null, email text, address text,
  governorates text[] not null default '{}',   -- zones desservies
  prices jsonb not null default '{"default": 7}', -- {"default":7,"Tunis":6}
  status text not null default 'pending' check (status in ('pending', 'under_review', 'approved', 'rejected', 'suspended')),
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists mk.company_members (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references mk.companies(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  role text not null check (role in ('manager', 'driver')),
  name text, phone text, vehicle text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (company_id, user_id)
);
create unique index if not exists mk_one_company_per_driver on mk.company_members (user_id) where role = 'driver' and active;

-- ---------------------------------------------------------------- Commandes
create table if not exists mk.orders (
  id uuid primary key default gen_random_uuid(),
  number text unique not null,
  client_id uuid not null references auth.users(id),
  merchant_id uuid not null references mk.merchants(id),
  items jsonb not null,
  subtotal numeric not null, delivery_fee numeric not null default 0, total numeric not null,
  payment_method text not null default 'cod' check (payment_method in ('cod', 'online')),
  payment_status text not null default 'unpaid' check (payment_status in ('unpaid', 'collected', 'paid', 'refunded')),
  customer_name text not null, phone text not null, phone8 text,
  address text not null, city text, governorate text, instructions text,
  status text not null default 'pending_merchant' check (status in (
    'pending_merchant', 'accepted', 'rejected', 'awaiting_assignment', 'assigned_company', 'assigned_driver',
    'picked_up', 'in_transit', 'out_for_delivery', 'delivered', 'refused', 'failed', 'return_requested',
    'returning', 'returned', 'disputed', 'cancelled')),
  company_id uuid references mk.companies(id),
  driver_id uuid references auth.users(id),
  delivery_code text,                         -- code donné par le client au livreur
  cod_expected numeric, cod_collected numeric, cod_collected_at timestamptz,
  proof_path text,
  reason text,
  client_key text,                            -- évite les doublons si le client appuie deux fois
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (client_id, client_key)
);
create index if not exists mk_orders_client on mk.orders (client_id, created_at desc);
create index if not exists mk_orders_merchant on mk.orders (merchant_id, created_at desc);
create index if not exists mk_orders_company on mk.orders (company_id, status);
create index if not exists mk_orders_driver on mk.orders (driver_id, status);

create table if not exists mk.order_events (
  id bigserial primary key,
  order_id uuid not null references mk.orders(id) on delete cascade,
  status text not null, role text, by_user uuid, note text,
  created_at timestamptz not null default now()
);
create index if not exists mk_order_events_order on mk.order_events (order_id, id);

create table if not exists mk.agreements (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references mk.orders(id) on delete cascade,
  version int not null,
  number text not null,
  snapshot jsonb not null,
  client_accepted_at timestamptz,
  merchant_accepted_at timestamptz,
  change_note text,
  created_at timestamptz not null default now(),
  unique (order_id, version)
);

alter table mk.settings enable row level security;
alter table mk.accounts enable row level security;
alter table mk.addresses enable row level security;
alter table mk.phone_codes enable row level security;
alter table mk.merchants enable row level security;
alter table mk.merchant_documents enable row level security;
alter table mk.review_events enable row level security;
alter table mk.categories enable row level security;
alter table mk.products enable row level security;
alter table mk.companies enable row level security;
alter table mk.company_members enable row level security;
alter table mk.orders enable row level security;
alter table mk.order_events enable row level security;
alter table mk.agreements enable row level security;

-- ---------------------------------------------------------------- Aides internes
create or replace function mk.my_merchant() returns uuid language sql stable security definer set search_path = mk, public as $$
  select id from mk.merchants where owner_id = auth.uid()
$$;
create or replace function mk.my_company(p_role text default 'manager') returns uuid language sql stable security definer set search_path = mk, public as $$
  select coalesce(
    (select id from mk.companies where owner_id = auth.uid() and p_role = 'manager' limit 1),
    (select company_id from mk.company_members where user_id = auth.uid() and role = p_role and active limit 1))
$$;
create or replace function mk.notify(p_user uuid, p_kind text, p_data jsonb) returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is not null then perform public.notify(p_user, 'mk_' || p_kind, p_data); end if;
exception when others then null; -- une notification ne doit jamais bloquer une commande
end $$;
create or replace function mk.notify_admins(p_kind text, p_data jsonb) returns void language plpgsql security definer set search_path = public as $$
declare a record;
begin
  for a in select id from profiles where role::text in ('admin_main', 'admin_ops') and is_active loop
    perform mk.notify(a.id, p_kind, p_data);
  end loop;
end $$;
create or replace function mk.event(p_order uuid, p_status text, p_role text, p_note text default null) returns void
language sql security definer set search_path = mk, public as $$
  insert into mk.order_events (order_id, status, role, by_user, note) values (p_order, p_status, p_role, auth.uid(), p_note)
$$;
create or replace function mk.merchant_public(m mk.merchants) returns boolean language sql stable as $$
  select m.status = 'approved' and (not coalesce(((select value from mk.settings where key = 'platform')->>'require_subscription')::boolean, false)
                                    or coalesce(m.subscribed_until >= current_date, false))
$$;
create or replace function mk.merchant_card(m mk.merchants) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', m.id, 'name', m.name, 'description', m.description, 'governorate', m.governorate,
    'logo', m.logo_path, 'cover', m.cover_path, 'verified', m.verification = 'approved', 'rating', m.rating,
    'ratings_count', m.ratings_count, 'socials', m.socials, 'policies', m.policies, 'phone', m.phone,
    'products', (select count(*) from mk.products p where p.merchant_id = m.id and p.active))
$$;
create or replace function mk.product_card(p mk.products, m mk.merchants) returns jsonb language sql stable as $$
  select jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'image', p.images[1],
    'stock', p.stock, 'merchant_id', m.id, 'merchant', m.name, 'verified', m.verification = 'approved', 'rating', m.rating,
    'category_id', p.category_id, 'created_at', p.created_at, 'sold', p.sold)
$$;
create or replace function mk.terms_for(m mk.merchants) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'delivery', coalesce(nullif(m.policies->>'delivery', ''), d.value->>'delivery'),
    'returns', coalesce(nullif(m.policies->>'returns', ''), d.value->>'returns'),
    'warranty', coalesce(nullif(m.policies->>'warranty', ''), d.value->>'warranty'))
  from mk.settings d where d.key = 'agreement_terms'
$$;

-- ================================================================ CLIENT (visiteur et compte)
create or replace function public.mk_home() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'categories', (select coalesce(jsonb_agg(to_jsonb(c) order by c.sort), '[]') from mk.categories c),
    'stores', (select coalesce(jsonb_agg(mk.merchant_card(m) order by m.verification = 'approved' desc, m.ratings_count desc, m.created_at desc), '[]')
                 from (select * from mk.merchants m where mk.merchant_public(m) limit 12) m),
    'latest', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.created_at desc), '[]') from
                 (select p.* from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.merchant_public(m) order by p.created_at desc limit 12) p
                 join mk.merchants m on m.id = p.merchant_id),
    'popular', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.sold desc), '[]') from
                 (select p.* from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.merchant_public(m) order by p.sold desc, p.created_at desc limit 12) p
                 join mk.merchants m on m.id = p.merchant_id))
$$;
grant execute on function public.mk_home() to anon, authenticated;

create or replace function public.mk_search(p_q text default null, p_category int default null, p_merchant uuid default null, p_limit int default 40)
returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(mk.product_card(p, m)), '[]') from (
    select p.* from mk.products p join mk.merchants m on m.id = p.merchant_id
     where p.active and mk.merchant_public(m)
       and (p_category is null or p.category_id = p_category)
       and (p_merchant is null or p.merchant_id = p_merchant)
       and (nullif(btrim(coalesce(p_q, '')), '') is null
            or p.name ilike '%' || btrim(p_q) || '%' or p.description ilike '%' || btrim(p_q) || '%' or m.name ilike '%' || btrim(p_q) || '%')
     order by p.sold desc, p.created_at desc limit least(coalesce(p_limit, 40), 100)) p
  join mk.merchants m on m.id = p.merchant_id
$$;
grant execute on function public.mk_search(text, int, uuid, int) to anon, authenticated;

create or replace function public.mk_stores(p_q text default null) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(mk.merchant_card(m) order by m.verification = 'approved' desc, m.name), '[]')
    from mk.merchants m where mk.merchant_public(m) and (p_q is null or m.name ilike '%' || p_q || '%')
$$;
grant execute on function public.mk_stores(text) to anon, authenticated;

create or replace function public.mk_store(p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select mk.merchant_card(m) || jsonb_build_object('terms', mk.terms_for(m),
    'products', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.created_at desc), '[]') from mk.products p where p.merchant_id = m.id and p.active))
    from mk.merchants m where m.id = p_id and (mk.merchant_public(m) or m.owner_id = auth.uid() or mk.is_admin())
$$;
grant execute on function public.mk_store(uuid) to anon, authenticated;

create or replace function public.mk_product(p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select to_jsonb(p) || jsonb_build_object('merchant', mk.merchant_card(m), 'terms', mk.terms_for(m),
    'delivery_fee', coalesce((select (c.prices->>'default')::numeric from mk.companies c where c.id = m.preferred_company and c.status = 'approved'),
                             ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric))
    from mk.products p join mk.merchants m on m.id = p.merchant_id
   where p.id = p_id and ((p.active and mk.merchant_public(m)) or m.owner_id = auth.uid() or mk.is_admin())
$$;
grant execute on function public.mk_product(uuid) to anon, authenticated;

create or replace function public.mk_settings() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_object_agg(key, value) from mk.settings where key in ('platform', 'governorates')
$$;
grant execute on function public.mk_settings() to anon, authenticated;

-- Moi : compte, rôles (espaces auxquels j'ai accès)
create or replace function public.mk_me() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'account', (select to_jsonb(a) - 'phone8' from mk.accounts a where a.user_id = auth.uid()),
    'addresses', (select coalesce(jsonb_agg(to_jsonb(x) order by x.is_default desc, x.created_at), '[]') from mk.addresses x where x.user_id = auth.uid()),
    'merchant', (select jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'verification', m.verification, 'review_note', m.review_note,
                   'subscribed_until', m.subscribed_until) from mk.merchants m where m.owner_id = auth.uid()),
    'company', (select jsonb_build_object('id', c.id, 'name', c.name, 'status', c.status, 'review_note', c.review_note) from mk.companies c
                 where c.id = mk.my_company('manager')),
    'driver', (select jsonb_build_object('company_id', c.id, 'company', c.name) from mk.company_members cm join mk.companies c on c.id = cm.company_id
                where cm.user_id = auth.uid() and cm.role = 'driver' and cm.active and c.status = 'approved' limit 1),
    'admin', mk.is_admin())
$$;
grant execute on function public.mk_me() to authenticated;

create or replace function public.mk_save_profile(p_name text, p_phone text, p_language text default null) returns void
language plpgsql security definer set search_path = mk, public as $$
declare a mk.accounts;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 then raise exception 'Écrivez votre nom.'; end if;
  if mk.phone8(p_phone) is null then raise exception 'Numéro de téléphone invalide.'; end if;
  select * into a from mk.accounts where user_id = auth.uid();
  insert into mk.accounts (user_id, full_name, phone, phone8, language)
  values (auth.uid(), btrim(p_name), btrim(p_phone), mk.phone8(p_phone), coalesce(p_language, 'fr'))
  on conflict (user_id) do update set full_name = excluded.full_name,
    phone = excluded.phone, phone8 = excluded.phone8,
    -- changer de numéro demande une nouvelle vérification
    phone_verified_at = case when mk.accounts.phone8 = excluded.phone8 then mk.accounts.phone_verified_at end,
    language = coalesce(p_language, mk.accounts.language), updated_at = now();
end $$;
grant execute on function public.mk_save_profile(text, text, text) to authenticated;

create or replace function public.mk_save_address(p_id uuid, p_label text, p_address text, p_city text, p_governorate text, p_instructions text, p_default boolean)
returns uuid language plpgsql security definer set search_path = mk, public as $$
declare rid uuid;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_address, ''))) < 3 then raise exception 'Écrivez l''adresse.'; end if;
  if coalesce(p_default, false) then update mk.addresses set is_default = false where user_id = auth.uid(); end if;
  if p_id is null then
    insert into mk.addresses (user_id, label, address, city, governorate, instructions, is_default)
    values (auth.uid(), p_label, btrim(p_address), p_city, p_governorate, p_instructions,
            coalesce(p_default, false) or not exists (select 1 from mk.addresses where user_id = auth.uid()))
    returning id into rid;
  else
    update mk.addresses set label = p_label, address = btrim(p_address), city = p_city, governorate = p_governorate,
      instructions = p_instructions, is_default = coalesce(p_default, is_default)
     where id = p_id and user_id = auth.uid() returning id into rid;
  end if;
  return rid;
end $$;
grant execute on function public.mk_save_address(uuid, text, text, text, text, text, boolean) to authenticated;

create or replace function public.mk_delete_address(p_id uuid) returns void language sql security definer set search_path = mk, public as $$
  delete from mk.addresses where id = p_id and user_id = auth.uid()
$$;
grant execute on function public.mk_delete_address(uuid) to authenticated;

-- Code SMS : créé et vérifié côté serveur. La fonction d'envoi (service) appelle mk_phone_code_issue.
create or replace function public.mk_phone_code_issue(p_user uuid, p_phone text) returns text
language plpgsql security definer set search_path = mk, public, extensions as $$
declare c mk.phone_codes; code text := lpad((floor(random() * 1000000))::int::text, 6, '0');
begin
  if mk.phone8(p_phone) is null then raise exception 'Numéro invalide.'; end if;
  select * into c from mk.phone_codes where user_id = p_user;
  if c.user_id is not null and c.window_start > now() - interval '1 hour' and c.sent_count >= 5 then
    raise exception 'Trop de codes demandés. Réessayez dans une heure.';
  end if;
  if c.user_id is not null and c.expires_at - interval '9 minutes' > now() then
    raise exception 'Attendez une minute avant de redemander un code.';
  end if;
  insert into mk.phone_codes (user_id, phone, code_hash, expires_at, attempts, sent_count, window_start)
  values (p_user, p_phone, encode(extensions.digest(p_user::text || code, 'sha256'), 'hex'), now() + interval '10 minutes', 0, 1, now())
  on conflict (user_id) do update set phone = excluded.phone, code_hash = excluded.code_hash, expires_at = excluded.expires_at, attempts = 0,
    sent_count = case when mk.phone_codes.window_start > now() - interval '1 hour' then mk.phone_codes.sent_count + 1 else 1 end,
    window_start = case when mk.phone_codes.window_start > now() - interval '1 hour' then mk.phone_codes.window_start else now() end;
  return code;
end $$;
revoke all on function public.mk_phone_code_issue(uuid, text) from public, anon, authenticated;
grant execute on function public.mk_phone_code_issue(uuid, text) to service_role;

create or replace function public.mk_phone_verify(p_code text) returns boolean
language plpgsql security definer set search_path = mk, public, extensions as $$
declare c mk.phone_codes;
begin
  select * into c from mk.phone_codes where user_id = auth.uid() for update;
  if c.user_id is null or c.expires_at < now() then raise exception 'Code expiré. Demandez un nouveau code.'; end if;
  if c.attempts >= 5 then raise exception 'Trop d''essais. Demandez un nouveau code.'; end if;
  if c.code_hash <> encode(extensions.digest(auth.uid()::text || btrim(coalesce(p_code, '')), 'sha256'), 'hex') then
    update mk.phone_codes set attempts = attempts + 1 where user_id = auth.uid();
    raise exception 'Code incorrect.';
  end if;
  if exists (select 1 from mk.accounts where phone8 = mk.phone8(c.phone) and phone_verified_at is not null and user_id <> auth.uid()) then
    raise exception 'Ce numéro est déjà vérifié sur un autre compte.';
  end if;
  insert into mk.accounts (user_id, phone, phone8, phone_verified_at) values (auth.uid(), c.phone, mk.phone8(c.phone), now())
  on conflict (user_id) do update set phone = c.phone, phone8 = mk.phone8(c.phone), phone_verified_at = now(), updated_at = now();
  delete from mk.phone_codes where user_id = auth.uid();
  return true;
end $$;
grant execute on function public.mk_phone_verify(text) to authenticated;

-- Commander : une commande par commerçant, prix et stock vérifiés par le serveur, contrat v1 créé
create or replace function public.mk_place_order(p_merchant uuid, p_items jsonb, p_address_id uuid, p_payment text, p_client_key text)
returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare uid uuid := auth.uid(); a mk.accounts; ad mk.addresses; m mk.merchants; it jsonb; p mk.products; q int;
        items jsonb := '[]'; sub numeric := 0; fee numeric; o mk.orders; num text; vlabel text; vprice numeric;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  select * into o from mk.orders where client_id = uid and client_key = p_client_key;
  if o.id is not null then return jsonb_build_object('id', o.id, 'number', o.number, 'duplicate', true); end if;
  select * into a from mk.accounts where user_id = uid;
  if a.phone_verified_at is null then raise exception 'Vérifiez votre numéro de téléphone avant de commander.'; end if;
  if char_length(btrim(coalesce(a.full_name, ''))) < 2 then raise exception 'Complétez votre nom.'; end if;
  select * into ad from mk.addresses where id = p_address_id and user_id = uid;
  if ad.id is null then raise exception 'Choisissez une adresse de livraison.'; end if;
  select * into m from mk.merchants where id = p_merchant for share;
  if m.id is null or not mk.merchant_public(m) then raise exception 'Ce commerçant n''est pas disponible.'; end if;
  if m.owner_id = uid then raise exception 'Vous ne pouvez pas commander dans votre propre boutique.'; end if;
  if coalesce(p_payment, 'cod') <> 'cod' then raise exception 'Le paiement en ligne arrive bientôt. Choisissez le paiement à la livraison.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 30 then raise exception 'Panier vide.'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    q := greatest(1, least(coalesce((it->>'qty')::int, 1), 50));
    select * into p from mk.products where id = (it->>'product_id')::uuid and merchant_id = m.id and active for update;
    if p.id is null then raise exception 'Un produit n''est plus disponible.'; end if;
    vlabel := nullif(btrim(coalesce(it->>'variant', '')), '');
    vprice := p.price;
    if vlabel is not null then
      select coalesce((v->>'price')::numeric, p.price) into vprice from jsonb_array_elements(p.variants) v where v->>'label' = vlabel limit 1;
      if vprice is null then raise exception 'Variante introuvable : %', vlabel; end if;
    end if;
    if p.stock < q then raise exception 'Stock insuffisant pour « % » (reste %).', p.name, p.stock; end if;
    items := items || jsonb_build_array(jsonb_build_object('product_id', p.id, 'name', p.name, 'variant', vlabel, 'qty', q,
      'unit_price', vprice, 'total', vprice * q, 'image', p.images[1], 'specs', p.specs));
    sub := sub + vprice * q;
  end loop;
  fee := coalesce((select coalesce((c.prices->>ad.governorate)::numeric, (c.prices->>'default')::numeric) from mk.companies c
                    where c.id = m.preferred_company and c.status = 'approved'),
                  ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric, 7);
  num := 'LN-' || to_char(now(), 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5));
  insert into mk.orders (number, client_id, merchant_id, items, subtotal, delivery_fee, total, payment_method, customer_name, phone, phone8,
    address, city, governorate, instructions, delivery_code, cod_expected, client_key)
  values (num, uid, m.id, items, sub, fee, sub + fee, 'cod', a.full_name, a.phone, a.phone8, ad.address, ad.city, ad.governorate, ad.instructions,
    lpad((floor(random() * 10000))::int::text, 4, '0'), sub + fee, p_client_key)
  returning * into o;
  perform mk.event(o.id, 'pending_merchant', 'client');
  insert into mk.agreements (order_id, version, number, snapshot, client_accepted_at)
  values (o.id, 1, 'AC-' || substr(num, 4), jsonb_build_object(
    'order_number', num, 'version', 1,
    'customer', jsonb_build_object('name', a.full_name, 'phone', a.phone, 'phone_verified_at', a.phone_verified_at,
       'address', ad.address, 'city', ad.city, 'governorate', ad.governorate, 'instructions', ad.instructions),
    'merchant', jsonb_build_object('name', m.name, 'phone', m.phone, 'address', m.address, 'governorate', m.governorate,
       'verified', m.verification = 'approved', 'legal', m.legal),
    'items', items, 'subtotal', sub, 'delivery_fee', fee, 'total', sub + fee, 'payment', 'cod', 'terms', mk.terms_for(m)), now());
  perform mk.notify((select owner_id from mk.merchants where id = m.id), 'order_new', jsonb_build_object('order_id', o.id, 'number', num, 'total', o.total));
  return jsonb_build_object('id', o.id, 'number', num);
end $$;
grant execute on function public.mk_place_order(uuid, jsonb, uuid, text, text) to authenticated;

-- Une commande vue par quelqu'un qui y a droit (client, commerçant, société, livreur, admin) ; chacun voit ce dont il a besoin
create or replace function public.mk_order(p_id uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders; m mk.merchants; role text; j jsonb;
begin
  select * into o from mk.orders where id = p_id;
  if o.id is null then return null; end if;
  select * into m from mk.merchants where id = o.merchant_id;
  role := case when auth.uid() = o.client_id then 'client'
               when auth.uid() = m.owner_id then 'merchant'
               when o.driver_id = auth.uid() then 'driver'
               when o.company_id is not null and o.company_id = mk.my_company('manager') then 'company'
               when mk.is_admin() then 'admin' end;
  if role is null then raise exception 'Commande introuvable.'; end if;
  j := to_jsonb(o) - 'client_key' - 'phone8' || jsonb_build_object('viewer', role,
    'merchant', jsonb_build_object('id', m.id, 'name', m.name, 'phone', m.phone, 'address', m.address, 'verified', m.verification = 'approved'),
    'company', (select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone) from mk.companies c where c.id = o.company_id),
    'driver', (select jsonb_build_object('name', cm.name, 'phone', cm.phone) from mk.company_members cm where cm.user_id = o.driver_id and cm.company_id = o.company_id limit 1),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('status', e.status, 'role', e.role, 'note', e.note, 'at', e.created_at) order by e.id), '[]') from mk.order_events e where e.order_id = o.id),
    'agreement_versions', (select count(*) from mk.agreements g where g.order_id = o.id));
  -- Le code de livraison n'est montré qu'au client ; le livreur le demande au client
  if role <> 'client' then j := j - 'delivery_code'; end if;
  return j;
end $$;
grant execute on function public.mk_order(uuid) to authenticated;

create or replace function public.mk_my_orders() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'total', o.total, 'created_at', o.created_at,
    'merchant', m.name, 'items', jsonb_array_length(o.items), 'image', o.items->0->>'image', 'first', o.items->0->>'name') order by o.created_at desc), '[]')
    from mk.orders o join mk.merchants m on m.id = o.merchant_id where o.client_id = auth.uid()
$$;
grant execute on function public.mk_my_orders() to authenticated;

create or replace function public.mk_agreement(p_order uuid, p_version int default null) returns jsonb
language plpgsql stable security definer set search_path = mk, public as $$
declare g mk.agreements;
begin
  perform public.mk_order(p_order); -- contrôle d'accès
  select * into g from mk.agreements where order_id = p_order and (p_version is null or version = p_version) order by version desc limit 1;
  return to_jsonb(g) || jsonb_build_object('versions', (select jsonb_agg(jsonb_build_object('version', version, 'at', created_at, 'note', change_note) order by version)
    from mk.agreements where order_id = p_order));
end $$;
grant execute on function public.mk_agreement(uuid, int) to authenticated;

create or replace function public.mk_client_cancel(p_id uuid, p_reason text) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; it jsonb;
begin
  select * into o from mk.orders where id = p_id and client_id = auth.uid() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status not in ('pending_merchant', 'accepted', 'awaiting_assignment') then raise exception 'Trop tard pour annuler : la livraison a commencé.'; end if;
  if o.status <> 'pending_merchant' then
    for it in select * from jsonb_array_elements(o.items) loop
      update mk.products set stock = stock + (it->>'qty')::int, sold = greatest(0, sold - (it->>'qty')::int) where id = (it->>'product_id')::uuid;
    end loop;
  end if;
  update mk.orders set status = 'cancelled', reason = left(btrim(coalesce(p_reason, '')), 300), updated_at = now() where id = p_id;
  perform mk.event(p_id, 'cancelled', 'client', p_reason);
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'cancelled'));
end $$;
grant execute on function public.mk_client_cancel(uuid, text) to authenticated;

-- ================================================================ COMMERÇANT
create or replace function public.mk_merchant_register(p_name text, p_phone text, p_email text, p_address text, p_governorate text,
  p_description text, p_legal jsonb, p_socials jsonb) returns uuid language plpgsql security definer set search_path = mk, public as $$
declare mid uuid;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 or mk.phone8(p_phone) is null then raise exception 'Nom et téléphone obligatoires.'; end if;
  insert into mk.merchants (owner_id, name, phone, email, address, governorate, description, legal, socials)
  values (auth.uid(), btrim(p_name), btrim(p_phone), p_email, p_address, p_governorate, p_description, coalesce(p_legal, '{}'), coalesce(p_socials, '{}'))
  on conflict (owner_id) do update set name = excluded.name, phone = excluded.phone, email = excluded.email, address = excluded.address,
    governorate = excluded.governorate, description = excluded.description, legal = excluded.legal, socials = excluded.socials,
    status = case when mk.merchants.status = 'rejected' then 'pending' else mk.merchants.status end, updated_at = now()
  returning id into mid;
  insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', mid, 'submitted', null, auth.uid());
  perform mk.notify_admins('merchant_submitted', jsonb_build_object('merchant_id', mid, 'name', btrim(p_name)));
  return mid;
end $$;
grant execute on function public.mk_merchant_register(text, text, text, text, text, text, jsonb, jsonb) to authenticated;

create or replace function public.mk_merchant_update(p_description text, p_logo text, p_cover text, p_policies jsonb, p_socials jsonb, p_preferred_company uuid)
returns void language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant();
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  if (p_logo is not null and p_logo not like auth.uid()::text || '/%') or (p_cover is not null and p_cover not like auth.uid()::text || '/%') then raise exception 'Image invalide.'; end if;
  if p_preferred_company is not null and not exists (select 1 from mk.companies where id = p_preferred_company and status = 'approved') then raise exception 'Société de livraison indisponible.'; end if;
  update mk.merchants set description = coalesce(p_description, description), logo_path = coalesce(p_logo, logo_path), cover_path = coalesce(p_cover, cover_path),
    policies = coalesce(p_policies, policies), socials = coalesce(p_socials, socials), preferred_company = p_preferred_company, updated_at = now()
   where id = mid;
end $$;
grant execute on function public.mk_merchant_update(text, text, text, jsonb, jsonb, uuid) to authenticated;

create or replace function public.mk_merchant_add_document(p_kind text, p_path text) returns void language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant();
begin
  if mid is null then raise exception 'Inscrivez d''abord votre boutique.'; end if;
  if p_path not like auth.uid()::text || '/%' then raise exception 'Document invalide.'; end if;
  insert into mk.merchant_documents (merchant_id, kind, path) values (mid, left(p_kind, 40), p_path);
end $$;
grant execute on function public.mk_merchant_add_document(text, text) to authenticated;

create or replace function public.mk_merchant_dashboard() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'merchant', (select to_jsonb(m) from mk.merchants m where m.id = mk.my_merchant()),
    'documents', (select coalesce(jsonb_agg(jsonb_build_object('kind', d.kind, 'at', d.created_at)), '[]') from mk.merchant_documents d where d.merchant_id = mk.my_merchant()),
    'history', (select coalesce(jsonb_agg(jsonb_build_object('status', e.status, 'note', e.note, 'at', e.created_at) order by e.created_at desc), '[]')
                  from mk.review_events e where e.target = 'merchant' and e.target_id = mk.my_merchant()),
    'counts', (select jsonb_build_object(
        'total', count(*), 'pending', count(*) filter (where status = 'pending_merchant'),
        'accepted', count(*) filter (where status not in ('pending_merchant', 'rejected', 'cancelled')),
        'rejected', count(*) filter (where status = 'rejected'), 'delivered', count(*) filter (where status = 'delivered'),
        'returned', count(*) filter (where status in ('refused', 'failed', 'returning', 'returned')),
        'sales', coalesce(sum(subtotal) filter (where status = 'delivered'), 0),
        'sales_30d', coalesce(sum(subtotal) filter (where status = 'delivered' and created_at > now() - interval '30 days'), 0))
        from mk.orders where merchant_id = mk.my_merchant()),
    'products', (select count(*) from mk.products where merchant_id = mk.my_merchant()))
$$;
grant execute on function public.mk_merchant_dashboard() to authenticated;

create or replace function public.mk_merchant_products() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at desc), '[]') from mk.products p where p.merchant_id = mk.my_merchant()
$$;
grant execute on function public.mk_merchant_products() to authenticated;

create or replace function public.mk_product_save(p_id uuid, p_name text, p_description text, p_category int, p_price numeric, p_old_price numeric,
  p_stock int, p_images text[], p_specs jsonb, p_variants jsonb, p_active boolean) returns uuid language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); rid uuid; img text;
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  foreach img in array coalesce(p_images, '{}') loop
    if img not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  end loop;
  if coalesce(array_length(p_images, 1), 0) > 8 then raise exception '8 photos maximum.'; end if;
  if p_price is null or p_price <= 0 then raise exception 'Prix invalide.'; end if;
  if p_old_price is not null and p_old_price <= p_price then raise exception 'L''ancien prix doit être plus haut.'; end if;
  if p_id is null then
    insert into mk.products (merchant_id, name, description, category_id, price, old_price, stock, images, specs, variants, active)
    values (mid, btrim(p_name), p_description, p_category, p_price, p_old_price, greatest(coalesce(p_stock, 0), 0), coalesce(p_images, '{}'),
            coalesce(p_specs, '[]'), coalesce(p_variants, '[]'), coalesce(p_active, true))
    returning id into rid;
  else
    update mk.products set name = btrim(p_name), description = p_description, category_id = p_category, price = p_price, old_price = p_old_price,
      stock = greatest(coalesce(p_stock, 0), 0), images = coalesce(p_images, '{}'), specs = coalesce(p_specs, '[]'), variants = coalesce(p_variants, '[]'),
      active = coalesce(p_active, active), updated_at = now()
     where id = p_id and merchant_id = mid returning id into rid;
    if rid is null then raise exception 'Produit introuvable.'; end if;
  end if;
  return rid;
end $$;
grant execute on function public.mk_product_save(uuid, text, text, int, numeric, numeric, int, text[], jsonb, jsonb, boolean) to authenticated;

create or replace function public.mk_product_delete(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  -- jamais effacé s'il a des commandes : on le désactive
  if exists (select 1 from mk.orders o, jsonb_array_elements(o.items) x where x->>'product_id' = p_id::text) then
    update mk.products set active = false, updated_at = now() where id = p_id and merchant_id = mk.my_merchant();
  else
    delete from mk.products where id = p_id and merchant_id = mk.my_merchant();
  end if;
end $$;
grant execute on function public.mk_product_delete(uuid) to authenticated;

create or replace function public.mk_merchant_orders(p_filter text default 'all') returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'total', o.total, 'created_at', o.created_at,
    'customer', o.customer_name, 'governorate', o.governorate, 'items', jsonb_array_length(o.items), 'first', o.items->0->>'name',
    'company', (select name from mk.companies c where c.id = o.company_id)) order by o.created_at desc), '[]')
    from mk.orders o where o.merchant_id = mk.my_merchant()
     and (p_filter = 'all' or (p_filter = 'pending' and o.status = 'pending_merchant')
          or (p_filter = 'active' and o.status in ('accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery'))
          or (p_filter = 'done' and o.status in ('delivered', 'rejected', 'cancelled'))
          or (p_filter = 'returns' and o.status in ('refused', 'failed', 'return_requested', 'returning', 'returned')))
$$;
grant execute on function public.mk_merchant_orders(text) to authenticated;

-- Fiabilité d'un client (seulement pour un commerçant chez qui il a commandé) : compteurs, pas d'historique des autres boutiques
create or replace function public.mk_client_reliability(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_order;
  if o.id is null or (o.merchant_id is distinct from mk.my_merchant() and not mk.is_admin()) then return null; end if;
  return (select jsonb_build_object('orders', count(*), 'delivered', count(*) filter (where status = 'delivered'),
     'refused', count(*) filter (where status in ('refused')), 'cancelled', count(*) filter (where status = 'cancelled'),
     'with_you', count(*) filter (where merchant_id = o.merchant_id))
     from mk.orders where phone8 = o.phone8);
end $$;
grant execute on function public.mk_client_reliability(uuid) to authenticated;

-- Accepter (contrat confirmé par le commerçant, stock réservé) ou refuser avec une raison
create or replace function public.mk_merchant_decide(p_id uuid, p_accept boolean, p_reason text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; it jsonb; ok int;
begin
  select * into o from mk.orders where id = p_id and merchant_id = mk.my_merchant() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status <> 'pending_merchant' then raise exception 'Commande déjà traitée.'; end if;
  if p_accept then
    for it in select * from jsonb_array_elements(o.items) loop
      update mk.products set stock = stock - (it->>'qty')::int, sold = sold + (it->>'qty')::int
       where id = (it->>'product_id')::uuid and stock >= (it->>'qty')::int;
      get diagnostics ok = row_count;
      if ok = 0 then raise exception 'Stock insuffisant pour « % ». Mettez le stock à jour ou refusez.', it->>'name'; end if;
    end loop;
    update mk.orders set status = 'awaiting_assignment', updated_at = now() where id = p_id;
    perform mk.event(p_id, 'accepted', 'merchant');
    perform mk.event(p_id, 'awaiting_assignment', 'system');
    update mk.agreements set merchant_accepted_at = now() where order_id = p_id and version = (select max(version) from mk.agreements where order_id = p_id);
    perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'accepted'));
  else
    if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Donnez une raison au client.'; end if;
    update mk.orders set status = 'rejected', reason = left(btrim(p_reason), 300), updated_at = now() where id = p_id;
    perform mk.event(p_id, 'rejected', 'merchant', p_reason);
    perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'rejected', 'reason', btrim(p_reason)));
  end if;
end $$;
grant execute on function public.mk_merchant_decide(uuid, boolean, text) to authenticated;

-- Sociétés proposées pour une commande : desservent le gouvernorat, prix, performance
create or replace function public.mk_companies_for(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_order and merchant_id = mk.my_merchant();
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  return (select coalesce(jsonb_agg(x order by (x->>'preferred')::boolean desc, (x->>'price')::numeric, (x->>'success')::numeric desc nulls last), '[]') from (
    select jsonb_build_object('id', c.id, 'name', c.name, 'phone', c.phone,
      'price', coalesce((c.prices->>o.governorate)::numeric, (c.prices->>'default')::numeric),
      'preferred', c.id = (select preferred_company from mk.merchants where id = o.merchant_id),
      'delivered', (select count(*) from mk.orders x where x.company_id = c.id and x.status = 'delivered'),
      'success', (select round(100.0 * count(*) filter (where x.status = 'delivered') / nullif(count(*) filter (where x.status in ('delivered', 'refused', 'failed', 'returned', 'returning')), 0))
                    from mk.orders x where x.company_id = c.id),
      'drivers', (select count(*) from mk.company_members cm where cm.company_id = c.id and cm.role = 'driver' and cm.active)) x
      from mk.companies c where c.status = 'approved' and (cardinality(c.governorates) = 0 or o.governorate = any(c.governorates))) z);
end $$;
grant execute on function public.mk_companies_for(uuid) to authenticated;

-- Le commerçant confie le colis à une société (jamais avant son acceptation)
create or replace function public.mk_assign_company(p_id uuid, p_company uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; c mk.companies;
begin
  select * into o from mk.orders where id = p_id and merchant_id = mk.my_merchant() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status <> 'awaiting_assignment' then raise exception 'Acceptez d''abord la commande (ou elle est déjà confiée).'; end if;
  select * into c from mk.companies where id = p_company and status = 'approved';
  if c.id is null then raise exception 'Société de livraison indisponible.'; end if;
  update mk.orders set company_id = c.id, status = 'assigned_company', updated_at = now() where id = p_id;
  perform mk.event(p_id, 'assigned_company', 'merchant', c.name);
  perform mk.notify(c.owner_id, 'parcel_new', jsonb_build_object('order_id', p_id, 'number', o.number, 'governorate', o.governorate));
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'assigned_company'));
end $$;
grant execute on function public.mk_assign_company(uuid, uuid) to authenticated;

-- ================================================================ SOCIÉTÉ DE LIVRAISON
create or replace function public.mk_company_register(p_name text, p_phone text, p_email text, p_address text, p_legal jsonb,
  p_governorates text[], p_prices jsonb) returns uuid language plpgsql security definer set search_path = mk, public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 or mk.phone8(p_phone) is null then raise exception 'Nom et téléphone obligatoires.'; end if;
  select id into cid from mk.companies where owner_id = auth.uid();
  if cid is null then
    insert into mk.companies (owner_id, name, phone, email, address, legal, governorates, prices)
    values (auth.uid(), btrim(p_name), btrim(p_phone), p_email, p_address, coalesce(p_legal, '{}'), coalesce(p_governorates, '{}'), coalesce(p_prices, '{"default":7}'))
    returning id into cid;
    insert into mk.company_members (company_id, user_id, role, name, phone) values (cid, auth.uid(), 'manager', btrim(p_name), btrim(p_phone));
  else
    update mk.companies set name = btrim(p_name), phone = btrim(p_phone), email = p_email, address = p_address, legal = coalesce(p_legal, legal),
      governorates = coalesce(p_governorates, governorates), prices = coalesce(p_prices, prices),
      status = case when status = 'rejected' then 'pending' else status end, updated_at = now()
     where id = cid;
  end if;
  insert into mk.review_events (target, target_id, status, by_user) values ('company', cid, 'submitted', auth.uid());
  perform mk.notify_admins('company_submitted', jsonb_build_object('company_id', cid, 'name', btrim(p_name)));
  return cid;
end $$;
grant execute on function public.mk_company_register(text, text, text, text, jsonb, text[], jsonb) to authenticated;

create or replace function public.mk_company_dashboard() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'company', (select to_jsonb(c) from mk.companies c where c.id = mk.my_company('manager')),
    'counts', (select jsonb_build_object('total', count(*), 'new', count(*) filter (where status = 'assigned_company'),
        'assigned', count(*) filter (where status = 'assigned_driver'),
        'transit', count(*) filter (where status in ('picked_up', 'in_transit', 'out_for_delivery')),
        'delivered', count(*) filter (where status = 'delivered'), 'refused', count(*) filter (where status in ('refused', 'failed')),
        'returned', count(*) filter (where status in ('returning', 'returned')),
        'cod_expected', coalesce(sum(cod_expected) filter (where status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')), 0),
        'cod_collected', coalesce(sum(cod_collected), 0),
        'fees', coalesce(sum(delivery_fee) filter (where status = 'delivered'), 0))
        from mk.orders where company_id = mk.my_company('manager')),
    'drivers', (select coalesce(jsonb_agg(jsonb_build_object('user_id', cm.user_id, 'name', cm.name, 'phone', cm.phone, 'vehicle', cm.vehicle, 'active', cm.active,
        'current', (select count(*) from mk.orders o where o.driver_id = cm.user_id and o.status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')),
        'delivered', (select count(*) from mk.orders o where o.driver_id = cm.user_id and o.status = 'delivered'),
        'refused', (select count(*) from mk.orders o where o.driver_id = cm.user_id and o.status in ('refused', 'failed')),
        'cod_held', (select coalesce(sum(cod_collected), 0) from mk.orders o where o.driver_id = cm.user_id and o.company_id = cm.company_id))
        order by cm.active desc, cm.name), '[]')
        from mk.company_members cm where cm.company_id = mk.my_company('manager') and cm.role = 'driver'))
$$;
grant execute on function public.mk_company_dashboard() to authenticated;

create or replace function public.mk_company_parcels(p_filter text default 'all') returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'merchant', m.name, 'merchant_address', m.address,
      'customer', o.customer_name, 'governorate', o.governorate, 'city', o.city, 'address', o.address, 'cod', o.cod_expected,
      'driver', (select name from mk.company_members cm where cm.user_id = o.driver_id and cm.company_id = o.company_id limit 1),
      'assigned_at', (select max(e.created_at) from mk.order_events e where e.order_id = o.id and e.status = 'assigned_company'),
      'updated_at', o.updated_at) order by o.updated_at desc), '[]')
    from mk.orders o join mk.merchants m on m.id = o.merchant_id
   where o.company_id = mk.my_company('manager')
     and (p_filter = 'all' or (p_filter = 'new' and o.status = 'assigned_company')
          or (p_filter = 'active' and o.status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery'))
          or (p_filter = 'done' and o.status = 'delivered')
          or (p_filter = 'returns' and o.status in ('refused', 'failed', 'returning', 'returned')))
$$;
grant execute on function public.mk_company_parcels(text) to authenticated;

-- Ajouter un livreur : il doit déjà avoir un compte Lena (e-mail)
create or replace function public.mk_company_add_driver(p_email text, p_name text, p_phone text, p_vehicle text) returns void
language plpgsql security definer set search_path = mk, public, auth as $$
declare cid uuid := mk.my_company('manager'); u uuid;
begin
  if cid is null or not exists (select 1 from mk.companies where id = cid and status = 'approved') then raise exception 'Votre société doit être approuvée.'; end if;
  select id into u from auth.users where lower(email) = lower(btrim(p_email)) and deleted_at is null;
  if u is null then raise exception 'Aucun compte avec cet e-mail. Le livreur crée d''abord son compte dans l''application.'; end if;
  if exists (select 1 from mk.company_members where user_id = u and role = 'driver' and active and company_id <> cid) then
    raise exception 'Ce livreur travaille déjà pour une autre société.';
  end if;
  insert into mk.company_members (company_id, user_id, role, name, phone, vehicle)
  values (cid, u, 'driver', btrim(p_name), btrim(p_phone), p_vehicle)
  on conflict (company_id, user_id) do update set role = 'driver', name = excluded.name, phone = excluded.phone, vehicle = excluded.vehicle, active = true;
  perform mk.notify(u, 'driver_added', jsonb_build_object('company', (select name from mk.companies where id = cid)));
end $$;
grant execute on function public.mk_company_add_driver(text, text, text, text) to authenticated;

create or replace function public.mk_company_driver_active(p_user uuid, p_active boolean) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if p_active = false and exists (select 1 from mk.orders where driver_id = p_user and company_id = mk.my_company('manager')
                                  and status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')) then
    raise exception 'Ce livreur a des colis en cours : réaffectez-les d''abord.';
  end if;
  update mk.company_members set active = p_active where user_id = p_user and company_id = mk.my_company('manager') and role = 'driver';
end $$;
grant execute on function public.mk_company_driver_active(uuid, boolean) to authenticated;

-- Affecter / réaffecter un colis à un livreur de la société
create or replace function public.mk_company_dispatch(p_id uuid, p_driver uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; cid uuid := mk.my_company('manager');
begin
  select * into o from mk.orders where id = p_id and company_id = cid for update;
  if o.id is null then raise exception 'Colis introuvable.'; end if;
  if o.status not in ('assigned_company', 'assigned_driver') then raise exception 'Ce colis est déjà en route : il ne peut plus être réaffecté ici.'; end if;
  if not exists (select 1 from mk.company_members where company_id = cid and user_id = p_driver and role = 'driver' and active) then raise exception 'Livreur introuvable.'; end if;
  update mk.orders set driver_id = p_driver, status = 'assigned_driver', updated_at = now() where id = p_id;
  perform mk.event(p_id, 'assigned_driver', 'company', (select name from mk.company_members where company_id = cid and user_id = p_driver));
  perform mk.notify(p_driver, 'task_new', jsonb_build_object('order_id', p_id, 'number', o.number, 'governorate', o.governorate));
  if o.driver_id is not null and o.driver_id <> p_driver then
    perform mk.notify(o.driver_id, 'task_removed', jsonb_build_object('order_id', p_id, 'number', o.number));
  end if;
end $$;
grant execute on function public.mk_company_dispatch(uuid, uuid) to authenticated;

-- ================================================================ LIVREUR
create or replace function public.mk_driver_tasks(p_filter text default 'current') returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'customer', o.customer_name,
      'address', o.address, 'city', o.city, 'governorate', o.governorate, 'cod', o.cod_expected, 'merchant', m.name, 'updated_at', o.updated_at)
      order by o.updated_at desc), '[]')
    from mk.orders o join mk.merchants m on m.id = o.merchant_id
   where o.driver_id = auth.uid()
     and ((p_filter = 'current' and o.status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery'))
          or (p_filter = 'done' and o.status = 'delivered')
          or (p_filter = 'returns' and o.status in ('refused', 'failed', 'returning', 'returned')))
$$;
grant execute on function public.mk_driver_tasks(text) to authenticated;

-- Étapes du livreur. Livré = code du client + montant encaissé (+ photo). Refus / échec = raison obligatoire.
create or replace function public.mk_driver_step(p_id uuid, p_step text, p_code text default null, p_amount numeric default null,
  p_reason text default null, p_proof text default null) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; nxt text; m_owner uuid;
begin
  select * into o from mk.orders where id = p_id and driver_id = auth.uid() for update;
  if o.id is null then raise exception 'Colis introuvable.'; end if;
  nxt := case
    when p_step = 'picked_up' and o.status = 'assigned_driver' then 'picked_up'
    when p_step = 'in_transit' and o.status = 'picked_up' then 'in_transit'
    when p_step = 'out_for_delivery' and o.status in ('picked_up', 'in_transit') then 'out_for_delivery'
    when p_step = 'delivered' and o.status in ('in_transit', 'out_for_delivery') then 'delivered'
    when p_step in ('refused', 'failed') and o.status in ('in_transit', 'out_for_delivery') then p_step
    when p_step = 'returning' and o.status in ('refused', 'failed') then 'returning'
    when p_step = 'returned' and o.status = 'returning' then 'returned' end;
  if nxt is null then raise exception 'Étape impossible pour ce colis.'; end if;
  if p_proof is not null and p_proof not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  if nxt = 'delivered' then
    if btrim(coalesce(p_code, '')) <> o.delivery_code then raise exception 'Code du client incorrect.'; end if;
    if p_amount is null or p_amount < 0 then raise exception 'Écrivez le montant encaissé.'; end if;
    update mk.orders set status = 'delivered', cod_collected = p_amount, cod_collected_at = now(),
      payment_status = case when p_amount >= o.cod_expected then 'collected' else payment_status end,
      proof_path = coalesce(p_proof, proof_path), updated_at = now() where id = p_id;
  elsif nxt in ('refused', 'failed') then
    if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Choisissez une raison.'; end if;
    update mk.orders set status = nxt, reason = left(btrim(p_reason), 300), proof_path = coalesce(p_proof, proof_path), updated_at = now() where id = p_id;
  else
    update mk.orders set status = nxt, updated_at = now() where id = p_id;
  end if;
  perform mk.event(p_id, nxt, 'driver', coalesce(p_reason, case when nxt = 'delivered' then p_amount::text end));
  select owner_id into m_owner from mk.merchants where id = o.merchant_id;
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', nxt));
  if nxt in ('delivered', 'refused', 'failed', 'returned') then
    perform mk.notify(m_owner, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', nxt, 'reason', p_reason));
    perform mk.notify((select owner_id from mk.companies where id = o.company_id), 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', nxt));
  end if;
end $$;
grant execute on function public.mk_driver_step(uuid, text, text, numeric, text, text) to authenticated;

-- ================================================================ ADMIN
create or replace function public.mk_admin_dashboard() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'customers', (select count(*) from mk.accounts where phone_verified_at is not null),
    'merchants', (select count(*) from mk.merchants), 'verified', (select count(*) from mk.merchants where verification = 'approved'),
    'merchants_pending', (select count(*) from mk.merchants where status in ('pending', 'under_review')),
    'subscribed', (select count(*) from mk.merchants where subscribed_until >= current_date),
    'companies', (select count(*) from mk.companies where status = 'approved'),
    'companies_pending', (select count(*) from mk.companies where status in ('pending', 'under_review')),
    'drivers', (select count(*) from mk.company_members where role = 'driver' and active),
    'orders', (select count(*) from mk.orders), 'delivered', (select count(*) from mk.orders where status = 'delivered'),
    'refused', (select count(*) from mk.orders where status in ('refused', 'failed')),
    'returned', (select count(*) from mk.orders where status in ('returning', 'returned')),
    'gmv', (select coalesce(sum(subtotal), 0) from mk.orders where status = 'delivered'),
    'cod_collected', (select coalesce(sum(cod_collected), 0) from mk.orders));
end $$;
grant execute on function public.mk_admin_dashboard() to authenticated;

create or replace function public.mk_admin_merchants(p_status text default null) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(m) || jsonb_build_object(
      'documents', (select coalesce(jsonb_agg(jsonb_build_object('kind', d.kind, 'path', d.path, 'at', d.created_at)), '[]') from mk.merchant_documents d where d.merchant_id = m.id),
      'history', (select coalesce(jsonb_agg(jsonb_build_object('status', e.status, 'note', e.note, 'at', e.created_at) order by e.created_at desc), '[]') from mk.review_events e where e.target = 'merchant' and e.target_id = m.id),
      'orders', (select count(*) from mk.orders o where o.merchant_id = m.id),
      'email_login', (select email from auth.users u where u.id = m.owner_id)) order by m.created_at desc), '[]')
    from mk.merchants m where p_status is null or m.status = p_status);
end $$;
grant execute on function public.mk_admin_merchants(text) to authenticated;

-- Décision sur un commerçant : statut de la boutique + badge LENA VERIFIED + abonnement
create or replace function public.mk_admin_merchant_review(p_id uuid, p_status text, p_verification text, p_note text, p_subscribed_until date default null)
returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select * into m from mk.merchants where id = p_id for update;
  if m.id is null then raise exception 'Commerçant introuvable.'; end if;
  if p_status not in ('pending', 'under_review', 'approved', 'rejected', 'suspended') or p_verification not in ('pending', 'under_review', 'approved', 'rejected', 'suspended', 'expired') then
    raise exception 'Statut invalide.';
  end if;
  if p_status in ('rejected', 'suspended') and char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  update mk.merchants set status = p_status, verification = p_verification, review_note = nullif(btrim(coalesce(p_note, '')), ''),
    verified_at = case when p_verification = 'approved' and m.verification <> 'approved' then now() else verified_at end,
    subscribed_until = coalesce(p_subscribed_until, subscribed_until), updated_at = now()
   where id = p_id;
  insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', p_id, p_status || ' / ' || p_verification, p_note, auth.uid());
  perform public.admin_log(auth.uid(), 'mk_merchant_review', 'mk_merchant', p_id::text, jsonb_build_object('status', p_status, 'verification', p_verification, 'note', p_note));
  perform mk.notify(m.owner_id, 'merchant_review', jsonb_build_object('status', p_status, 'verification', p_verification, 'note', p_note));
end $$;
grant execute on function public.mk_admin_merchant_review(uuid, text, text, text, date) to authenticated;

create or replace function public.mk_admin_companies() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(c) || jsonb_build_object(
      'drivers', (select count(*) from mk.company_members cm where cm.company_id = c.id and cm.role = 'driver' and cm.active),
      'parcels', (select count(*) from mk.orders o where o.company_id = c.id),
      'delivered', (select count(*) from mk.orders o where o.company_id = c.id and o.status = 'delivered'),
      'returns', (select count(*) from mk.orders o where o.company_id = c.id and o.status in ('refused', 'failed', 'returning', 'returned')),
      'history', (select coalesce(jsonb_agg(jsonb_build_object('status', e.status, 'note', e.note, 'at', e.created_at) order by e.created_at desc), '[]') from mk.review_events e where e.target = 'company' and e.target_id = c.id))
      order by c.created_at desc), '[]') from mk.companies c);
end $$;
grant execute on function public.mk_admin_companies() to authenticated;

create or replace function public.mk_admin_company_review(p_id uuid, p_status text, p_note text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare c mk.companies;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_status not in ('pending', 'under_review', 'approved', 'rejected', 'suspended') then raise exception 'Statut invalide.'; end if;
  if p_status in ('rejected', 'suspended') and char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  update mk.companies set status = p_status, review_note = nullif(btrim(coalesce(p_note, '')), ''), updated_at = now() where id = p_id returning * into c;
  if c.id is null then raise exception 'Société introuvable.'; end if;
  insert into mk.review_events (target, target_id, status, note, by_user) values ('company', p_id, p_status, p_note, auth.uid());
  perform public.admin_log(auth.uid(), 'mk_company_review', 'mk_company', p_id::text, jsonb_build_object('status', p_status, 'note', p_note));
  perform mk.notify(c.owner_id, 'company_review', jsonb_build_object('status', p_status, 'note', p_note));
end $$;
grant execute on function public.mk_admin_company_review(uuid, text, text) to authenticated;

create or replace function public.mk_admin_orders(p_status text default null, p_q text default null) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'total', o.total, 'created_at', o.created_at,
      'customer', o.customer_name, 'phone', o.phone, 'merchant', m.name, 'company', (select name from mk.companies c where c.id = o.company_id))
      order by o.created_at desc), '[]')
    from (select * from mk.orders where (p_status is null or status = p_status)
            and (p_q is null or number ilike '%' || p_q || '%' or customer_name ilike '%' || p_q || '%' or phone8 like '%' || regexp_replace(p_q, '\D', '', 'g') || '%')
          order by created_at desc limit 300) o
    join mk.merchants m on m.id = o.merchant_id);
end $$;
grant execute on function public.mk_admin_orders(text, text) to authenticated;

create or replace function public.mk_admin_customers(p_q text default null) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('user_id', a.user_id, 'name', a.full_name, 'phone', a.phone, 'verified', a.phone_verified_at is not null,
      'orders', (select count(*) from mk.orders o where o.client_id = a.user_id),
      'delivered', (select count(*) from mk.orders o where o.client_id = a.user_id and o.status = 'delivered'),
      'refused', (select count(*) from mk.orders o where o.client_id = a.user_id and o.status = 'refused'),
      'created_at', a.created_at) order by a.created_at desc), '[]')
    from mk.accounts a where p_q is null or a.full_name ilike '%' || p_q || '%' or a.phone8 like '%' || regexp_replace(p_q, '\D', '', 'g') || '%');
end $$;
grant execute on function public.mk_admin_customers(text) to authenticated;

create or replace function public.mk_admin_settings_save(p_platform jsonb) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if public.admin_role_any() <> 'admin_main' then raise exception 'Réservé à l''administrateur principal.'; end if;
  update mk.settings set value = value || p_platform, updated_at = now() where key = 'platform';
  perform public.admin_log(auth.uid(), 'mk_settings', 'mk_settings', 'platform', p_platform);
end $$;
grant execute on function public.mk_admin_settings_save(jsonb) to authenticated;

-- ================================================================ Stockage
insert into storage.buckets (id, name, public) values ('mk-public', 'mk-public', true) on conflict (id) do nothing;
insert into storage.buckets (id, name, public) values ('mk-private', 'mk-private', false) on conflict (id) do nothing;
drop policy if exists "mk public: depot dans mon dossier" on storage.objects;
create policy "mk public: depot dans mon dossier" on storage.objects for insert to authenticated
  with check (bucket_id = 'mk-public' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "mk private: depot dans mon dossier" on storage.objects;
create policy "mk private: depot dans mon dossier" on storage.objects for insert to authenticated
  with check (bucket_id = 'mk-private' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "mk private: lire le mien ou admin" on storage.objects;
create policy "mk private: lire le mien ou admin" on storage.objects for select to authenticated
  using (bucket_id = 'mk-private' and ((storage.foldername(name))[1] = auth.uid()::text or public.admin_role_any() is not null));
