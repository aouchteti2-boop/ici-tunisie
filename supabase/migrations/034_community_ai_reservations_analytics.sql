-- Notifications intelligentes, ambassadeurs, communauté, recherche vocale/photo,
-- assistant commerce, réservation produit, listes, analyses, qualité, tourisme,
-- éco-score et accessibilité assistée.
-- À exécuter après 033_hard_delete_user_accounts.sql.
-- Aucun paiement en ligne n'est intégré.

-- Notifications intelligentes avec limites de fréquence.
create table if not exists public.notification_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  abandoned_cart boolean not null default true,
  promotions_nearby boolean not null default true,
  loyalty_reminders boolean not null default true,
  community_updates boolean not null default true,
  quiet_hours_start smallint check(quiet_hours_start between 0 and 23),
  quiet_hours_end smallint check(quiet_hours_end between 0 and 23),
  max_per_day integer not null default 5 check(max_per_day between 0 and 50),
  updated_at timestamptz not null default now()
);

alter table public.notification_preferences enable row level security;
drop policy if exists "notification preferences: owner" on public.notification_preferences;
create policy "notification preferences: owner" on public.notification_preferences
  for all to authenticated using(user_id=auth.uid()) with check(user_id=auth.uid());

create or replace function public.save_notification_preferences(
  p_abandoned boolean,p_nearby boolean,p_loyalty boolean,p_community boolean,
  p_quiet_start smallint,p_quiet_end smallint,p_max_per_day integer
) returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if p_max_per_day not between 0 and 50 then raise exception 'Limite invalide.'; end if;
  insert into public.notification_preferences
    (user_id,abandoned_cart,promotions_nearby,loyalty_reminders,community_updates,
     quiet_hours_start,quiet_hours_end,max_per_day,updated_at)
  values(uid,p_abandoned,p_nearby,p_loyalty,p_community,p_quiet_start,p_quiet_end,p_max_per_day,now())
  on conflict(user_id) do update set
    abandoned_cart=excluded.abandoned_cart,promotions_nearby=excluded.promotions_nearby,
    loyalty_reminders=excluded.loyalty_reminders,community_updates=excluded.community_updates,
    quiet_hours_start=excluded.quiet_hours_start,quiet_hours_end=excluded.quiet_hours_end,
    max_per_day=excluded.max_per_day,updated_at=now();
end $$;

create or replace function public.send_smart_notification(
  p_user uuid,p_kind text,p_data jsonb
) returns boolean language plpgsql security definer set search_path=public as $$
declare pref_found boolean:=false; pref public.notification_preferences%rowtype; sent_today integer;
begin
  select * into pref from public.notification_preferences where user_id=p_user;
  pref_found:=found;
  if pref_found and (
     p_kind='abandoned_cart' and pref.abandoned_cart=false
     or p_kind='promotion_nearby' and pref.promotions_nearby=false
     or p_kind='loyalty' and pref.loyalty_reminders=false
     or p_kind='community' and pref.community_updates=false
  )
  then return false; end if;
  select count(*)::integer into sent_today from public.notifications
   where user_id=p_user and created_at>=date_trunc('day',now());
  if sent_today>=coalesce(pref.max_per_day,5) then return false; end if;
  perform public.notify(p_user,p_kind,coalesce(p_data,'{}'::jsonb));
  return true;
end $$;

-- Ambassadeurs locaux et codes partenaires.
create table if not exists public.commerce_ambassadors (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  ambassador_id uuid not null references public.profiles(id) on delete cascade,
  code text not null check(char_length(code) between 6 and 32),
  commission text not null default 'none',
  status text not null default 'pending' check(status in('pending','active','paused','ended')),
  created_at timestamptz not null default now(),
  unique(commerce_id,ambassador_id),
  unique(commerce_id,code)
);

create table if not exists public.commerce_ambassador_uses (
  id uuid primary key default gen_random_uuid(),
  ambassador_id uuid not null references public.commerce_ambassadors(id) on delete cascade,
  referred_client uuid references public.profiles(id) on delete set null,
  order_id uuid references public.commerce_orders(id) on delete set null,
  attributed_at timestamptz not null default now()
);

-- Publications communautaires locales.
create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  commerce_id uuid references public.professional_profiles(user_id) on delete set null,
  governorate_id smallint,
  delegation_id integer,
  kind text not null check(kind in('recommendation','event','question','offer')),
  title text not null check(char_length(trim(title)) between 2 and 120),
  body text not null check(char_length(trim(body)) between 3 and 3000),
  image_path text,
  status text not null default 'pending' check(status in('pending','approved','hidden')),
  created_at timestamptz not null default now()
);
create table if not exists public.community_post_reports (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts(id) on delete cascade,
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reason text not null check(char_length(trim(reason)) between 3 and 500),
  status text not null default 'open' check(status in('open','reviewed','closed')),
  created_at timestamptz not null default now(),
  unique(post_id,reporter_id)
);
alter table public.community_posts enable row level security;
alter table public.community_post_reports enable row level security;
drop policy if exists "community posts: approved read" on public.community_posts;
create policy "community posts: approved read" on public.community_posts
  for select to anon,authenticated using(status='approved');
drop policy if exists "community posts: author read" on public.community_posts;
create policy "community posts: author read" on public.community_posts
  for select to authenticated using(author_id=auth.uid());
drop policy if exists "community reports: reporter" on public.community_post_reports;
create policy "community reports: reporter" on public.community_post_reports
  for select to authenticated using(reporter_id=auth.uid());

create or replace function public.create_community_post(
  p_commerce uuid,p_governorate smallint,p_delegation integer,
  p_kind text,p_title text,p_body text,p_image text
) returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); pid uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if p_kind not in('recommendation','event','question','offer') then raise exception 'Type invalide.'; end if;
  if char_length(trim(coalesce(p_title,''))) not between 2 and 120
     or char_length(trim(coalesce(p_body,''))) not between 3 and 3000
  then raise exception 'Publication invalide.'; end if;
  if p_commerce is not null and not public.pro_is_public_commerce(p_commerce) then
    raise exception 'Commerce indisponible.';
  end if;
  insert into public.community_posts
    (author_id,commerce_id,governorate_id,delegation_id,kind,title,body,image_path,status)
  values(uid,p_commerce,p_governorate,p_delegation,p_kind,btrim(p_title),btrim(p_body),nullif(btrim(p_image),''),'pending')
  returning id into pid;
  return pid;
end $$;

-- Recherche vocale / image : métadonnées conservées, résultat basé sur le moteur existant.
create table if not exists public.visual_search_requests (
  id uuid primary key default gen_random_uuid(),
  client_id uuid references public.profiles(id) on delete set null,
  image_path text,
  voice_text text,
  recognized_text text,
  status text not null default 'pending' check(status in('pending','processed','failed')),
  created_at timestamptz not null default now()
);

-- Assistant commerce : questions/réponses locales et journal explicatif.
create table if not exists public.commerce_assistant_knowledge (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  question text not null,
  answer text not null,
  priority integer not null default 0,
  is_active boolean not null default true,
  updated_at timestamptz not null default now()
);
create table if not exists public.commerce_assistant_queries (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  question text not null,
  answer text,
  source text not null default 'knowledge' check(source in('knowledge','fallback','human')),
  created_at timestamptz not null default now()
);

create or replace function public.ask_commerce_assistant(p_commerce uuid,p_question text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); knowledge record; result text; source text:='fallback'; qid uuid;
begin
  if uid is null or char_length(trim(coalesce(p_question,''))) not between 2 and 1000 then
    raise exception 'Question invalide.';
  end if;
  if not public.pro_is_public_commerce(p_commerce) then raise exception 'Commerce indisponible.'; end if;
  select answer into knowledge
    from public.commerce_assistant_knowledge
   where commerce_id=p_commerce and is_active
     and lower(question) like '%'||lower(trim(p_question))||'%'
   order by priority desc limit 1;
  result:=knowledge.answer;
  if result is not null then source:='knowledge'; end if;
  if result is null then
    result:='Votre question a été enregistrée. Le commerçant pourra y répondre.';
  end if;
  insert into public.commerce_assistant_queries(commerce_id,client_id,question,answer,source)
  values(p_commerce,uid,btrim(p_question),result,source) returning id into qid;
  return jsonb_build_object('id',qid,'answer',result,'source',source);
end $$;

-- Réservation / mise de côté d'un produit.
create table if not exists public.commerce_product_reservations (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  branch_id uuid references public.commerce_branches(id) on delete set null,
  product_id uuid not null references public.commerce_products(id) on delete cascade,
  variant_id uuid references public.commerce_product_variants(id) on delete set null,
  client_id uuid not null references public.profiles(id) on delete cascade,
  quantity integer not null check(quantity between 1 and 100000),
  status text not null default 'held' check(status in('held','ready','collected','expired','cancelled')),
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index if not exists commerce_product_reservations_expiry_idx
  on public.commerce_product_reservations(status,expires_at);

create or replace function public.restore_commerce_reservation_stock()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if old.status in('held','ready') and new.status in('expired','cancelled') then
    if old.variant_id is null then
      update public.commerce_products set stock=stock+old.quantity
       where id=old.product_id;
    else
      update public.commerce_product_variants set stock=stock+old.quantity
       where id=old.variant_id;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists commerce_reservation_restore_stock
  on public.commerce_product_reservations;
create trigger commerce_reservation_restore_stock
  before update of status on public.commerce_product_reservations
  for each row execute function public.restore_commerce_reservation_stock();

create or replace function public.reserve_commerce_product(
  p_commerce uuid,p_branch uuid,p_product uuid,p_variant uuid,p_quantity integer,p_hours integer
) returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); rid uuid; stock_available integer;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if p_quantity not between 1 and 100000 or p_hours not between 1 and 168 then
    raise exception 'Réservation invalide.';
  end if;
  if p_branch is not null and not exists(
    select 1 from public.commerce_branches
     where id=p_branch and commerce_id=p_commerce and is_active
  ) then raise exception 'Point de retrait indisponible.'; end if;
  if p_variant is null then
    select stock into stock_available from public.commerce_products
     where id=p_product and commerce_id=p_commerce and is_active for update;
  else
    perform 1 from public.commerce_products
     where id=p_product and commerce_id=p_commerce and is_active for update;
    if not found then raise exception 'Produit indisponible.'; end if;
    select stock into stock_available from public.commerce_product_variants
     where id=p_variant and product_id=p_product and is_active for update;
  end if;
  if stock_available is null or stock_available<p_quantity then raise exception 'Stock insuffisant.'; end if;
  if p_variant is null then
    update public.commerce_products set stock=stock-p_quantity where id=p_product;
  else
    update public.commerce_product_variants set stock=stock-p_quantity where id=p_variant;
  end if;
  insert into public.commerce_product_reservations
    (commerce_id,branch_id,product_id,variant_id,client_id,quantity,expires_at)
  values(p_commerce,p_branch,p_product,p_variant,uid,p_quantity,now()+make_interval(hours=>p_hours))
  returning id into rid;
  return rid;
end $$;

create or replace function public.update_commerce_product_reservation(
  p_reservation uuid,p_status text
) returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); reservation public.commerce_product_reservations%rowtype;
begin
  if uid is null or p_status not in('ready','collected','cancelled') then
    raise exception 'Action invalide.';
  end if;
  select * into reservation from public.commerce_product_reservations
   where id=p_reservation for update;
  if not found then raise exception 'Réservation introuvable.'; end if;
  if reservation.status not in('held','ready') then
    raise exception 'Cette réservation ne peut plus être modifiée.';
  end if;
  if uid=reservation.client_id and p_status='cancelled' then
    update public.commerce_product_reservations set status='cancelled'
     where id=p_reservation;
  elsif uid=reservation.commerce_id and p_status in('ready','collected') then
    update public.commerce_product_reservations set status=p_status
     where id=p_reservation;
  else
    raise exception 'Action non autorisée.';
  end if;
end $$;

create or replace function public.expire_commerce_product_reservations()
returns integer language plpgsql security definer set search_path=public as $$
declare expired_count integer;
begin
  update public.commerce_product_reservations set status='expired'
   where status in('held','ready') and expires_at<=now();
  get diagnostics expired_count=row_count;
  return expired_count;
end $$;

-- Wishlists dynamiques, partage et alertes.
create table if not exists public.commerce_wishlists (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles(id) on delete cascade,
  name text not null check(char_length(trim(name)) between 1 and 100),
  is_public boolean not null default false,
  share_code text unique,
  created_at timestamptz not null default now()
);
create table if not exists public.commerce_wishlist_items (
  id uuid primary key default gen_random_uuid(),
  wishlist_id uuid not null references public.commerce_wishlists(id) on delete cascade,
  product_id uuid not null references public.commerce_products(id) on delete cascade,
  variant_id uuid references public.commerce_product_variants(id) on delete cascade,
  target_price numeric(12,3),
  notify_price_drop boolean not null default true,
  notify_birthday boolean not null default false,
  added_at timestamptz not null default now()
);
create unique index if not exists commerce_wishlist_item_unique
  on public.commerce_wishlist_items
    (wishlist_id,product_id,coalesce(variant_id,'00000000-0000-0000-0000-000000000000'));

-- Analyses commerciales: vues, clics, panier, conversion et meilleures heures.
create table if not exists public.commerce_analytics_events (
  id bigint generated always as identity primary key,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid references public.profiles(id) on delete set null,
  product_id uuid references public.commerce_products(id) on delete set null,
  kind text not null check(kind in('view','click','cart','checkout','order','abandoned_cart')),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists commerce_analytics_events_idx
  on public.commerce_analytics_events(commerce_id,created_at desc);

create or replace function public.record_commerce_analytics(
  p_commerce uuid,p_product uuid,p_kind text,p_metadata jsonb
) returns bigint language plpgsql security definer set search_path=public as $$
declare eid bigint;
begin
  if auth.uid() is null or not public.pro_is_public_commerce(p_commerce) then
    raise exception 'Commerce indisponible.';
  end if;
  if p_product is not null and not exists(
    select 1 from public.commerce_products
     where id=p_product and commerce_id=p_commerce and is_active
  ) then raise exception 'Produit invalide.'; end if;
  if p_kind not in('view','click','cart','checkout','order','abandoned_cart') then raise exception 'Événement invalide.'; end if;
  insert into public.commerce_analytics_events(commerce_id,client_id,product_id,kind,metadata)
  values(p_commerce,auth.uid(),p_product,p_kind,coalesce(p_metadata,'{}'::jsonb))
  returning id into eid;
  return eid;
end $$;

create or replace function public.commerce_analytics_summary(p_days integer default 30)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare uid uuid:=auth.uid(); result jsonb;
begin
  if uid is null or not exists(select 1 from public.professional_profiles where user_id=uid and account_kind='commerce') then
    raise exception 'Accès commerçant requis.';
  end if;
  if p_days not between 1 and 365 then raise exception 'Période invalide.'; end if;
  select jsonb_build_object(
    'views',count(*) filter(where kind='view'),
    'clicks',count(*) filter(where kind='click'),
    'carts',count(*) filter(where kind='cart'),
    'orders',count(*) filter(where kind='order'),
    'abandoned',count(*) filter(where kind='abandoned_cart'),
    'peak_hours',coalesce((
      select jsonb_agg(x order by x.count desc)
      from (select extract(hour from created_at)::integer as hour,count(*)::integer
              from public.commerce_analytics_events
             where commerce_id=uid and created_at>=now()-make_interval(days=>p_days)
             group by 1 order by 2 desc limit 5) x
    ),'[]'::jsonb)
  ) into result
  from public.commerce_analytics_events
  where commerce_id=uid and created_at>=now()-make_interval(days=>p_days);
  return result;
end $$;

-- Qualité livraison: photos, signature et incidents.
create table if not exists public.commerce_delivery_quality (
  order_id uuid primary key references public.commerce_orders(id) on delete cascade,
  package_photo_path text,
  handover_photo_path text,
  signature_path text,
  incident text,
  incident_status text not null default 'none' check(incident_status in('none','open','resolved','escalated')),
  recorded_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);

-- Circuits touristiques locaux.
create table if not exists public.local_tour_routes (
  id uuid primary key default gen_random_uuid(),
  title_fr text not null,
  title_ar text not null,
  governorate_id smallint,
  delegation_id integer,
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.local_tour_route_stops (
  route_id uuid not null references public.local_tour_routes(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  sort_order integer not null default 0,
  note text,
  primary key(route_id,commerce_id)
);

-- Éco-score avec badges vérifiables.
create table if not exists public.commerce_eco_profiles (
  commerce_id uuid primary key references public.professional_profiles(user_id) on delete cascade,
  local_product boolean not null default false,
  recyclable_packaging boolean not null default false,
  low_impact_delivery boolean not null default false,
  score integer not null default 0 check(score between 0 and 100),
  badge text check(badge in('bronze','silver','gold')),
  verified_at timestamptz,
  updated_at timestamptz not null default now()
);

create or replace function public.save_commerce_eco_profile(
  p_local boolean,p_recyclable boolean,p_low_delivery boolean
) returns integer language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); total integer;
begin
  if uid is null or not exists(select 1 from public.professional_profiles
    where user_id=uid and account_kind='commerce') then raise exception 'Réservé aux commerçants.'; end if;
  total:=case when p_local then 40 else 0 end
       +case when p_recyclable then 35 else 0 end
       +case when p_low_delivery then 25 else 0 end;
  insert into public.commerce_eco_profiles
    (commerce_id,local_product,recyclable_packaging,low_impact_delivery,score,
     badge,updated_at)
  values(uid,p_local,p_recyclable,p_low_delivery,total,
         case when total>=80 then 'gold' when total>=50 then 'silver' when total>0 then 'bronze' end,now())
  on conflict(commerce_id) do update set
    local_product=excluded.local_product,recyclable_packaging=excluded.recyclable_packaging,
    low_impact_delivery=excluded.low_impact_delivery,score=excluded.score,
    badge=excluded.badge,updated_at=now();
  return total;
end $$;

-- Accessibilité assistée: préférences texte/audio/simplifié.
alter table public.commerce_preferences
  add column if not exists audio_descriptions boolean not null default false,
  add column if not exists simplified_navigation boolean not null default false,
  add column if not exists assisted_mode boolean not null default false;

-- Les tables privées ne sont accessibles qu'aux personnes concernées.
alter table public.commerce_ambassadors enable row level security;
alter table public.commerce_ambassador_uses enable row level security;
alter table public.visual_search_requests enable row level security;
alter table public.commerce_assistant_knowledge enable row level security;
alter table public.commerce_assistant_queries enable row level security;
alter table public.commerce_product_reservations enable row level security;
alter table public.commerce_wishlists enable row level security;
alter table public.commerce_wishlist_items enable row level security;
alter table public.commerce_analytics_events enable row level security;
alter table public.commerce_delivery_quality enable row level security;
alter table public.local_tour_routes enable row level security;
alter table public.local_tour_route_stops enable row level security;
alter table public.commerce_eco_profiles enable row level security;

drop policy if exists "ambassadors: commerce or ambassador" on public.commerce_ambassadors;
create policy "ambassadors: commerce or ambassador" on public.commerce_ambassadors
  for select to authenticated using(commerce_id=auth.uid() or ambassador_id=auth.uid());
drop policy if exists "ambassador uses: parties" on public.commerce_ambassador_uses;
create policy "ambassador uses: parties" on public.commerce_ambassador_uses
  for select to authenticated using(
    referred_client=auth.uid() or exists(
      select 1 from public.commerce_ambassadors a
       where a.id=ambassador_id and (a.commerce_id=auth.uid() or a.ambassador_id=auth.uid())
    )
  );
drop policy if exists "visual search: owner" on public.visual_search_requests;
create policy "visual search: owner" on public.visual_search_requests
  for select to authenticated using(client_id=auth.uid());
drop policy if exists "assistant knowledge: merchant" on public.commerce_assistant_knowledge;
create policy "assistant knowledge: merchant" on public.commerce_assistant_knowledge
  for all to authenticated using(commerce_id=auth.uid()) with check(commerce_id=auth.uid());
drop policy if exists "assistant queries: parties" on public.commerce_assistant_queries;
create policy "assistant queries: parties" on public.commerce_assistant_queries
  for select to authenticated using(client_id=auth.uid() or commerce_id=auth.uid());
drop policy if exists "product reservations: parties" on public.commerce_product_reservations;
create policy "product reservations: parties" on public.commerce_product_reservations
  for select to authenticated using(client_id=auth.uid() or commerce_id=auth.uid());
drop policy if exists "wishlists: owner or shared" on public.commerce_wishlists;
create policy "wishlists: owner or shared" on public.commerce_wishlists
  for select to authenticated using(client_id=auth.uid() or (is_public and share_code is not null));
drop policy if exists "wishlist items: owner or shared" on public.commerce_wishlist_items;
create policy "wishlist items: owner or shared" on public.commerce_wishlist_items
  for select to authenticated using(exists(
    select 1 from public.commerce_wishlists w where w.id=wishlist_id
      and (w.client_id=auth.uid() or (w.is_public and w.share_code is not null))
  ));
drop policy if exists "analytics: merchant read" on public.commerce_analytics_events;
create policy "analytics: merchant read" on public.commerce_analytics_events
  for select to authenticated using(commerce_id=auth.uid());
drop policy if exists "delivery quality: order parties" on public.commerce_delivery_quality;
create policy "delivery quality: order parties" on public.commerce_delivery_quality
  for select to authenticated using(exists(
    select 1 from public.commerce_orders o where o.id=order_id
      and (o.client_id=auth.uid() or o.commerce_id=auth.uid())
  ));
drop policy if exists "tour routes: public active" on public.local_tour_routes;
create policy "tour routes: public active" on public.local_tour_routes
  for select to anon,authenticated using(is_active);
drop policy if exists "tour stops: public active route" on public.local_tour_route_stops;
create policy "tour stops: public active route" on public.local_tour_route_stops
  for select to anon,authenticated using(exists(
    select 1 from public.local_tour_routes r where r.id=route_id and r.is_active
  ));
drop policy if exists "eco profiles: public read" on public.commerce_eco_profiles;
create policy "eco profiles: public read" on public.commerce_eco_profiles
  for select to anon,authenticated using(public.pro_is_public_commerce(commerce_id));

-- Droits RPC.
revoke execute on function public.save_notification_preferences(boolean,boolean,boolean,boolean,smallint,smallint,integer) from public,anon;
grant execute on function public.save_notification_preferences(boolean,boolean,boolean,boolean,smallint,smallint,integer) to authenticated;
revoke execute on function public.send_smart_notification(uuid,text,jsonb) from public,anon,authenticated;
revoke execute on function public.create_community_post(uuid,smallint,integer,text,text,text,text) from public,anon;
grant execute on function public.create_community_post(uuid,smallint,integer,text,text,text,text) to authenticated;
revoke execute on function public.ask_commerce_assistant(uuid,text) from public,anon;
grant execute on function public.ask_commerce_assistant(uuid,text) to authenticated;
revoke execute on function public.reserve_commerce_product(uuid,uuid,uuid,uuid,integer,integer) from public,anon;
grant execute on function public.reserve_commerce_product(uuid,uuid,uuid,uuid,integer,integer) to authenticated;
revoke execute on function public.update_commerce_product_reservation(uuid,text) from public,anon;
grant execute on function public.update_commerce_product_reservation(uuid,text) to authenticated;
revoke execute on function public.expire_commerce_product_reservations() from public,anon,authenticated;
grant execute on function public.expire_commerce_product_reservations() to service_role;
revoke execute on function public.record_commerce_analytics(uuid,uuid,text,jsonb) from public,anon;
grant execute on function public.record_commerce_analytics(uuid,uuid,text,jsonb) to authenticated;
revoke execute on function public.commerce_analytics_summary(integer) from public,anon;
grant execute on function public.commerce_analytics_summary(integer) to authenticated;
revoke execute on function public.save_commerce_eco_profile(boolean,boolean,boolean) from public,anon;
grant execute on function public.save_commerce_eco_profile(boolean,boolean,boolean) to authenticated;
