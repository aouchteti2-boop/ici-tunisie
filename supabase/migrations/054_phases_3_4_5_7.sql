-- 054 : Phases 3 (Flash quantité, confiance, comparaison, retour en stock), 4 (Daily + points par boutique),
--       5 (SOS) et 7 (statistiques + campagnes admin).

-- ======================================================= PHASE 3
-- 3.1 Vente flash en quantité limitée
alter table public.flash_offers add column if not exists quantity integer check (quantity is null or quantity between 1 and 10000);
alter table public.flash_offers add column if not exists sold integer not null default 0;

create or replace function public.product_flash_price(p_product uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select min(f.flash_price) from flash_offers f
   where f.product_id = p_product and f.flash_price is not null and f.ends_at > now()
     and (f.quantity is null or f.sold < f.quantity)
$$;

drop function if exists public.create_flash_offer(text, text, integer, uuid, numeric);
create or replace function public.create_flash_offer(p_title text, p_details text, p_hours integer,
                                                     p_product uuid default null, p_price numeric default null,
                                                     p_quantity integer default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); fid uuid; biz text; f record; prod commerce_products%rowtype; t text;
begin
  if uid is null or not public.pro_is_public(uid) then
    raise exception 'Votre fiche doit être approuvée et abonnée pour publier une offre.';
  end if;
  if (select count(*) from flash_offers where owner_id = uid and ends_at > now()) >= 3 then
    raise exception 'Maximum 3 offres flash en même temps.';
  end if;
  if (select count(*) from flash_offers where owner_id = uid and created_at > now() - interval '24 hours') >= 6 then
    raise exception 'Maximum 6 offres flash par jour.';
  end if;
  if p_quantity is not null and p_quantity not between 1 and 10000 then
    raise exception 'Quantité entre 1 et 10000.';
  end if;
  t := btrim(coalesce(p_title, ''));
  if p_product is not null then
    select * into prod from commerce_products where id = p_product and commerce_id = uid and is_active and deleted_at is null;
    if not found then raise exception 'Produit introuvable.'; end if;
    if p_price is null or p_price <= 0 or p_price >= prod.price then
      raise exception 'Le prix flash doit être plus bas que le prix normal (% DT).', prod.price;
    end if;
    if exists (select 1 from flash_offers where product_id = p_product and ends_at > now()
                 and (quantity is null or sold < quantity)) then
      raise exception 'Ce produit a déjà une vente flash en cours.';
    end if;
    if char_length(t) < 3 then
      t := left(prod.title || ' -' || round((1 - p_price / prod.price) * 100)::int || ' %', 80);
    end if;
  elsif char_length(t) < 3 then
    raise exception 'Titre trop court.';
  end if;
  insert into flash_offers (owner_id, title, details, ends_at, product_id, flash_price, quantity)
  values (uid, t, nullif(btrim(coalesce(p_details, '')), ''),
          now() + make_interval(hours => greatest(1, least(coalesce(p_hours, 3), 12))),
          p_product, case when p_product is not null then round(p_price, 3) end,
          case when p_product is not null then p_quantity end)
  returning id into fid;
  select business_name into biz from professional_profiles where user_id = uid;
  for f in
    select fa.user_id from favorites fa
     where fa.professional_id = uid
       and not exists (select 1 from notifications n
                        where n.user_id = fa.user_id and n.kind = 'flash_offer'
                          and n.data->>'owner_id' = uid::text and n.created_at > now() - interval '20 hours')
  loop
    perform public.notify(f.user_id, 'flash_offer',
      jsonb_build_object('owner_id', uid, 'offer_id', fid, 'product_id', p_product, 'business', biz, 'title', t));
  end loop;
  return fid;
end $$;

drop function if exists public.flash_offers_near(double precision, double precision, integer);
create or replace function public.flash_offers_near(p_lat double precision default null, p_lng double precision default null,
                                                    p_limit integer default 20)
returns table (id uuid, owner_id uuid, title text, details text, ends_at timestamptz, business_name text, account_kind text,
               photo_path text, cover_path text, distance_km numeric, product_id uuid, flash_price numeric,
               product_title text, product_price numeric, image_path text, quantity integer, left_count integer)
language sql stable security definer set search_path = public as $$
  select f.id, f.owner_id, f.title, f.details, f.ends_at, p.business_name, p.account_kind, p.photo_path, p.cover_path,
         case when p_lat is null or p_lng is null or coalesce(p.latitude, dl.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, dl.latitude, g.latitude),
                                             coalesce(p.longitude, dl.longitude, g.longitude))::numeric, 1) end,
         cp.id, f.flash_price, cp.title, cp.price, cp.image_path, f.quantity,
         case when f.quantity is null then null else greatest(f.quantity - f.sold, 0) end
    from flash_offers f
    join professional_profiles p on p.user_id = f.owner_id
    left join governorates g on g.id = p.governorate_id
    left join delegations dl on dl.id = p.delegation_id
    left join commerce_products cp on cp.id = f.product_id and cp.is_active
   where f.ends_at > now() and public.pro_is_public(f.owner_id)
     and (f.product_id is null or cp.id is not null)
     and (f.quantity is null or f.sold < f.quantity)
   order by 10 asc nulls last, f.ends_at asc
   limit least(greatest(p_limit, 1), 50)
$$;

-- Infos flash d'un produit (pour l'app : « il en reste N »)
create or replace function public.product_flash_info(p_product uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('offer_id', f.id, 'flash_price', f.flash_price, 'ends_at', f.ends_at,
                            'quantity', f.quantity, 'left', case when f.quantity is null then null else greatest(f.quantity - f.sold, 0) end)
    from flash_offers f
   where f.product_id = p_product and f.flash_price is not null and f.ends_at > now()
     and (f.quantity is null or f.sold < f.quantity)
   order by f.flash_price limit 1
$$;

-- La commande compte les articles vendus au prix flash (et refuse si la quantité flash est épuisée)
do $$
declare d text;
begin
  select pg_get_functiondef('public.create_commerce_order'::regproc) into d;
  if position('flash_take' in d) = 0 then
    d := replace(d,
      '      unit_price := coalesce(public.product_flash_price(product.id), product.price);',
      '      unit_price := coalesce(public.product_flash_price(product.id), product.price);
      -- flash_take : quantité limitée
      if unit_price < product.price then
        update flash_offers fo set sold = fo.sold + item.quantity
         where fo.id = (select f2.id from flash_offers f2
                          where f2.product_id = product.id and f2.flash_price = unit_price and f2.ends_at > now()
                            and (f2.quantity is null or f2.sold < f2.quantity)
                          order by f2.created_at limit 1)
           and (fo.quantity is null or fo.sold + item.quantity <= fo.quantity);
        if not found then
          raise exception ''Il ne reste plus assez d''''articles au prix flash pour « % ». Réduisez la quantité.'', product.title;
        end if;
      end if;');
    execute d;
  end if;
end $$;

-- 3.2 Badges de confiance (calculés, jamais saisis à la main)
create or replace function public.pro_trust(p_pro uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pr professional_profiles%rowtype; r_avg numeric; r_cnt integer; done integer; bad integer;
        resp numeric; resp_n integer; active boolean; badges text[] := '{}';
begin
  select * into pr from professional_profiles where user_id = p_pro;
  if not found then return null; end if;
  select avg(x.rating), count(*) into r_avg, r_cnt from (
    select rating from reviews where professional_id = p_pro and not is_hidden
    union all select rating from commerce_reviews where commerce_id = p_pro and not is_hidden) x;
  done := (select count(*) from commerce_orders where commerce_id = p_pro and status = 'completed')
        + (select count(*) from bookings where professional_id = p_pro and status in ('completed', 'paid'))
        + (select count(*) from commerce_bookings where commerce_id = p_pro and status = 'done');
  bad := (select count(*) from commerce_orders where commerce_id = p_pro and status = 'rejected')
       + (select count(*) from bookings where professional_id = p_pro and status = 'cancelled' and cancelled_by = p_pro::text);
  select avg(extract(epoch from (first_responded_at - created_at)) / 60), count(*) into resp, resp_n
    from commerce_orders where commerce_id = p_pro and first_responded_at is not null and created_at > now() - interval '90 days';
  active := exists (select 1 from community_posts where author_id = p_pro and created_at > now() - interval '7 days')
         or exists (select 1 from flash_offers where owner_id = p_pro and created_at > now() - interval '7 days')
         or exists (select 1 from commerce_products where commerce_id = p_pro and updated_at > now() - interval '7 days')
         or exists (select 1 from promotions where owner_id = p_pro and created_at > now() - interval '7 days');
  if pr.status = 'approved' then badges := array_append(badges, 'verified'); end if;
  if r_cnt >= 5 and r_avg >= 4.5 then badges := array_append(badges, 'top_rated'); end if;
  if done >= 10 and bad::numeric / greatest(done + bad, 1) < 0.1 then badges := array_append(badges, 'reliable'); end if;
  if resp_n >= 5 and resp <= 30 then badges := array_append(badges, 'fast'); end if;
  if active then badges := array_append(badges, 'active'); end if;
  if pr.created_at > now() - interval '30 days' then badges := array_append(badges, 'new');
  elsif pr.created_at < now() - interval '1 year' then badges := array_append(badges, 'veteran'); end if;
  return jsonb_build_object('badges', to_jsonb(badges), 'rating', round(coalesce(r_avg, 0), 1), 'rating_count', r_cnt,
                            'done', done, 'since', pr.created_at,
                            'response_minutes', case when resp_n >= 3 then round(resp) end);
end $$;

-- 3.3 Comparaison de prix : le même produit ailleurs dans le gouvernorat
create or replace function public.compare_prices(p_product uuid)
returns table (id uuid, commerce_id uuid, business_name text, title text, price numeric, flash_price numeric,
               availability text, same_delegation boolean, image_path text)
language plpgsql stable security definer set search_path = public as $$
declare src commerce_products%rowtype; gov smallint; del integer; words text[]; need integer;
begin
  select * into src from commerce_products where commerce_products.id = p_product and deleted_at is null;
  if not found or auth.uid() is null then return; end if;
  select governorate_id, delegation_id into gov, del from professional_profiles where user_id = src.commerce_id;
  select array_agg(distinct w) into words
    from regexp_split_to_table(lower(src.title), '[^[:alnum:]]+') w where char_length(w) >= 3;
  if words is null then return; end if;
  need := greatest(1, ceil(array_length(words, 1) / 2.0)::int);
  return query
  select cp.id, cp.commerce_id, p.business_name, cp.title, cp.price, public.product_flash_price(cp.id),
         cp.availability, p.delegation_id = del, cp.image_path
    from commerce_products cp
    join professional_profiles p on p.user_id = cp.commerce_id
   where cp.commerce_id <> src.commerce_id and cp.is_active and cp.deleted_at is null
     and p.governorate_id = gov and public.pro_is_public(cp.commerce_id)
     and (select count(*) from unnest(words) w where lower(cp.title) like '%' || w || '%') >= need
   order by (select count(*) from unnest(words) w where lower(cp.title) like '%' || w || '%') desc,
            coalesce(public.product_flash_price(cp.id), cp.price)
   limit 8;
end $$;

-- 3.4 Prévenez-moi quand le produit revient en stock
create table if not exists public.stock_alerts (
  user_id uuid not null references public.profiles(id) on delete cascade,
  product_id uuid not null references public.commerce_products(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
alter table public.stock_alerts enable row level security;
drop policy if exists "stock_alerts: moi" on public.stock_alerts;
create policy "stock_alerts: moi" on public.stock_alerts for select to authenticated using (user_id = auth.uid());

create or replace function public.toggle_stock_alert(p_product uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if exists (select 1 from stock_alerts where user_id = uid and product_id = p_product) then
    delete from stock_alerts where user_id = uid and product_id = p_product;
    return false;
  end if;
  if not exists (select 1 from commerce_products where id = p_product and deleted_at is null) then
    raise exception 'Produit introuvable.';
  end if;
  if (select count(*) from stock_alerts where user_id = uid) >= 100 then raise exception 'Maximum 100 alertes.'; end if;
  insert into stock_alerts (user_id, product_id) values (uid, p_product);
  return true;
end $$;

create or replace function public.trg_back_in_stock() returns trigger
language plpgsql security definer set search_path = public as $$
declare a record; biz text;
begin
  if (old.availability = 'out' or old.stock = 0 or not old.is_active)
     and new.availability <> 'out' and new.stock > 0 and new.is_active and new.deleted_at is null then
    select business_name into biz from professional_profiles where user_id = new.commerce_id;
    for a in delete from stock_alerts where product_id = new.id returning user_id loop
      perform public.notify(a.user_id, 'back_in_stock',
        jsonb_build_object('product_id', new.id, 'owner_id', new.commerce_id, 'title', new.title, 'business', biz));
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists back_in_stock on public.commerce_products;
create trigger back_in_stock after update of availability, stock, is_active on public.commerce_products
  for each row execute function public.trg_back_in_stock();

-- ======================================================= PHASE 4
-- 4.1 Mes points, boutique par boutique
create or replace function public.my_points() returns table (
  commerce_id uuid, business_name text, photo_path text, points integer, lifetime_points integer, tier text,
  value_dt numeric, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select a.commerce_id, p.business_name, p.photo_path, a.points, a.lifetime_points, a.tier,
         round(a.points::numeric / 100, 3), a.updated_at
    from commerce_loyalty_accounts a
    join professional_profiles p on p.user_id = a.commerce_id
   where a.client_id = auth.uid() and (a.points > 0 or a.lifetime_points > 0)
   order by a.points desc, a.updated_at desc
$$;

-- 4.2 Houmti Daily : ce qui se passe aujourd'hui dans ma 7ouma
create or replace function public.my_daily(p_governorate smallint default null, p_delegation integer default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); gov smallint := p_governorate; del integer := p_delegation; res jsonb;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if gov is null then select governorate_id, delegation_id into gov, del from client_zones where user_id = uid; end if;
  select jsonb_build_object(
    'governorate_id', gov, 'delegation_id', del,
    'flash', coalesce((select jsonb_agg(x) from (
        select f.id, f.owner_id, f.title, f.ends_at, f.flash_price, f.product_id, p.business_name,
               cp.title as product_title, cp.price as product_price, cp.image_path,
               case when f.quantity is null then null else greatest(f.quantity - f.sold, 0) end as left_count
          from flash_offers f join professional_profiles p on p.user_id = f.owner_id
          left join commerce_products cp on cp.id = f.product_id
         where f.ends_at > now() and (f.quantity is null or f.sold < f.quantity) and public.pro_is_public(f.owner_id)
           and (gov is null or p.governorate_id = gov) and (del is null or p.delegation_id = del)
         order by f.ends_at limit 6) x), '[]'::jsonb),
    'promos', coalesce((select jsonb_agg(x) from (
        select pm.id, pm.owner_id, pm.title, pm.image_path, pm.ends_at, p.business_name
          from promotions pm join professional_profiles p on p.user_id = pm.owner_id
         where pm.status = 'approved' and pm.ends_at >= public.tn_today() and public.pro_is_public(pm.owner_id)
           and (gov is null or p.governorate_id = gov) and (del is null or p.delegation_id = del)
         order by pm.created_at desc limit 6) x), '[]'::jsonb),
    'posts', coalesce((select jsonb_agg(x) from (
        select c.id, c.kind, c.title, c.created_at, p.business_name
          from community_posts c join professional_profiles p on p.user_id = c.author_id
         where c.status = 'approved' and c.created_at > now() - interval '24 hours'
           and (gov is null or c.governorate_id = gov) and (del is null or c.delegation_id is null or c.delegation_id = del)
         order by c.created_at desc limit 5) x), '[]'::jsonb),
    'new_shops', coalesce((select jsonb_agg(x) from (
        select p.user_id, p.business_name, p.photo_path, p.account_kind
          from professional_profiles p
         where p.status = 'approved' and coalesce(p.reviewed_at, p.created_at) > now() - interval '14 days'
           and public.pro_is_public(p.user_id)
           and (gov is null or p.governorate_id = gov) and (del is null or p.delegation_id = del)
         order by coalesce(p.reviewed_at, p.created_at) desc limit 6) x), '[]'::jsonb),
    'my_today', coalesce((select jsonb_agg(x order by x.starts_at) from (
        select 'booking' as kind, b.id, b.starts_at, p.business_name
          from bookings b join professional_profiles p on p.user_id = b.professional_id
         where b.client_id = uid and b.status in ('scheduled', 'pro_on_way', 'in_progress')
           and (b.starts_at at time zone 'Africa/Tunis')::date = public.tn_today()
        union all
        select 'cbooking', cb.id, cb.starts_at, p.business_name
          from commerce_bookings cb join professional_profiles p on p.user_id = cb.commerce_id
         where cb.client_id = uid and cb.status in ('pending', 'confirmed')
           and (cb.starts_at at time zone 'Africa/Tunis')::date = public.tn_today()) x), '[]'::jsonb),
    'points', (select jsonb_build_object('total', coalesce(sum(points), 0), 'shops', count(*) filter (where points > 0))
                 from commerce_loyalty_accounts where client_id = uid)
  ) into res;
  return res;
end $$;

-- ======================================================= PHASE 5 : SOS
create or replace function public.sos_candidates(p_category uuid, p_governorate smallint, p_delegation integer)
returns table (user_id uuid, business_name text, available_now boolean, same_delegation boolean)
language sql stable security definer set search_path = public as $$
  select p.user_id, p.business_name,
         exists (select 1 from pro_available_now a where a.user_id = p.user_id and a.until_at > now()),
         p.delegation_id = p_delegation
    from professional_profiles p
   where auth.uid() is not null and public.pro_is_approved(p.user_id) and p.governorate_id = p_governorate
     and exists (select 1 from professional_categories pc where pc.user_id = p.user_id and pc.category_id = p_category)
   order by 3 desc, 4 desc, p.reviewed_at desc nulls last
   limit 5
$$;

create or replace function public.create_sos_request(p_category uuid, p_description text, p_governorate smallint,
                                                     p_delegation integer, p_locality text, p_street text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare ids uuid[]; rid uuid; pid uuid; cat text;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if (select count(*) from requests where client_id = auth.uid() and urgency = 'urgent'
        and created_at > now() - interval '1 hour') >= 3 then
    raise exception 'Trop de demandes urgentes en une heure.';
  end if;
  select array_agg(c.user_id) into ids from public.sos_candidates(p_category, p_governorate, p_delegation) c;
  if ids is null then
    raise exception 'Aucun professionnel de cette catégorie dans votre gouvernorat pour le moment.';
  end if;
  rid := public.create_quote_request(p_category, null, 'SOS', p_description, 'urgent', p_governorate, p_delegation,
                                     p_locality, p_street, null, null, public.tn_today(), null, ids, '[]'::jsonb);
  select name_fr into cat from categories where id = p_category;
  foreach pid in array ids loop
    perform public.notify(pid, 'sos_request', jsonb_build_object('request_id', rid, 'category', cat));
  end loop;
  return jsonb_build_object('request_id', rid, 'sent_to', array_length(ids, 1));
end $$;

-- ======================================================= PHASE 7 : admin
create or replace function public.admin_stats(p_days integer default 30) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d integer := least(greatest(coalesce(p_days, 30), 7), 180);
begin
  perform public.admin_begin('dashboard', false);
  return jsonb_build_object(
    'days', d,
    'series', (select jsonb_agg(jsonb_build_object(
        'day', g.day,
        'clients', (select count(*) from profiles where role::text = 'client' and (created_at at time zone 'Africa/Tunis')::date = g.day),
        'pros', (select count(*) from professional_profiles where (created_at at time zone 'Africa/Tunis')::date = g.day),
        'orders', (select count(*) from commerce_orders where (created_at at time zone 'Africa/Tunis')::date = g.day),
        'bookings', (select count(*) from bookings where (created_at at time zone 'Africa/Tunis')::date = g.day)
                  + (select count(*) from commerce_bookings where (created_at at time zone 'Africa/Tunis')::date = g.day),
        'requests', (select count(*) from requests where (created_at at time zone 'Africa/Tunis')::date = g.day),
        'posts', (select count(*) from community_posts where (created_at at time zone 'Africa/Tunis')::date = g.day),
        'revenue', (select coalesce(sum(total), 0) from commerce_orders where status = 'completed'
                      and (created_at at time zone 'Africa/Tunis')::date = g.day)
      ) order by g.day)
      from (select generate_series(public.tn_today() - (d - 1), public.tn_today(), interval '1 day')::date as day) g),
    'totals', jsonb_build_object(
        'clients', (select count(*) from profiles where role::text = 'client' and deleted_at is null),
        'pros', (select count(*) from professional_profiles where status = 'approved'),
        'orders', (select count(*) from commerce_orders where created_at > now() - make_interval(days => d)),
        'orders_completed', (select count(*) from commerce_orders where status = 'completed' and created_at > now() - make_interval(days => d)),
        'bookings', (select count(*) from bookings where created_at > now() - make_interval(days => d))
                  + (select count(*) from commerce_bookings where created_at > now() - make_interval(days => d)),
        'requests', (select count(*) from requests where created_at > now() - make_interval(days => d)),
        'sos', (select count(*) from requests where urgency = 'urgent' and created_at > now() - make_interval(days => d)),
        'posts', (select count(*) from community_posts where created_at > now() - make_interval(days => d)),
        'flash', (select count(*) from flash_offers where created_at > now() - make_interval(days => d)),
        'revenue', (select coalesce(sum(total), 0) from commerce_orders where status = 'completed' and created_at > now() - make_interval(days => d))),
    'top_shops', coalesce((select jsonb_agg(x) from (
        select p.business_name, count(*) as orders, coalesce(sum(o.total) filter (where o.status = 'completed'), 0) as revenue
          from commerce_orders o join professional_profiles p on p.user_id = o.commerce_id
         where o.created_at > now() - make_interval(days => d)
         group by p.business_name order by count(*) desc limit 10) x), '[]'::jsonb),
    'zones', coalesce((select jsonb_agg(x) from (
        select g.name_fr as name, count(*) as clients
          from client_zones z join governorates g on g.id = z.governorate_id
         group by g.name_fr order by count(*) desc limit 10) x), '[]'::jsonb));
end $$;

create table if not exists public.admin_campaigns (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid references public.profiles(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 3 and 80),
  body text not null check (char_length(btrim(body)) between 3 and 300),
  audience text not null check (audience in ('all', 'client', 'professional')),
  governorate_id smallint,
  sent_count integer not null default 0,
  created_at timestamptz not null default now()
);
alter table public.admin_campaigns enable row level security;

create or replace function public.admin_send_campaign(p_title text, p_body text, p_audience text, p_governorate smallint default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare a uuid; cid uuid; n integer := 0; u record;
begin
  a := public.admin_begin('campaigns');
  if p_audience not in ('all', 'client', 'professional') then raise exception 'Public invalide.'; end if;
  if exists (select 1 from admin_campaigns where created_at > now() - interval '10 minutes') then
    raise exception 'Une campagne vient d''être envoyée. Attendez 10 minutes.';
  end if;
  insert into admin_campaigns (admin_id, title, body, audience, governorate_id)
  values (a, btrim(p_title), btrim(p_body), p_audience, p_governorate) returning id into cid;
  for u in
    select pr.id from profiles pr
     where pr.is_active and pr.deleted_at is null and pr.role in ('client', 'professional')
       and (p_audience = 'all' or pr.role::text = p_audience)
       and (p_governorate is null
            or exists (select 1 from client_zones z where z.user_id = pr.id and z.governorate_id = p_governorate)
            or exists (select 1 from professional_profiles pp where pp.user_id = pr.id and pp.governorate_id = p_governorate))
     limit 20000
  loop
    perform public.notify(u.id, 'campaign', jsonb_build_object('campaign_id', cid, 'title', btrim(p_title), 'body', btrim(p_body)));
    n := n + 1;
  end loop;
  update admin_campaigns set sent_count = n where id = cid;
  perform public.admin_log(a, 'campaign_sent', 'campaign', cid::text, jsonb_build_object('sent', n, 'audience', p_audience));
  return n;
end $$;

create or replace function public.admin_list_campaigns() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('campaigns', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select c.*, g.name_fr as governorate from admin_campaigns c left join governorates g on g.id = c.governorate_id
     order by c.created_at desc limit 50) x), '[]'::jsonb);
end $$;

-- ======================================================= Droits
do $$
declare f text;
begin
  foreach f in array array[
    'create_flash_offer(text,text,integer,uuid,numeric,integer)', 'product_flash_info(uuid)',
    'flash_offers_near(double precision,double precision,integer)', 'pro_trust(uuid)', 'compare_prices(uuid)',
    'toggle_stock_alert(uuid)', 'my_points()', 'my_daily(smallint,integer)', 'sos_candidates(uuid,smallint,integer)',
    'create_sos_request(uuid,text,smallint,integer,text,text)', 'admin_stats(integer)',
    'admin_send_campaign(text,text,text,smallint)', 'admin_list_campaigns()']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke execute on function public.trg_back_in_stock() from public, anon, authenticated;
