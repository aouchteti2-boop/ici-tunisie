-- 072 « Quartier + » : 16 nouveautés
-- Client : paniers de la semaine, commande cadeau, mode Ramadan / Aïd, liste de courses partagée,
--          ouvert près de moi, alerte baisse de prix.
-- Commerce : happy hours, précommande (heure de retrait), packs entre voisins, carnet de crédit (kridi), événements.
-- Pro : contrats d'entretien, avant / après, prix fixes réservables.
-- Livreur : courses « 9adhia » (achats + ticket), carte des commandes.

-- ═════════ Produits : panier, étiquettes, partenaire ═════════
alter table public.commerce_products
  add column if not exists is_basket boolean not null default false,
  add column if not exists basket_contents text check (basket_contents is null or length(basket_contents) <= 600),
  add column if not exists tags text[] not null default '{}',
  add column if not exists partner_id uuid references public.profiles(id) on delete set null,
  add column if not exists partner_status text check (partner_status in ('pending', 'accepted', 'declined'));
create index if not exists commerce_products_basket_idx on public.commerce_products (commerce_id) where is_basket;
create index if not exists commerce_products_tags_idx on public.commerce_products using gin (tags);
create index if not exists commerce_products_partner_idx on public.commerce_products (partner_id);

-- Produits mis en avant dans la zone : paniers ('basket') ou une étiquette ('ramadan', 'aid')
create or replace function public.zone_products(p_kind text, p_governorate smallint, p_delegation integer default null)
returns setof jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'title', p.title, 'description', p.description, 'price', p.price,
           'flash_price', public.product_flash_price(p.id), 'image_path', p.image_path, 'is_basket', p.is_basket,
           'basket_contents', p.basket_contents, 'tags', p.tags, 'commerce_id', p.commerce_id,
           'shop', pp.business_name, 'shop_photo', pp.photo_path,
           'partner', case when p.partner_status = 'accepted' then (select business_name from professional_profiles where user_id = p.partner_id) end)
    from commerce_products p
    join professional_profiles pp on pp.user_id = p.commerce_id
   where p.is_active and p.deleted_at is null and coalesce(p.availability, 'in_stock') <> 'out_of_stock'
     and public.pro_is_public_commerce(p.commerce_id)
     and (p_governorate is null or public.pro_in_zone(p.commerce_id, p_governorate, p_delegation))
     and case when p_kind = 'basket' then p.is_basket
              when p_kind = 'bundle' then p.partner_status = 'accepted'
              else p_kind = any (p.tags) end
   order by p.updated_at desc
   limit 40
$$;

-- Packs entre voisins : le commerçant A propose, le commerçant B accepte
create or replace function public.bundle_propose(p_product uuid, p_partner uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if p_partner = me then raise exception 'Choisissez un autre commerce.'; end if;
  if not public.pro_is_public_commerce(p_partner) then raise exception 'Ce commerce n''est pas disponible.'; end if;
  update commerce_products set partner_id = p_partner, partner_status = 'pending', updated_at = now()
   where id = p_product and commerce_id = me and deleted_at is null;
  if not found then raise exception 'Produit introuvable.'; end if;
  perform public.notify(p_partner, 'bundle_proposed', jsonb_build_object('product_id', p_product,
          'shop', (select business_name from professional_profiles where user_id = me)));
end $$;

create or replace function public.bundle_answer(p_product uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); owner uuid;
begin
  update commerce_products set partner_status = case when p_accept then 'accepted' else 'declined' end, updated_at = now()
   where id = p_product and partner_id = me and partner_status = 'pending' returning commerce_id into owner;
  if owner is null then raise exception 'Proposition introuvable.'; end if;
  perform public.notify(owner, 'bundle_answered', jsonb_build_object('product_id', p_product, 'accepted', p_accept,
          'shop', (select business_name from professional_profiles where user_id = me)));
end $$;

create or replace function public.bundle_remove(p_product uuid)
returns void language sql security definer set search_path = public as $$
  update commerce_products set partner_id = null, partner_status = null, updated_at = now()
   where id = p_product and (commerce_id = auth.uid() or partner_id = auth.uid())
$$;

create or replace function public.my_bundles()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'title', p.title, 'price', p.price, 'image_path', p.image_path,
           'status', p.partner_status, 'mine', p.commerce_id = auth.uid(),
           'owner_shop', (select business_name from professional_profiles where user_id = p.commerce_id),
           'partner_shop', (select business_name from professional_profiles where user_id = p.partner_id))
    from commerce_products p
   where p.partner_id is not null and p.deleted_at is null and (p.commerce_id = auth.uid() or p.partner_id = auth.uid())
   order by p.updated_at desc
$$;

-- ═════════ Happy hours (remise automatique aux heures calmes) ═════════
create table if not exists public.happy_hours (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.profiles(id) on delete cascade,
  weekdays smallint[] not null check (cardinality(weekdays) between 1 and 7 and weekdays <@ array[1,2,3,4,5,6,7]::smallint[]),
  start_time time not null,
  end_time time not null check (end_time > start_time),
  percent smallint not null check (percent between 5 and 70),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists happy_hours_commerce_idx on public.happy_hours (commerce_id);
alter table public.happy_hours enable row level security;
drop policy if exists "happy_hours lecture" on public.happy_hours;
create policy "happy_hours lecture" on public.happy_hours for select using (true);
drop policy if exists "happy_hours propriétaire" on public.happy_hours;
create policy "happy_hours propriétaire" on public.happy_hours for all to authenticated
  using (commerce_id = (select auth.uid())) with check (commerce_id = (select auth.uid()));

create or replace function public.happy_hour_now(p_commerce uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('percent', h.percent, 'ends', h.end_time)
    from happy_hours h
   where h.commerce_id = p_commerce and h.active
     and extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint = any (h.weekdays)
     and (now() at time zone 'Africa/Tunis')::time >= h.start_time
     and (now() at time zone 'Africa/Tunis')::time < h.end_time
   order by h.percent desc limit 1
$$;

-- Le prix réduit du moment = le plus bas entre vente flash et happy hour
create or replace function public.product_flash_price(p_product uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select nullif(least(
           coalesce((select min(f.flash_price) from flash_offers f
                      where f.product_id = p_product and f.flash_price is not null and f.ends_at > now()
                        and (f.quantity is null or f.sold < f.quantity)), 'infinity'::numeric),
           coalesce((select round(p.price * (100 - (public.happy_hour_now(p.commerce_id)->>'percent')::int) / 100, 3)
                       from commerce_products p where p.id = p_product), 'infinity'::numeric)
         ), 'infinity'::numeric)
$$;

-- La commande ne compte une pièce « flash » que si le prix vient vraiment d'une vente flash
do $$
declare d text;
begin
  select pg_get_functiondef('public.create_commerce_order'::regproc) into d;
  if position('happy_hour_ok' in d) = 0 then
    d := replace(d, '      if unit_price < product.price then',
      '      if unit_price < product.price and exists (select 1 from flash_offers f3 where f3.product_id = product.id
                and f3.flash_price = unit_price and f3.ends_at > now()) then  -- happy_hour_ok');
    if position('happy_hour_ok' in d) = 0 then raise exception 'create_commerce_order : bloc flash introuvable'; end if;
    execute d;
  end if;
end $$;

-- ═════════ Commande : cadeau + heure souhaitée (précommande / iftar) ═════════
alter table public.commerce_orders
  add column if not exists gift_name text check (gift_name is null or length(gift_name) <= 80),
  add column if not exists gift_phone text check (gift_phone is null or length(gift_phone) <= 30),
  add column if not exists gift_message text check (gift_message is null or length(gift_message) <= 300),
  add column if not exists wanted_at timestamptz;

create or replace function public.commerce_order_extras(p_order uuid, p_gift_name text, p_gift_phone text,
                                                        p_gift_message text, p_wanted_at timestamptz)
returns void language plpgsql security definer set search_path = public as $$
declare o commerce_orders;
begin
  select * into o from commerce_orders where id = p_order and client_id = auth.uid() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status <> 'pending' or o.created_at < now() - interval '15 minutes' then
    raise exception 'La commande ne peut plus être modifiée.';
  end if;
  if p_wanted_at is not null and (p_wanted_at < now() + interval '20 minutes' or p_wanted_at > now() + interval '7 days') then
    raise exception 'Choisissez une heure entre 20 minutes et 7 jours.';
  end if;
  if nullif(btrim(coalesce(p_gift_name, '')), '') is not null and length(regexp_replace(coalesce(p_gift_phone, ''), '\D', '', 'g')) < 8 then
    raise exception 'Téléphone du destinataire obligatoire.';
  end if;
  update commerce_orders
     set gift_name = nullif(btrim(coalesce(p_gift_name, '')), ''),
         gift_phone = nullif(btrim(coalesce(p_gift_phone, '')), ''),
         gift_message = nullif(btrim(coalesce(p_gift_message, '')), ''),
         wanted_at = p_wanted_at, updated_at = now()
   where id = p_order;
end $$;

-- ═════════ Liste de courses partagée ═════════
create table if not exists public.shopping_lists (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (length(title) between 1 and 60),
  code text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.shopping_list_members (
  list_id uuid not null references public.shopping_lists(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (list_id, user_id)
);
create index if not exists shopping_list_members_user_idx on public.shopping_list_members (user_id);
create index if not exists shopping_lists_owner_idx on public.shopping_lists (owner_id);
create table if not exists public.shopping_list_items (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references public.shopping_lists(id) on delete cascade,
  text text not null check (length(text) between 1 and 120),
  qty text check (qty is null or length(qty) <= 20),
  done boolean not null default false,
  added_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists shopping_list_items_list_idx on public.shopping_list_items (list_id);
create index if not exists shopping_list_items_added_by_idx on public.shopping_list_items (added_by);
alter table public.shopping_lists enable row level security;
alter table public.shopping_list_members enable row level security;
alter table public.shopping_list_items enable row level security;

create or replace function public.shopping_list_is_member(p_list uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from shopping_list_members where list_id = p_list and user_id = auth.uid())
$$;

create or replace function public.shopping_list_json(p_list uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', l.id, 'title', l.title, 'code', l.code, 'is_owner', l.owner_id = auth.uid(),
    'members', (select jsonb_agg(btrim(coalesce(p.first_name, '') || ' ' || coalesce(left(p.last_name, 1) || '.', '')))
                  from shopping_list_members m join profiles p on p.id = m.user_id where m.list_id = l.id),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'text', i.text, 'qty', i.qty, 'done', i.done,
                         'by', (select first_name from profiles where id = i.added_by)) order by i.done, i.created_at)
                         from shopping_list_items i where i.list_id = l.id), '[]'::jsonb),
    'updated_at', l.updated_at)
    from shopping_lists l where l.id = p_list
$$;
revoke all on function public.shopping_list_json(uuid) from public, anon, authenticated;

create or replace function public.shopping_list_create(p_title text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); lid uuid; v_code text;
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  if (select count(*) from shopping_lists where owner_id = me) >= 10 then raise exception '10 listes au maximum.'; end if;
  loop
    v_code := upper(substr(translate(md5(random()::text || clock_timestamp()::text), '01', 'XY'), 1, 6));
    exit when not exists (select 1 from shopping_lists s where s.code = v_code);
  end loop;
  insert into shopping_lists (owner_id, title, code) values (me, left(btrim(coalesce(nullif(p_title, ''), 'Courses')), 60), v_code)
  returning id into lid;
  insert into shopping_list_members (list_id, user_id) values (lid, me);
  return public.shopping_list_json(lid);
end $$;

create or replace function public.shopping_list_join(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare l shopping_lists;
begin
  select * into l from shopping_lists where code = upper(btrim(p_code));
  if l.id is null then raise exception 'Code introuvable.'; end if;
  if not public.shopping_list_is_member(l.id) then
    if (select count(*) from shopping_list_members where list_id = l.id) >= 10 then raise exception 'Liste complète (10 personnes).'; end if;
    insert into shopping_list_members (list_id, user_id) values (l.id, auth.uid());
  end if;
  return public.shopping_list_json(l.id);
end $$;

create or replace function public.my_shopping_lists()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.shopping_list_json(l.id) from shopping_lists l
   where exists (select 1 from shopping_list_members m where m.list_id = l.id and m.user_id = auth.uid())
   order by l.updated_at desc
$$;

create or replace function public.shopping_list_get(p_list uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.shopping_list_is_member(p_list) then raise exception 'Liste introuvable.'; end if;
  return public.shopping_list_json(p_list);
end $$;

-- p_action : add (p_text, p_qty) · toggle (p_item) · delete (p_item) · clear_done
create or replace function public.shopping_list_edit(p_list uuid, p_action text, p_item uuid default null,
                                                     p_text text default null, p_qty text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.shopping_list_is_member(p_list) then raise exception 'Liste introuvable.'; end if;
  if p_action = 'add' then
    if (select count(*) from shopping_list_items where list_id = p_list) >= 100 then raise exception '100 articles au maximum.'; end if;
    insert into shopping_list_items (list_id, text, qty, added_by)
    values (p_list, left(btrim(p_text), 120), nullif(left(btrim(coalesce(p_qty, '')), 20), ''), auth.uid());
  elsif p_action = 'toggle' then
    update shopping_list_items set done = not done where id = p_item and list_id = p_list;
  elsif p_action = 'delete' then
    delete from shopping_list_items where id = p_item and list_id = p_list;
  elsif p_action = 'clear_done' then
    delete from shopping_list_items where list_id = p_list and done;
  else
    raise exception 'Action inconnue.';
  end if;
  update shopping_lists set updated_at = now() where id = p_list;
  return public.shopping_list_json(p_list);
end $$;

create or replace function public.shopping_list_leave(p_list uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from shopping_lists where id = p_list and owner_id = auth.uid()) then
    delete from shopping_lists where id = p_list;          -- le créateur supprime la liste
  else
    delete from shopping_list_members where list_id = p_list and user_id = auth.uid();
  end if;
end $$;

-- Envoyer la liste à une boutique = message dans la discussion avec cette boutique
create or replace function public.shopping_list_send(p_list uuid, p_commerce uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare txt text; conv uuid;
begin
  if not public.shopping_list_is_member(p_list) then raise exception 'Liste introuvable.'; end if;
  select '🧾 ' || l.title || E'\n' || string_agg('• ' || i.text || coalesce(' × ' || i.qty, ''), E'\n' order by i.created_at)
    into txt
    from shopping_lists l join shopping_list_items i on i.list_id = l.id and not i.done
   where l.id = p_list group by l.title;
  if txt is null then raise exception 'La liste est vide.'; end if;
  conv := public.open_commerce_conversation(p_commerce, null);
  perform public.send_commerce_message(conv, left(txt || E'\n\nPouvez-vous préparer cette commande ? Merci 🙏', 1000), null);
  return conv;
end $$;

-- ═════════ Ouvert près de moi (maintenant) ═════════
create or replace function public.open_now_near(p_lat double precision, p_lng double precision, p_radius_m integer default 1000)
returns setof jsonb language sql stable security definer set search_path = public as $$
  with now_tn as (select (now() at time zone 'Africa/Tunis') t),
  c as (
    select pp.user_id, pp.business_name, pp.photo_path, pp.account_kind, pp.address_text, pp.latitude, pp.longitude,
           round(6371000 * 2 * asin(sqrt(power(sin(radians(pp.latitude - p_lat) / 2), 2)
             + cos(radians(p_lat)) * cos(radians(pp.latitude)) * power(sin(radians(pp.longitude - p_lng) / 2), 2))))::int as dist,
           (select max(r.end_time) from availability_rules r, now_tn
             where r.user_id = pp.user_id and r.weekday = extract(isodow from now_tn.t)::int
               and now_tn.t::time >= r.start_time and now_tn.t::time < r.end_time) as closes_at
      from professional_profiles pp
     where pp.latitude is not null and pp.longitude is not null and public.pro_is_public(pp.user_id)
       and abs(pp.latitude - p_lat) < 0.05 and abs(pp.longitude - p_lng) < 0.06
  )
  select jsonb_build_object('user_id', c.user_id, 'business_name', c.business_name, 'photo_path', c.photo_path,
           'account_kind', c.account_kind, 'address', c.address_text, 'lat', c.latitude, 'lng', c.longitude,
           'distance_m', c.dist, 'walk_min', greatest(1, round(c.dist / 80.0)), 'closes_at', c.closes_at,
           'category', (select cat.name_fr from professional_categories pc join categories cat on cat.id = pc.category_id
                         where pc.user_id = c.user_id limit 1))
    from c where c.closes_at is not null and c.dist <= least(greatest(p_radius_m, 100), 3000)
   order by c.dist limit 40
$$;

-- ═════════ Alerte baisse de prix ═════════
create table if not exists public.price_alerts (
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.commerce_products(id) on delete cascade,
  target numeric(10,3) not null check (target > 0),
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
create index if not exists price_alerts_product_idx on public.price_alerts (product_id);
alter table public.price_alerts enable row level security;
drop policy if exists "price_alerts propriétaire" on public.price_alerts;
create policy "price_alerts propriétaire" on public.price_alerts for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.price_alert_set(p_product uuid, p_target numeric)
returns void language plpgsql security definer set search_path = public as $$
declare cur numeric;
begin
  if p_target is null or p_target <= 0 then
    delete from price_alerts where user_id = auth.uid() and product_id = p_product;
    return;
  end if;
  select price into cur from commerce_products where id = p_product and is_active and deleted_at is null;
  if cur is null then raise exception 'Produit introuvable.'; end if;
  if p_target >= cur then raise exception 'Choisissez un prix plus bas que le prix actuel (% DT).', cur; end if;
  if (select count(*) from price_alerts where user_id = auth.uid()) >= 30 then raise exception '30 alertes au maximum.'; end if;
  insert into price_alerts (user_id, product_id, target) values (auth.uid(), p_product, p_target)
  on conflict (user_id, product_id) do update set target = excluded.target, created_at = now();
end $$;

create or replace function public.my_price_alerts()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('product_id', a.product_id, 'target', a.target, 'title', p.title, 'price', p.price,
           'image_path', p.image_path, 'commerce_id', p.commerce_id,
           'shop', (select business_name from professional_profiles where user_id = p.commerce_id))
    from price_alerts a join commerce_products p on p.id = a.product_id
   where a.user_id = auth.uid() order by a.created_at desc
$$;

create or replace function public.trg_price_drop()
returns trigger language plpgsql security definer set search_path = public as $$
declare a record;
begin
  if new.price < old.price and new.is_active and new.deleted_at is null then
    for a in delete from price_alerts where product_id = new.id and target >= new.price returning user_id loop
      perform public.notify(a.user_id, 'price_drop', jsonb_build_object('product_id', new.id, 'title', new.title,
              'price', new.price, 'owner_id', new.commerce_id,
              'shop', (select business_name from professional_profiles where user_id = new.commerce_id)));
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists commerce_products_price_drop on public.commerce_products;
create trigger commerce_products_price_drop after update of price on public.commerce_products
  for each row execute function public.trg_price_drop();

-- ═════════ Carnet de crédit « kridi » ═════════
create table if not exists public.credit_accounts (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.profiles(id) on delete cascade,
  client_id uuid references public.profiles(id) on delete set null,
  name text not null check (length(name) between 1 and 80),
  phone text not null check (length(phone) between 8 and 20),
  limit_amount numeric(10,3),
  created_at timestamptz not null default now(),
  unique (commerce_id, phone)
);
create index if not exists credit_accounts_client_idx on public.credit_accounts (client_id);
create table if not exists public.credit_entries (
  id uuid primary key default gen_random_uuid(),
  account_id uuid not null references public.credit_accounts(id) on delete cascade,
  amount numeric(10,3) not null check (amount <> 0 and abs(amount) <= 100000),   -- > 0 : achat à crédit · < 0 : remboursement
  note text check (note is null or length(note) <= 200),
  created_at timestamptz not null default now()
);
create index if not exists credit_entries_account_idx on public.credit_entries (account_id, created_at desc);
alter table public.credit_accounts enable row level security;
alter table public.credit_entries enable row level security;

create or replace function public.credit_json(a public.credit_accounts)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', a.id, 'name', a.name, 'phone', a.phone, 'linked', a.client_id is not null,
    'limit', a.limit_amount, 'commerce_id', a.commerce_id,
    'shop', (select business_name from professional_profiles where user_id = a.commerce_id),
    'balance', coalesce((select sum(amount) from credit_entries where account_id = a.id), 0),
    'last_at', (select max(created_at) from credit_entries where account_id = a.id))
$$;
revoke all on function public.credit_json(public.credit_accounts) from public, anon, authenticated;

create or replace function public.credit_add_customer(p_name text, p_phone text, p_limit numeric default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); a credit_accounts; ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
begin
  if not exists (select 1 from professional_profiles where user_id = me and account_kind = 'commerce') then
    raise exception 'Réservé aux commerces.';
  end if;
  if length(ph) < 8 then raise exception 'Téléphone invalide.'; end if;
  if (select count(*) from credit_accounts where commerce_id = me) >= 500 then raise exception '500 clients au maximum.'; end if;
  insert into credit_accounts (commerce_id, client_id, name, phone, limit_amount)
  values (me, (select id from profiles where regexp_replace(coalesce(phone, ''), '[^0-9]', '', 'g') like '%' || right(regexp_replace(ph, '\D', '', 'g'), 8) and role = 'client' limit 1),
          left(btrim(p_name), 80), ph, p_limit)
  on conflict (commerce_id, phone) do update set name = excluded.name, limit_amount = excluded.limit_amount
  returning * into a;
  return public.credit_json(a);
end $$;

create or replace function public.credit_add_entry(p_account uuid, p_amount numeric, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare a credit_accounts; bal numeric;
begin
  select * into a from credit_accounts where id = p_account and commerce_id = auth.uid();
  if a.id is null then raise exception 'Client introuvable.'; end if;
  if p_amount is null or p_amount = 0 then raise exception 'Montant invalide.'; end if;
  bal := coalesce((select sum(amount) from credit_entries where account_id = a.id), 0) + p_amount;
  if p_amount > 0 and a.limit_amount is not null and bal > a.limit_amount then
    raise exception 'Plafond dépassé : % DT au maximum pour ce client.', a.limit_amount;
  end if;
  insert into credit_entries (account_id, amount, note) values (a.id, round(p_amount, 3), nullif(left(btrim(coalesce(p_note, '')), 200), ''));
  if a.client_id is not null then
    perform public.notify(a.client_id, 'credit_entry', jsonb_build_object('account_id', a.id, 'amount', p_amount,
            'balance', bal, 'shop', (select business_name from professional_profiles where user_id = a.commerce_id)));
  end if;
  return public.credit_json(a);
end $$;

create or replace function public.credit_delete_customer(p_account uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if coalesce((select sum(amount) from credit_entries where account_id = p_account), 0) <> 0 then
    raise exception 'Le solde doit être à zéro avant de supprimer ce client.';
  end if;
  delete from credit_accounts where id = p_account and commerce_id = auth.uid();
end $$;

-- Commerçant : tous ses clients · Client : ses carnets dans chaque boutique
create or replace function public.credit_accounts_list()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.credit_json(a) from credit_accounts a
   where a.commerce_id = auth.uid() or a.client_id = auth.uid()
   order by (a.client_id = auth.uid()) desc, a.name
$$;

create or replace function public.credit_entries_list(p_account uuid)
returns setof jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', e.id, 'amount', e.amount, 'note', e.note, 'created_at', e.created_at)
    from credit_entries e join credit_accounts a on a.id = e.account_id
   where e.account_id = p_account and (a.commerce_id = auth.uid() or a.client_id = auth.uid())
   order by e.created_at desc limit 200
$$;

-- ═════════ Événements des commerces ═════════
create table if not exists public.shop_events (
  id uuid primary key default gen_random_uuid(),
  pro_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (length(title) between 3 and 80),
  description text check (description is null or length(description) <= 800),
  starts_at timestamptz not null,
  ends_at timestamptz,
  photo_path text,
  capacity integer check (capacity is null or capacity between 1 and 5000),
  created_at timestamptz not null default now()
);
create index if not exists shop_events_pro_idx on public.shop_events (pro_id);
create index if not exists shop_events_starts_idx on public.shop_events (starts_at);
create table if not exists public.event_rsvps (
  event_id uuid not null references public.shop_events(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (event_id, user_id)
);
create index if not exists event_rsvps_user_idx on public.event_rsvps (user_id);
alter table public.shop_events enable row level security;
alter table public.event_rsvps enable row level security;

create or replace function public.event_json(e public.shop_events)
returns jsonb language sql stable security definer set search_path = public as $$
  select to_jsonb(e) || jsonb_build_object(
    'shop', pp.business_name, 'shop_photo', pp.photo_path, 'address', pp.address_text,
    'lat', pp.latitude, 'lng', pp.longitude, 'mine', e.pro_id = auth.uid(),
    'going', (select count(*) from event_rsvps where event_id = e.id),
    'i_go', exists (select 1 from event_rsvps where event_id = e.id and user_id = auth.uid()))
    from professional_profiles pp where pp.user_id = e.pro_id
$$;
revoke all on function public.event_json(public.shop_events) from public, anon, authenticated;

create or replace function public.event_save(p_id uuid, p_title text, p_description text, p_starts_at timestamptz,
                                             p_ends_at timestamptz, p_photo text, p_capacity integer)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); e shop_events; f record;
begin
  if not public.pro_is_public(me) then raise exception 'Votre fiche doit être validée.'; end if;
  if p_starts_at < now() - interval '1 hour' or p_starts_at > now() + interval '90 days' then
    raise exception 'Date entre maintenant et 90 jours.';
  end if;
  if p_ends_at is not null and p_ends_at <= p_starts_at then raise exception 'La fin doit être après le début.'; end if;
  if p_photo is not null and split_part(p_photo, '/', 1) <> me::text then raise exception 'Photo invalide.'; end if;
  if p_id is null then
    if (select count(*) from shop_events where pro_id = me and starts_at > now()) >= 10 then
      raise exception '10 événements à venir au maximum.';
    end if;
    insert into shop_events (pro_id, title, description, starts_at, ends_at, photo_path, capacity)
    values (me, btrim(p_title), nullif(btrim(coalesce(p_description, '')), ''), p_starts_at, p_ends_at, p_photo, p_capacity)
    returning * into e;
    for f in select user_id from favorites where professional_id = me limit 500 loop
      perform public.notify(f.user_id, 'shop_event', jsonb_build_object('event_id', e.id, 'title', e.title, 'owner_id', me,
              'business', (select business_name from professional_profiles where user_id = me)));
    end loop;
  else
    update shop_events set title = btrim(p_title), description = nullif(btrim(coalesce(p_description, '')), ''),
           starts_at = p_starts_at, ends_at = p_ends_at, photo_path = coalesce(p_photo, photo_path), capacity = p_capacity
     where id = p_id and pro_id = me returning * into e;
    if e.id is null then raise exception 'Événement introuvable.'; end if;
  end if;
  return public.event_json(e);
end $$;

create or replace function public.event_delete(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare e shop_events; r record;
begin
  delete from shop_events where id = p_id and pro_id = auth.uid() returning * into e;
  if e.id is null then raise exception 'Événement introuvable.'; end if;
end $$;

create or replace function public.events_list(p_governorate smallint default null, p_pro uuid default null)
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.event_json(e) from shop_events e
   where coalesce(e.ends_at, e.starts_at + interval '3 hours') > now()
     and (p_pro is null or e.pro_id = p_pro)
     and (p_pro is not null or (public.pro_is_public(e.pro_id)
          and (p_governorate is null or public.pro_in_zone(e.pro_id, p_governorate, null))))
   order by e.starts_at limit 50
$$;

create or replace function public.event_rsvp(p_event uuid, p_going boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare e shop_events;
begin
  select * into e from shop_events where id = p_event for update;
  if e.id is null then raise exception 'Événement introuvable.'; end if;
  if p_going then
    if e.capacity is not null and (select count(*) from event_rsvps where event_id = e.id) >= e.capacity
       and not exists (select 1 from event_rsvps where event_id = e.id and user_id = auth.uid()) then
      raise exception 'Complet.';
    end if;
    insert into event_rsvps (event_id, user_id) values (e.id, auth.uid()) on conflict do nothing;
  else
    delete from event_rsvps where event_id = e.id and user_id = auth.uid();
  end if;
  return public.event_json(e);
end $$;

-- ═════════ Contrats d'entretien ═════════
create table if not exists public.maintenance_plans (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles(id) on delete cascade,
  pro_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (length(title) between 3 and 80),
  note text check (note is null or length(note) <= 400),
  every_months smallint not null check (every_months between 1 and 24),
  next_date date not null,
  price numeric(10,3),
  status text not null default 'pending' check (status in ('pending', 'active', 'declined', 'cancelled')),
  last_done date,
  reminded_for date,
  created_at timestamptz not null default now()
);
create index if not exists maintenance_plans_client_idx on public.maintenance_plans (client_id);
create index if not exists maintenance_plans_pro_idx on public.maintenance_plans (pro_id);
create index if not exists maintenance_plans_next_idx on public.maintenance_plans (next_date) where status = 'active';
alter table public.maintenance_plans enable row level security;

create or replace function public.maintenance_json(m public.maintenance_plans)
returns jsonb language sql stable security definer set search_path = public as $$
  select to_jsonb(m) || jsonb_build_object('as_pro', m.pro_id = auth.uid(),
    'pro_name', (select business_name from professional_profiles where user_id = m.pro_id),
    'client_name', (select btrim(coalesce(first_name, '') || ' ' || coalesce(last_name, '')) from profiles where id = m.client_id),
    'client_phone', case when m.pro_id = auth.uid() and m.status = 'active' then (select phone from profiles where id = m.client_id) end)
$$;
revoke all on function public.maintenance_json(public.maintenance_plans) from public, anon, authenticated;

create or replace function public.maintenance_request(p_pro uuid, p_title text, p_every_months integer, p_first_date date, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); m maintenance_plans;
begin
  if not public.is_client(me) then raise exception 'Réservé aux clients.'; end if;
  if not public.pro_is_public(p_pro) then raise exception 'Ce professionnel n''est pas disponible.'; end if;
  if p_first_date < current_date or p_first_date > current_date + 365 then raise exception 'Date invalide.'; end if;
  if (select count(*) from maintenance_plans where client_id = me and status in ('pending', 'active')) >= 10 then
    raise exception '10 contrats au maximum.';
  end if;
  insert into maintenance_plans (client_id, pro_id, title, note, every_months, next_date)
  values (me, p_pro, btrim(p_title), nullif(btrim(coalesce(p_note, '')), ''), p_every_months, p_first_date)
  returning * into m;
  perform public.notify(p_pro, 'maintenance_requested', jsonb_build_object('plan_id', m.id, 'title', m.title));
  return public.maintenance_json(m);
end $$;

-- p_action : accept (p_price) · decline · cancel · done
create or replace function public.maintenance_action(p_id uuid, p_action text, p_price numeric default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); m maintenance_plans;
begin
  select * into m from maintenance_plans where id = p_id and me in (client_id, pro_id) for update;
  if m.id is null then raise exception 'Contrat introuvable.'; end if;
  if p_action = 'accept' and m.pro_id = me and m.status = 'pending' then
    update maintenance_plans set status = 'active', price = p_price where id = p_id returning * into m;
    perform public.notify(m.client_id, 'maintenance_accepted', jsonb_build_object('plan_id', m.id, 'title', m.title));
  elsif p_action = 'decline' and m.pro_id = me and m.status = 'pending' then
    update maintenance_plans set status = 'declined' where id = p_id returning * into m;
    perform public.notify(m.client_id, 'maintenance_declined', jsonb_build_object('plan_id', m.id, 'title', m.title));
  elsif p_action = 'cancel' and m.status in ('pending', 'active') then
    update maintenance_plans set status = 'cancelled' where id = p_id returning * into m;
    perform public.notify(case when me = m.client_id then m.pro_id else m.client_id end, 'maintenance_cancelled',
                          jsonb_build_object('plan_id', m.id, 'title', m.title));
  elsif p_action = 'done' and m.pro_id = me and m.status = 'active' then
    update maintenance_plans set last_done = current_date,
           next_date = (greatest(current_date, next_date) + make_interval(months => every_months))::date, reminded_for = null
     where id = p_id returning * into m;
  else
    raise exception 'Action impossible.';
  end if;
  return public.maintenance_json(m);
end $$;

create or replace function public.my_maintenance()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.maintenance_json(m) from maintenance_plans m
   where auth.uid() in (m.client_id, m.pro_id) and m.status in ('pending', 'active')
   order by m.next_date
$$;

create or replace function public.maintenance_tick()
returns integer language plpgsql security definer set search_path = public as $$
declare m record; n int := 0;
begin
  for m in select * from maintenance_plans
            where status = 'active' and next_date <= current_date + 3 and reminded_for is distinct from next_date loop
    perform public.notify(m.client_id, 'maintenance_due', jsonb_build_object('plan_id', m.id, 'title', m.title, 'date', m.next_date));
    perform public.notify(m.pro_id, 'maintenance_due', jsonb_build_object('plan_id', m.id, 'title', m.title, 'date', m.next_date));
    update maintenance_plans set reminded_for = next_date where id = m.id;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.maintenance_tick() from public, anon, authenticated;
do $$ begin perform cron.unschedule('houmti-maintenance'); exception when others then null; end $$;
do $$ begin perform cron.schedule('houmti-maintenance', '20 7 * * *', 'select public.maintenance_tick()');
exception when others then null; end $$;

-- ═════════ Avant / après ═════════
alter table public.portfolio_items add column if not exists before_path text;

-- ═════════ Prix fixes réservables directement ═════════
-- Le client choisit une prestation à prix fixe + un créneau : la demande, le devis accepté et le rendez-vous sont créés d'un coup.
create or replace function public.book_fixed_service(p_service uuid, p_starts_at timestamptz, p_governorate smallint,
                                                     p_delegation integer, p_locality text, p_address text, p_note text)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); s services; rid uuid; oid uuid; bid uuid;
        sub text := current_setting('request.jwt.claim.sub', true); claims text := current_setting('request.jwt.claims', true);
begin
  if not public.is_client(me) then raise exception 'Réservé aux clients.'; end if;
  select * into s from services where id = p_service and is_active;
  if s.id is null or s.price_type <> 'fixed' or s.price is null then raise exception 'Prestation à prix fixe introuvable.'; end if;
  if not public.pro_is_public(s.user_id) then raise exception 'Ce professionnel n''est pas disponible.'; end if;
  if not exists (select 1 from public.available_slots(s.user_id, (p_starts_at at time zone 'Africa/Tunis')::date, 1, 120) x
                  where x.slot_start = p_starts_at) then
    raise exception 'Ce créneau n''est plus disponible.';
  end if;
  rid := public.create_quote_request(s.category_id, s.subcategory_id, 'repair',
           left(s.title || coalesce(' — ' || nullif(btrim(p_note), ''), ''), 1000), 'soon', p_governorate, p_delegation,
           p_locality, p_address, null, null, (p_starts_at at time zone 'Africa/Tunis')::date, null, array[s.user_id], '[]'::jsonb);
  -- le devis est émis au nom du pro (prix affiché, aucune négociation)
  perform set_config('request.jwt.claim.sub', s.user_id::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', s.user_id, 'role', 'authenticated')::text, true);
  oid := public.submit_offer(rid, jsonb_build_array(jsonb_build_object('label', s.title,
           'amount', (s.price + coalesce(s.travel_fee, 0))::text)), 0, 2, 'Prix fixe', s.conditions);
  perform set_config('request.jwt.claim.sub', coalesce(sub, ''), true);
  perform set_config('request.jwt.claims', coalesce(claims, ''), true);
  perform public.accept_offer(oid);
  bid := public.create_booking(rid, p_starts_at);
  return bid;
end $$;

-- ═════════ Courses « 9adhia » : le livreur achète puis livre ═════════
alter table public.delivery_jobs
  add column if not exists errand boolean not null default false,
  add column if not exists errand_items text check (errand_items is null or length(errand_items) <= 1500),
  add column if not exists errand_budget numeric(10,3) check (errand_budget is null or errand_budget between 1 and 1000),
  add column if not exists receipt_amount numeric(10,3),
  add column if not exists receipt_path text;

create or replace function public.delivery_set_errand(p_job uuid, p_items text, p_budget numeric)
returns void language plpgsql security definer set search_path = public as $$
begin
  if length(btrim(coalesce(p_items, ''))) < 3 then raise exception 'Écrivez la liste des achats.'; end if;
  update delivery_jobs set errand = true, errand_items = left(btrim(p_items), 1500), errand_budget = p_budget
   where id = p_job and requester_id = auth.uid() and status = 'pending';
  if not found then raise exception 'Course introuvable.'; end if;
end $$;

create or replace function public.delivery_set_receipt(p_job uuid, p_amount numeric, p_photo text)
returns void language plpgsql security definer set search_path = public as $$
declare j delivery_jobs;
begin
  select * into j from delivery_jobs where id = p_job and driver_id = auth.uid() and errand for update;
  if j.id is null then raise exception 'Course introuvable.'; end if;
  if j.status not in ('accepted', 'picked_up') then raise exception 'Trop tard pour le ticket.'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1000 then raise exception 'Montant invalide.'; end if;
  if j.errand_budget is not null and p_amount > j.errand_budget * 1.1 then
    raise exception 'Le ticket dépasse le budget du client (% DT). Appelez-le avant.', j.errand_budget;
  end if;
  if p_photo is null or split_part(p_photo, '/', 1) <> p_job::text then raise exception 'Photo du ticket obligatoire.'; end if;
  update delivery_jobs set receipt_amount = round(p_amount, 3), receipt_path = p_photo where id = p_job;
  perform public.notify(j.requester_id, 'errand_receipt', jsonb_build_object('job_id', p_job, 'amount', p_amount,
          'total', p_amount + coalesce(j.price_offer, 0)));
end $$;

-- ═════════ Carte des commandes pour les livreurs ═════════
-- Zones où il y a de la demande (courses en attente + commandes livrées des 3 dernières heures), sans aucune donnée personnelle.
create or replace function public.driver_heatmap()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare d driver_profiles;
begin
  select * into d from driver_profiles where user_id = auth.uid() and status = 'approved';
  if d.user_id is null then raise exception 'Réservé aux livreurs validés.'; end if;
  return query
    with pts as (
      select j.pickup_lat lat, j.pickup_lng lng, 3 w from delivery_jobs j
       where j.status = 'pending' and j.governorate_id = d.governorate_id and j.pickup_lat is not null
      union all
      select pp.latitude, pp.longitude, 1 from commerce_orders o join professional_profiles pp on pp.user_id = o.commerce_id
       where o.fulfillment = 'delivery' and o.created_at > now() - interval '3 hours'
         and pp.governorate_id = d.governorate_id and pp.latitude is not null
    )
    select jsonb_build_object('lat', round(avg(lat)::numeric, 4), 'lng', round(avg(lng)::numeric, 4),
                              'weight', sum(w), 'pending', count(*) filter (where w = 3))
      from pts group by round(lat::numeric, 2), round(lng::numeric, 2)
     order by sum(w) desc limit 60;
end $$;

-- ═════════ Mode Ramadan / Aïd (réglé par l'admin) ═════════
insert into public.app_settings (key, value)
values ('season', '{"mode": "off"}'::jsonb)
on conflict (key) do nothing;
create or replace function public.season_mode()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select value from app_settings where key = 'season'), '{"mode": "off"}'::jsonb)
$$;

-- ═════════ Droits ═════════
do $$
declare f text;
begin
  foreach f in array array[
    'zone_products(text, smallint, integer)', 'bundle_propose(uuid, uuid)', 'bundle_answer(uuid, boolean)',
    'bundle_remove(uuid)', 'my_bundles()', 'happy_hour_now(uuid)',
    'commerce_order_extras(uuid, text, text, text, timestamptz)', 'shopping_list_create(text)', 'shopping_list_join(text)',
    'my_shopping_lists()', 'shopping_list_get(uuid)', 'shopping_list_edit(uuid, text, uuid, text, text)',
    'shopping_list_leave(uuid)', 'shopping_list_send(uuid, uuid)', 'open_now_near(double precision, double precision, integer)',
    'price_alert_set(uuid, numeric)', 'my_price_alerts()', 'credit_add_customer(text, text, numeric)',
    'credit_add_entry(uuid, numeric, text)', 'credit_delete_customer(uuid)', 'credit_accounts_list()',
    'credit_entries_list(uuid)', 'event_save(uuid, text, text, timestamptz, timestamptz, text, integer)', 'event_delete(uuid)',
    'event_rsvp(uuid, boolean)', 'maintenance_request(uuid, text, integer, date, text)',
    'maintenance_action(uuid, text, numeric)', 'my_maintenance()',
    'book_fixed_service(uuid, timestamptz, smallint, integer, text, text, text)', 'delivery_set_errand(uuid, text, numeric)',
    'delivery_set_receipt(uuid, numeric, text)', 'driver_heatmap()', 'shopping_list_is_member(uuid)']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
grant execute on function public.events_list(smallint, uuid) to anon, authenticated;
grant execute on function public.season_mode() to anon, authenticated;
revoke all on function public.trg_price_drop() from public, anon, authenticated;

-- La liste des commandes renvoie aussi le cadeau et l'heure souhaitée
do $$
declare d text;
begin
  select pg_get_functiondef('public.my_commerce_orders'::regproc) into d;
  if position('o.gift_name' in d) = 0 then
    d := replace(d, 'o.payment_method, o.payment_status, o.paid_at,',
                    'o.payment_method, o.payment_status, o.paid_at, o.gift_name, o.gift_phone, o.gift_message, o.wanted_at,');
    if position('o.gift_name' in d) = 0 then raise exception 'my_commerce_orders : colonnes introuvables'; end if;
    execute d;
  end if;
end $$;
