-- 055 : finitions de la mise à niveau (chat, récompenses des boutiques, stock « à confirmer », flash avec photo,
-- produit du jour, budget + « qui a ce produit ? », documents qui expirent, photo dans les avis, centres d'intérêt,
-- confidentialité, clients actifs, notifications en anglais).

-- ======================================================= 1. CHAT
-- Photos dans le chat boutique (même dossier « chat-files », rangé par conversation)
create or replace function public.chat_path_ok(p text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare cid uuid;
begin
  begin
    cid := ((storage.foldername(p))[1])::uuid;
  exception when others then
    return false;
  end;
  return exists (select 1 from conversations c where c.id = cid and (c.client_id = auth.uid() or c.professional_id = auth.uid()))
      or exists (select 1 from commerce_conversations c where c.id = cid and (c.client_id = auth.uid() or c.commerce_id = auth.uid()));
end $$;

-- Bloquer quelqu'un : plus aucun message dans les deux sens
create table if not exists public.user_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
alter table public.user_blocks enable row level security;
drop policy if exists "blocks: moi" on public.user_blocks;
create policy "blocks: moi" on public.user_blocks for select to authenticated using (blocker_id = auth.uid());

create or replace function public.is_blocked_between(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from user_blocks where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a))
$$;

create or replace function public.conversation_other(p_conversation uuid, p_kind text) returns uuid
language sql stable security definer set search_path = public as $$
  select case when p_kind = 'shop' then
           (select case when c.client_id = auth.uid() then c.commerce_id when c.commerce_id = auth.uid() then c.client_id end
              from commerce_conversations c where c.id = p_conversation)
         else
           (select case when c.client_id = auth.uid() then c.professional_id when c.professional_id = auth.uid() then c.client_id end
              from conversations c where c.id = p_conversation)
         end
$$;

create or replace function public.conversation_block_state(p_conversation uuid, p_kind text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare o uuid := public.conversation_other(p_conversation, p_kind);
begin
  if o is null then raise exception 'Conversation introuvable.'; end if;
  return jsonb_build_object(
    'blocked_by_me', exists (select 1 from user_blocks where blocker_id = auth.uid() and blocked_id = o),
    'blocked_me', exists (select 1 from user_blocks where blocker_id = o and blocked_id = auth.uid()));
end $$;

create or replace function public.toggle_block_conversation(p_conversation uuid, p_kind text) returns boolean
language plpgsql security definer set search_path = public as $$
declare o uuid := public.conversation_other(p_conversation, p_kind);
begin
  if o is null then raise exception 'Conversation introuvable.'; end if;
  if exists (select 1 from user_blocks where blocker_id = auth.uid() and blocked_id = o) then
    delete from user_blocks where blocker_id = auth.uid() and blocked_id = o;
    return false;
  end if;
  insert into user_blocks (blocker_id, blocked_id) values (auth.uid(), o);
  return true;
end $$;

-- Les deux fonctions d'envoi refusent si l'un a bloqué l'autre ; le chat boutique vérifie le dossier de la photo
do $$
declare d text;
begin
  select pg_get_functiondef('public.send_message(uuid,text,text)'::regprocedure) into d;
  if position('is_blocked_between' in d) = 0 then
    d := replace(d,
      'if not found or not (c.client_id = uid or c.professional_id = uid) then raise exception ''Accès refusé.''; end if;',
      'if not found or not (c.client_id = uid or c.professional_id = uid) then raise exception ''Accès refusé.''; end if;
  if public.is_blocked_between(c.client_id, c.professional_id) then
    raise exception ''Discussion bloquée : vous ne pouvez plus vous écrire.'';
  end if;');
    execute d;
  end if;
  select pg_get_functiondef('public.send_commerce_message(uuid,text,text)'::regprocedure) into d;
  if position('is_blocked_between' in d) = 0 then
    d := replace(d,
      '  if char_length(trim(coalesce(p_body, ''''))) = 0 and nullif(trim(coalesce(p_attachment, '''')), '''') is null then',
      '  if public.is_blocked_between(c.client_id, c.commerce_id) then
    raise exception ''Discussion bloquée : vous ne pouvez plus vous écrire.'';
  end if;
  if nullif(trim(coalesce(p_attachment, '''')), '''') is not null and p_attachment not like p_conversation::text || ''/%'' then
    raise exception ''Fichier invalide.'';
  end if;
  if char_length(trim(coalesce(p_body, ''''))) = 0 and nullif(trim(coalesce(p_attachment, '''')), '''') is null then');
    execute d;
  end if;
end $$;

-- Une seule liste : devis (pros) + boutiques
create or replace function public.my_all_conversations()
returns table (kind text, id uuid, other_name text, subtitle text, last_body text, last_photo boolean,
               last_at timestamptz, unread integer, closed boolean)
language sql stable security definer set search_path = public as $$
  select 'quote', x.id, x.other_name, x.request_number, x.last_body, x.last_photo, x.last_at, x.unread, x.closed
    from public.my_conversations() x
  union all
  select 'shop', c.id,
         case when c.client_id = auth.uid() then coalesce(p.business_name, '')
              else nullif(btrim(coalesce(cp.first_name, '') || ' ' || left(coalesce(cp.last_name, ''), 1)), '') end,
         (select o.number from commerce_orders o where o.id = c.order_id),
         coalesce((select m.body from commerce_messages m where m.conversation_id = c.id order by m.created_at desc limit 1), ''),
         coalesce((select m.attachment_path is not null from commerce_messages m where m.conversation_id = c.id order by m.created_at desc limit 1), false),
         coalesce(c.last_message_at, c.created_at),
         (select count(*)::integer from notifications n where n.user_id = auth.uid() and n.kind = 'commerce_message'
            and not n.is_read and n.data->>'conversation_id' = c.id::text),
         false
    from commerce_conversations c
    join professional_profiles p on p.user_id = c.commerce_id
    join profiles cp on cp.id = c.client_id
   where (c.client_id = auth.uid() or c.commerce_id = auth.uid()) and c.client_id <> c.commerce_id
     and exists (select 1 from commerce_messages m where m.conversation_id = c.id)
   order by 7 desc
$$;

-- ======================================================= 2. RÉCOMPENSES DES BOUTIQUES (points par boutique)
alter table public.commerce_loyalty_ledger alter column order_id drop not null;
alter table public.commerce_loyalty_ledger drop constraint if exists commerce_loyalty_ledger_event_check;
alter table public.commerce_loyalty_ledger add constraint commerce_loyalty_ledger_event_check
  check (event in ('redeemed', 'restored', 'earned', 'reward', 'reward_refund', 'expired'));
alter table public.commerce_loyalty_ledger add column if not exists note text;

create table if not exists public.commerce_rewards (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 2 and 80),
  points_cost integer not null check (points_cost between 10 and 100000),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists commerce_rewards_shop_idx on public.commerce_rewards (commerce_id);
alter table public.commerce_rewards enable row level security;
drop policy if exists "rewards: lecture" on public.commerce_rewards;
create policy "rewards: lecture" on public.commerce_rewards for select to authenticated using (is_active or commerce_id = auth.uid());

create table if not exists public.reward_redemptions (
  id uuid primary key default gen_random_uuid(),
  reward_id uuid references public.commerce_rewards(id) on delete set null,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  points integer not null,
  code text not null unique,
  status text not null default 'pending' check (status in ('pending', 'used', 'expired', 'cancelled')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '30 days',
  used_at timestamptz
);
create index if not exists reward_redemptions_client_idx on public.reward_redemptions (client_id, created_at desc);
create index if not exists reward_redemptions_shop_idx on public.reward_redemptions (commerce_id, created_at desc);
alter table public.reward_redemptions enable row level security;

create or replace function public.shop_rewards(p_commerce uuid)
returns table (id uuid, title text, points_cost integer, is_active boolean, my_points integer)
language sql stable security definer set search_path = public as $$
  select r.id, r.title, r.points_cost, r.is_active,
         coalesce((select a.points from commerce_loyalty_accounts a where a.commerce_id = p_commerce and a.client_id = auth.uid()), 0)
    from commerce_rewards r
   where r.commerce_id = p_commerce and auth.uid() is not null and (r.is_active or r.commerce_id = auth.uid())
   order by r.points_cost
$$;

create or replace function public.save_commerce_reward(p_id uuid, p_title text, p_points integer, p_active boolean default true)
returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); rid uuid;
begin
  if uid is null or not exists (select 1 from professional_profiles where user_id = uid and account_kind = 'commerce') then
    raise exception 'Réservé aux commerçants.';
  end if;
  if char_length(btrim(coalesce(p_title, ''))) not between 2 and 80 then raise exception 'Nom de 2 à 80 caractères.'; end if;
  if p_points is null or p_points not between 10 and 100000 then raise exception 'Points entre 10 et 100000.'; end if;
  if p_id is null then
    if (select count(*) from commerce_rewards where commerce_id = uid) >= 20 then raise exception 'Maximum 20 récompenses.'; end if;
    insert into commerce_rewards (commerce_id, title, points_cost, is_active)
    values (uid, btrim(p_title), p_points, coalesce(p_active, true)) returning id into rid;
  else
    update commerce_rewards set title = btrim(p_title), points_cost = p_points, is_active = coalesce(p_active, true)
     where id = p_id and commerce_id = uid returning id into rid;
    if rid is null then raise exception 'Récompense introuvable.'; end if;
  end if;
  return rid;
end $$;

create or replace function public.delete_commerce_reward(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from commerce_rewards where id = p_id and commerce_id = auth.uid();
  if not found then raise exception 'Récompense introuvable.'; end if;
end $$;

-- Le client échange ses points contre un code à montrer en boutique (valable 30 jours)
create or replace function public.redeem_reward(p_reward uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); r commerce_rewards%rowtype; bal integer; c text; rid uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  select * into r from commerce_rewards where id = p_reward and is_active;
  if not found then raise exception 'Récompense introuvable.'; end if;
  if r.commerce_id = uid then raise exception 'Impossible dans votre propre boutique.'; end if;
  select points into bal from commerce_loyalty_accounts where commerce_id = r.commerce_id and client_id = uid for update;
  if coalesce(bal, 0) < r.points_cost then
    raise exception 'Il vous manque % points.', r.points_cost - coalesce(bal, 0);
  end if;
  if (select count(*) from reward_redemptions where client_id = uid and status = 'pending') >= 10 then
    raise exception 'Utilisez d''abord vos codes en attente.';
  end if;
  loop
    c := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));
    exit when not exists (select 1 from reward_redemptions where code = c);
  end loop;
  update commerce_loyalty_accounts set points = points - r.points_cost, updated_at = now()
   where commerce_id = r.commerce_id and client_id = uid;
  insert into reward_redemptions (reward_id, commerce_id, client_id, title, points, code)
  values (r.id, r.commerce_id, uid, r.title, r.points_cost, c) returning id into rid;
  insert into commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta, note)
  values (r.commerce_id, uid, null, 'reward', -r.points_cost, r.title);
  perform public.notify(r.commerce_id, 'reward_redeemed', jsonb_build_object('redemption_id', rid, 'title', r.title, 'code', c));
  return jsonb_build_object('id', rid, 'code', c, 'title', r.title);
end $$;

create or replace function public.my_redemptions() returns table (
  id uuid, commerce_id uuid, business_name text, title text, points integer, code text, status text,
  created_at timestamptz, expires_at timestamptz, used_at timestamptz)
language sql stable security definer set search_path = public as $$
  select x.id, x.commerce_id, p.business_name, x.title, x.points, x.code, x.status, x.created_at, x.expires_at, x.used_at
    from reward_redemptions x join professional_profiles p on p.user_id = x.commerce_id
   where x.client_id = auth.uid()
   order by x.created_at desc limit 100
$$;

create or replace function public.shop_redemptions() returns table (
  id uuid, client_name text, title text, points integer, code text, status text, created_at timestamptz, used_at timestamptz)
language sql stable security definer set search_path = public as $$
  select x.id, coalesce(nullif(btrim(coalesce(pr.first_name, '') || ' ' || left(coalesce(pr.last_name, ''), 1)), ''), 'Client'),
         x.title, x.points, x.code, x.status, x.created_at, x.used_at
    from reward_redemptions x join profiles pr on pr.id = x.client_id
   where x.commerce_id = auth.uid()
   order by x.created_at desc limit 200
$$;

-- Le commerçant saisit le code montré par le client
create or replace function public.use_reward_code(p_code text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare x reward_redemptions%rowtype;
begin
  select * into x from reward_redemptions where code = upper(btrim(coalesce(p_code, ''))) and commerce_id = auth.uid() for update;
  if not found then raise exception 'Code inconnu pour votre boutique.'; end if;
  if x.status = 'used' then raise exception 'Ce code a déjà été utilisé.'; end if;
  if x.status <> 'pending' or x.expires_at < now() then raise exception 'Ce code n''est plus valable.'; end if;
  update reward_redemptions set status = 'used', used_at = now() where id = x.id;
  perform public.notify(x.client_id, 'reward_used', jsonb_build_object('title', x.title, 'commerce_id', x.commerce_id));
  return jsonb_build_object('title', x.title, 'points', x.points);
end $$;

-- Le client annule un code pas encore utilisé : ses points reviennent
create or replace function public.cancel_redemption(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare x reward_redemptions%rowtype;
begin
  select * into x from reward_redemptions where id = p_id and client_id = auth.uid() and status = 'pending' for update;
  if not found then raise exception 'Code introuvable ou déjà utilisé.'; end if;
  update reward_redemptions set status = 'cancelled' where id = x.id;
  update commerce_loyalty_accounts set points = points + x.points, updated_at = now()
   where commerce_id = x.commerce_id and client_id = x.client_id;
  insert into commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta, note)
  values (x.commerce_id, x.client_id, null, 'reward_refund', x.points, x.title);
end $$;

-- Tous les jours : codes expirés (points rendus) ; points sans activité depuis 12 mois (perdus, avec préavis 30 jours)
create or replace function public.loyalty_housekeeping() returns void
language plpgsql security definer set search_path = public as $$
declare x record;
begin
  for x in update reward_redemptions set status = 'expired'
            where status = 'pending' and expires_at < now() returning * loop
    update commerce_loyalty_accounts set points = points + x.points, updated_at = now()
     where commerce_id = x.commerce_id and client_id = x.client_id;
    insert into commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta, note)
    values (x.commerce_id, x.client_id, null, 'reward_refund', x.points, x.title);
  end loop;
  for x in select a.*, p.business_name from commerce_loyalty_accounts a join professional_profiles p on p.user_id = a.commerce_id
            where a.points > 0 and a.updated_at < now() - interval '335 days' and a.updated_at >= now() - interval '336 days' loop
    perform public.notify(x.client_id, 'points_expiring',
      jsonb_build_object('commerce_id', x.commerce_id, 'business', x.business_name, 'points', x.points));
  end loop;
  for x in select * from commerce_loyalty_accounts where points > 0 and updated_at < now() - interval '365 days' loop
    insert into commerce_loyalty_ledger (commerce_id, client_id, order_id, event, points_delta, note)
    values (x.commerce_id, x.client_id, null, 'expired', -x.points, '12 mois sans activité');
    update commerce_loyalty_accounts set points = 0, updated_at = now() where commerce_id = x.commerce_id and client_id = x.client_id;
  end loop;
end $$;

-- ======================================================= 3. STOCK « À CONFIRMER »
alter table public.commerce_products drop constraint if exists commerce_products_availability_check;
alter table public.commerce_products add constraint commerce_products_availability_check
  check (availability in ('available', 'limited', 'out', 'unknown'));

-- ======================================================= 4. FLASH : photo propre + catégorie
alter table public.flash_offers add column if not exists image_path text;

drop function if exists public.create_flash_offer(text, text, integer, uuid, numeric, integer);
create or replace function public.create_flash_offer(p_title text, p_details text, p_hours integer,
                                                     p_product uuid default null, p_price numeric default null,
                                                     p_quantity integer default null, p_image text default null)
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
  if nullif(btrim(coalesce(p_image, '')), '') is not null and p_image not like uid::text || '/%' then
    raise exception 'Photo invalide.';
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
  insert into flash_offers (owner_id, title, details, ends_at, product_id, flash_price, quantity, image_path)
  values (uid, t, nullif(btrim(coalesce(p_details, '')), ''),
          now() + make_interval(hours => greatest(1, least(coalesce(p_hours, 3), 12))),
          p_product, case when p_product is not null then round(p_price, 3) end,
          case when p_product is not null then p_quantity end, nullif(btrim(coalesce(p_image, '')), ''))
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
               product_title text, product_price numeric, image_path text, quantity integer, left_count integer,
               category_id uuid)
language sql stable security definer set search_path = public as $$
  select f.id, f.owner_id, f.title, f.details, f.ends_at, p.business_name, p.account_kind, p.photo_path, p.cover_path,
         case when p_lat is null or p_lng is null or coalesce(p.latitude, dl.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, dl.latitude, g.latitude),
                                             coalesce(p.longitude, dl.longitude, g.longitude))::numeric, 1) end,
         cp.id, f.flash_price, cp.title, cp.price, coalesce(f.image_path, cp.image_path), f.quantity,
         case when f.quantity is null then null else greatest(f.quantity - f.sold, 0) end,
         (select pc.category_id from professional_categories pc where pc.user_id = f.owner_id limit 1)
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

-- ======================================================= 5. PRODUIT DU JOUR
alter table public.commerce_products add column if not exists daily_until date;

create or replace function public.set_product_of_day(p_product uuid, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_on and (select count(*) from commerce_products where commerce_id = auth.uid() and daily_until >= public.tn_today()
                 and id <> p_product) >= 3 then
    raise exception 'Maximum 3 produits du jour.';
  end if;
  update commerce_products set daily_until = case when p_on then public.tn_today() end
   where id = p_product and commerce_id = auth.uid() and deleted_at is null;
  if not found then raise exception 'Produit introuvable.'; end if;
end $$;

-- ======================================================= 6. EXPRESS : budget + « Qui a ce produit ? »
alter table public.requests add column if not exists budget numeric(12,3) check (budget is null or budget between 1 and 1000000);

create or replace function public.set_request_budget(p_request uuid, p_budget numeric) returns void
language plpgsql security definer set search_path = public as $$
begin
  update requests set budget = case when p_budget is null or p_budget <= 0 then null else round(p_budget, 3) end
   where id = p_request and client_id = auth.uid();
  if not found then raise exception 'Demande introuvable.'; end if;
end $$;

create table if not exists public.product_asks (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 3 and 200),
  governorate_id smallint not null,
  delegation_id integer,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours'
);
create index if not exists product_asks_zone_idx on public.product_asks (governorate_id, delegation_id, created_at desc);
alter table public.product_asks enable row level security;

create table if not exists public.product_ask_replies (
  ask_id uuid not null references public.product_asks(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  available boolean not null,
  price numeric(12,3) check (price is null or price >= 0),
  note text check (note is null or char_length(note) <= 200),
  created_at timestamptz not null default now(),
  primary key (ask_id, commerce_id)
);
alter table public.product_ask_replies enable row level security;

create or replace function public.create_product_ask(p_body text, p_governorate smallint, p_delegation integer)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); aid uuid; n integer := 0; s record;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_body, ''))) not between 3 and 200 then raise exception 'Écrivez le produit (3 à 200 caractères).'; end if;
  if p_governorate is null then raise exception 'Choisissez votre zone.'; end if;
  if (select count(*) from product_asks where client_id = uid and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Maximum 5 questions par jour.';
  end if;
  insert into product_asks (client_id, body, governorate_id, delegation_id)
  values (uid, btrim(p_body), p_governorate, p_delegation) returning id into aid;
  for s in
    select p.user_id from professional_profiles p
     where p.account_kind = 'commerce' and p.user_id <> uid and public.pro_is_public(p.user_id)
       and p.governorate_id = p_governorate and (p_delegation is null or p.delegation_id = p_delegation)
     limit 60
  loop
    perform public.notify(s.user_id, 'product_ask', jsonb_build_object('ask_id', aid, 'body', left(btrim(p_body), 80)));
    n := n + 1;
  end loop;
  return jsonb_build_object('id', aid, 'sent_to', n);
end $$;

create or replace function public.reply_product_ask(p_ask uuid, p_available boolean, p_price numeric, p_note text)
returns void
language plpgsql security definer set search_path = public as $$
declare a product_asks%rowtype; biz text;
begin
  select * into a from product_asks where id = p_ask and expires_at > now();
  if not found then raise exception 'Question expirée.'; end if;
  if not exists (select 1 from professional_profiles where user_id = auth.uid() and account_kind = 'commerce') then
    raise exception 'Réservé aux commerçants.';
  end if;
  insert into product_ask_replies (ask_id, commerce_id, available, price, note)
  values (p_ask, auth.uid(), p_available, p_price, nullif(btrim(coalesce(p_note, '')), ''))
  on conflict (ask_id, commerce_id) do update set available = excluded.available, price = excluded.price,
        note = excluded.note, created_at = now();
  if p_available then
    select business_name into biz from professional_profiles where user_id = auth.uid();
    perform public.notify(a.client_id, 'product_ask_reply',
      jsonb_build_object('ask_id', p_ask, 'business', biz, 'owner_id', auth.uid(), 'body', left(a.body, 60), 'price', p_price));
  end if;
end $$;

create or replace function public.my_product_asks() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) from (
    select a.id, a.body, a.created_at, a.expires_at,
           coalesce((select jsonb_agg(jsonb_build_object('commerce_id', r.commerce_id, 'business_name', p.business_name,
                                                         'available', r.available, 'price', r.price, 'note', r.note,
                                                         'phone', p.phone) order by r.available desc, r.price nulls last)
                       from product_ask_replies r join professional_profiles p on p.user_id = r.commerce_id
                      where r.ask_id = a.id), '[]'::jsonb) as replies
      from product_asks a where a.client_id = auth.uid() and a.created_at > now() - interval '7 days'
     order by a.created_at desc limit 30) x
$$;

create or replace function public.shop_product_asks() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) from (
    select a.id, a.body, a.created_at, a.expires_at,
           (select jsonb_build_object('available', r.available, 'price', r.price, 'note', r.note)
              from product_ask_replies r where r.ask_id = a.id and r.commerce_id = auth.uid()) as my_reply
      from product_asks a
      join professional_profiles p on p.user_id = auth.uid() and p.account_kind = 'commerce'
     where a.expires_at > now() and a.client_id <> auth.uid() and a.governorate_id = p.governorate_id
       and (a.delegation_id is null or a.delegation_id = p.delegation_id)
     order by a.created_at desc limit 50) x
$$;

-- ======================================================= 7. TRUST : documents qui expirent + photo dans les avis
alter table public.professional_documents add column if not exists expires_at date;
alter table public.professional_documents add column if not exists expiry_notified_at timestamptz;

create or replace function public.set_document_expiry(p_doc uuid, p_date date) returns void
language plpgsql security definer set search_path = public as $$
begin
  update professional_documents set expires_at = p_date, expiry_notified_at = null
   where id = p_doc and user_id = auth.uid();
  if not found then raise exception 'Document introuvable.'; end if;
end $$;

create or replace function public.document_expiry_reminders() returns void
language plpgsql security definer set search_path = public as $$
declare d record;
begin
  for d in update professional_documents set expiry_notified_at = now()
            where expires_at is not null and expires_at <= public.tn_today() + 30 and expiry_notified_at is null
            returning * loop
    perform public.notify(d.user_id, 'document_expiring',
      jsonb_build_object('doc_id', d.id, 'type', d.type_code, 'expires_at', d.expires_at));
  end loop;
end $$;

alter table public.reviews add column if not exists photo_path text;
alter table public.commerce_reviews add column if not exists photo_path text;

create or replace function public.set_review_photo(p_kind text, p_review uuid, p_path text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_path is not null and p_path not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  if p_kind = 'shop' then
    update commerce_reviews set photo_path = p_path
     where id = p_review and client_id = auth.uid() and created_at > now() - interval '7 days';
  else
    update reviews set photo_path = p_path
     where id = p_review and client_id = auth.uid() and created_at > now() - interval '7 days';
  end if;
  if not found then raise exception 'Avis introuvable.'; end if;
end $$;

-- Photos des avis : dossier « <client>/reviews/ » dans pro-portfolio (public, comme les photos des pros)
drop policy if exists "photos avis: envoi par le client" on storage.objects;
create policy "photos avis: envoi par le client" on storage.objects for insert to authenticated
  with check (bucket_id = 'pro-portfolio' and (storage.foldername(name))[1] = auth.uid()::text
              and (storage.foldername(name))[2] = 'reviews');

-- ======================================================= 8. PROFIL : centres d'intérêt + confidentialité
create table if not exists public.client_interests (
  user_id uuid not null references public.profiles(id) on delete cascade,
  category_id uuid not null references public.categories(id) on delete cascade,
  primary key (user_id, category_id)
);
alter table public.client_interests enable row level security;
drop policy if exists "interests: moi" on public.client_interests;
create policy "interests: moi" on public.client_interests for select to authenticated using (user_id = auth.uid());

create or replace function public.set_my_interests(p_categories uuid[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if coalesce(array_length(p_categories, 1), 0) > 15 then raise exception 'Maximum 15 centres d''intérêt.'; end if;
  delete from client_interests where user_id = auth.uid();
  insert into client_interests (user_id, category_id)
  select auth.uid(), c.id from categories c where c.id = any(coalesce(p_categories, '{}'));
end $$;

alter table public.profiles add column if not exists privacy_hide_name boolean not null default false;
alter table public.profiles add column if not exists privacy_no_campaigns boolean not null default false;

create or replace function public.set_my_privacy(p_hide_name boolean, p_no_campaigns boolean) returns void
language sql security definer set search_path = public as $$
  update profiles set privacy_hide_name = coalesce(p_hide_name, false), privacy_no_campaigns = coalesce(p_no_campaigns, false)
   where id = auth.uid()
$$;

-- Les commentaires Live respectent « cacher mon nom »
create or replace function public.live_comments(p_post uuid)
returns table (id uuid, user_id uuid, author_name text, body text, created_at timestamptz, mine boolean, can_delete boolean)
language sql stable security definer set search_path = public as $$
  select m.id, m.user_id,
         coalesce(pp.business_name,
                  case when pr.privacy_hide_name then null
                       else nullif(btrim(coalesce(pr.first_name, '') || ' ' || left(coalesce(pr.last_name, ''), 1)), '') end,
                  'Client'),
         m.body, m.created_at, m.user_id = auth.uid(),
         m.user_id = auth.uid() or c.author_id = auth.uid()
    from post_comments m
    join community_posts c on c.id = m.post_id
    join profiles pr on pr.id = m.user_id
    left join professional_profiles pp on pp.user_id = m.user_id
   where m.post_id = p_post and m.status = 'visible' and c.status = 'approved' and auth.uid() is not null
   order by m.created_at
   limit 300
$$;

-- Les campagnes admin respectent « pas de campagnes »
do $$
declare d text;
begin
  select pg_get_functiondef('public.admin_send_campaign(text,text,text,smallint)'::regprocedure) into d;
  if position('privacy_no_campaigns' in d) = 0 then
    d := replace(d, 'where pr.is_active and pr.deleted_at is null', 'where pr.is_active and pr.deleted_at is null and not pr.privacy_no_campaigns');
    execute d;
  end if;
end $$;

-- ======================================================= 9. DAILY v2 (produits du jour, offres qui finissent aujourd'hui, pour vous)
create or replace function public.my_daily(p_governorate smallint default null, p_delegation integer default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare uid uuid := auth.uid(); gov smallint := p_governorate; del integer := p_delegation; res jsonb;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if gov is null then select governorate_id, delegation_id into gov, del from client_zones where user_id = uid; end if;
  select jsonb_build_object(
    'governorate_id', gov, 'delegation_id', del,
    'daily_products', coalesce((select jsonb_agg(x) from (
        select cp.id, cp.title, cp.price, cp.image_path, cp.commerce_id, p.business_name,
               public.product_flash_price(cp.id) as flash_price
          from commerce_products cp join professional_profiles p on p.user_id = cp.commerce_id
         where cp.daily_until >= public.tn_today() and cp.is_active and cp.deleted_at is null
           and public.pro_is_public(cp.commerce_id)
           and (gov is null or p.governorate_id = gov) and (del is null or p.delegation_id = del)
         order by exists (select 1 from client_interests ci join professional_categories pc on pc.category_id = ci.category_id
                           where ci.user_id = uid and pc.user_id = cp.commerce_id) desc, cp.updated_at desc
         limit 8) x), '[]'::jsonb),
    'flash', coalesce((select jsonb_agg(x) from (
        select f.id, f.owner_id, f.title, f.ends_at, f.flash_price, f.product_id, p.business_name,
               cp.title as product_title, cp.price as product_price, coalesce(f.image_path, cp.image_path) as image_path,
               case when f.quantity is null then null else greatest(f.quantity - f.sold, 0) end as left_count
          from flash_offers f join professional_profiles p on p.user_id = f.owner_id
          left join commerce_products cp on cp.id = f.product_id
         where f.ends_at > now() and (f.quantity is null or f.sold < f.quantity) and public.pro_is_public(f.owner_id)
           and (gov is null or p.governorate_id = gov) and (del is null or p.delegation_id = del)
         order by f.ends_at limit 6) x), '[]'::jsonb),
    'ending_today', coalesce((select jsonb_agg(x) from (
        select pm.id, pm.owner_id, pm.title, pm.image_path, p.business_name
          from promotions pm join professional_profiles p on p.user_id = pm.owner_id
         where pm.status = 'approved' and pm.ends_at = public.tn_today() and public.pro_is_public(pm.owner_id)
           and (gov is null or p.governorate_id = gov) and (del is null or p.delegation_id = del)
         limit 6) x), '[]'::jsonb),
    'promos', coalesce((select jsonb_agg(x) from (
        select pm.id, pm.owner_id, pm.title, pm.image_path, pm.ends_at, p.business_name
          from promotions pm join professional_profiles p on p.user_id = pm.owner_id
         where pm.status = 'approved' and pm.ends_at > public.tn_today() and public.pro_is_public(pm.owner_id)
           and (gov is null or p.governorate_id = gov) and (del is null or p.delegation_id = del)
         order by exists (select 1 from client_interests ci join professional_categories pc on pc.category_id = ci.category_id
                           where ci.user_id = uid and pc.user_id = pm.owner_id) desc, pm.created_at desc
         limit 6) x), '[]'::jsonb),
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

-- ======================================================= 10. ADMIN : clients actifs + points
create table if not exists public.user_activity_days (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  primary key (user_id, day)
);
alter table public.user_activity_days enable row level security;

create or replace function public.touch_activity() returns void
language sql security definer set search_path = public as $$
  insert into user_activity_days (user_id, day) select auth.uid(), public.tn_today() where auth.uid() is not null
  on conflict do nothing
$$;

create or replace function public.admin_activity(p_days integer default 30) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d integer := least(greatest(coalesce(p_days, 30), 7), 180);
begin
  perform public.admin_begin('dashboard', false);
  return jsonb_build_object(
    'dau', (select count(*) from user_activity_days where day = public.tn_today()),
    'wau', (select count(distinct user_id) from user_activity_days where day > public.tn_today() - 7),
    'mau', (select count(distinct user_id) from user_activity_days where day > public.tn_today() - 30),
    'series', (select jsonb_agg(jsonb_build_object('day', g.day,
                  'active', (select count(*) from user_activity_days a where a.day = g.day)) order by g.day)
                 from (select generate_series(public.tn_today() - (d - 1), public.tn_today(), interval '1 day')::date as day) g));
end $$;

create or replace function public.admin_loyalty_overview() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('dashboard', false);
  return jsonb_build_object(
    'points_outstanding', (select coalesce(sum(points), 0) from commerce_loyalty_accounts),
    'clients_with_points', (select count(*) from commerce_loyalty_accounts where points > 0),
    'redemptions_30d', (select count(*) from reward_redemptions where created_at > now() - interval '30 days'),
    'used_30d', (select count(*) from reward_redemptions where status = 'used' and used_at > now() - interval '30 days'),
    'shops', coalesce((select jsonb_agg(x) from (
        select p.business_name,
               (select coalesce(sum(a.points), 0) from commerce_loyalty_accounts a where a.commerce_id = p.user_id) as points,
               (select count(*) from commerce_rewards r where r.commerce_id = p.user_id and r.is_active) as rewards,
               (select count(*) from reward_redemptions x where x.commerce_id = p.user_id and x.status = 'used') as used
          from professional_profiles p
         where exists (select 1 from commerce_loyalty_accounts a where a.commerce_id = p.user_id)
         order by 2 desc limit 30) x), '[]'::jsonb));
end $$;

-- Langue anglaise pour les notifications
alter table public.profiles drop constraint if exists profiles_language_check;
alter table public.profiles add constraint profiles_language_check check (language in ('ar', 'fr', 'en'));

-- ======================================================= Tâches planifiées (si pg_cron est présent)
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname in ('houmti-loyalty', 'houmti-document-expiry');
    perform cron.schedule('houmti-loyalty', '30 3 * * *', 'select public.loyalty_housekeeping()');
    perform cron.schedule('houmti-document-expiry', '0 8 * * *', 'select public.document_expiry_reminders()');
  end if;
end $$;

-- ======================================================= Droits
do $$
declare f text;
begin
  foreach f in array array[
    'conversation_block_state(uuid,text)', 'toggle_block_conversation(uuid,text)', 'my_all_conversations()',
    'shop_rewards(uuid)', 'save_commerce_reward(uuid,text,integer,boolean)', 'delete_commerce_reward(uuid)',
    'redeem_reward(uuid)', 'my_redemptions()', 'shop_redemptions()', 'use_reward_code(text)', 'cancel_redemption(uuid)',
    'create_flash_offer(text,text,integer,uuid,numeric,integer,text)',
    'flash_offers_near(double precision,double precision,integer)', 'set_product_of_day(uuid,boolean)',
    'set_request_budget(uuid,numeric)', 'create_product_ask(text,smallint,integer)',
    'reply_product_ask(uuid,boolean,numeric,text)', 'my_product_asks()', 'shop_product_asks()',
    'set_document_expiry(uuid,date)', 'set_review_photo(text,uuid,text)', 'set_my_interests(uuid[])',
    'set_my_privacy(boolean,boolean)', 'live_comments(uuid)', 'my_daily(smallint,integer)', 'touch_activity()',
    'admin_activity(integer)', 'admin_loyalty_overview()']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach f in array array['is_blocked_between(uuid,uuid)', 'conversation_other(uuid,text)', 'loyalty_housekeeping()',
                           'document_expiry_reminders()']
  loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
