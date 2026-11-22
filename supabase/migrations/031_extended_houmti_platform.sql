-- Vitrine, livreurs, chat commerce, abonnements commerce, précommandes,
-- retrait planifié, succursales, facturation avancée, marketing et conformité.
-- À exécuter après 030_loyalty_delivery_reports.sql.
-- Aucun paiement en ligne ou prestataire bancaire n'est intégré.

-- Chat lié directement à une commande commerce.
create table if not exists public.commerce_conversations (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  order_id uuid references public.commerce_orders(id) on delete set null,
  last_message_at timestamptz,
  created_at timestamptz not null default now(),
  unique (commerce_id, client_id, order_id)
);
create table if not exists public.commerce_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.commerce_conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text check (body is null or char_length(body) between 1 and 2000),
  attachment_path text,
  created_at timestamptz not null default now(),
  check (coalesce(trim(body), '') <> '' or attachment_path is not null)
);
create index if not exists commerce_messages_conversation_idx
  on public.commerce_messages(conversation_id, created_at desc);
alter table public.commerce_conversations enable row level security;
alter table public.commerce_messages enable row level security;

create or replace function public.commerce_conversation_member(p_conversation uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists (
    select 1 from public.commerce_conversations
     where id=p_conversation and (commerce_id=auth.uid() or client_id=auth.uid())
  )
$$;

drop policy if exists "chat commerce: lecture conversation" on public.commerce_conversations;
create policy "chat commerce: lecture conversation" on public.commerce_conversations
  for select to authenticated using (commerce_id=auth.uid() or client_id=auth.uid());
drop policy if exists "chat commerce: lecture messages" on public.commerce_messages;
create policy "chat commerce: lecture messages" on public.commerce_messages
  for select to authenticated using (public.commerce_conversation_member(conversation_id));

create or replace function public.open_commerce_conversation(p_commerce uuid, p_order uuid default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); cid uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if p_order is not null and not exists (
    select 1 from public.commerce_orders
     where id=p_order and (client_id=uid or commerce_id=uid) and commerce_id=p_commerce
  ) then raise exception 'Commande introuvable.'; end if;
  select id into cid from public.commerce_conversations
   where commerce_id=p_commerce and client_id=uid
     and (p_order is null and order_id is null or order_id=p_order);
  if cid is null then
    insert into public.commerce_conversations(commerce_id,client_id,order_id)
    values(p_commerce,uid,p_order) returning id into cid;
  end if;
  return cid;
end $$;

create or replace function public.send_commerce_message(p_conversation uuid,p_body text,p_attachment text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); c public.commerce_conversations%rowtype; mid uuid;
begin
  select * into c from public.commerce_conversations where id=p_conversation;
  if not found or uid is null or (c.commerce_id<>uid and c.client_id<>uid) then
    raise exception 'Conversation introuvable.';
  end if;
  if char_length(trim(coalesce(p_body,'')))=0 and nullif(trim(coalesce(p_attachment,'')),'' ) is null then
    raise exception 'Message vide.';
  end if;
  insert into public.commerce_messages(conversation_id,sender_id,body,attachment_path)
  values(p_conversation,uid,nullif(trim(p_body),''),nullif(trim(p_attachment),''))
  returning id into mid;
  update public.commerce_conversations set last_message_at=now() where id=p_conversation;
  perform public.notify(case when uid=c.client_id then c.commerce_id else c.client_id end,
    'commerce_message',jsonb_build_object('conversation_id',p_conversation,'order_id',c.order_id));
  return mid;
end $$;

-- Histoires temporaires de la boutique.
create table if not exists public.commerce_stories (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  title text check (char_length(title)<=80),
  image_path text,
  product_id uuid references public.commerce_products(id) on delete set null,
  is_active boolean not null default true,
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null default (now()+interval '24 hours'),
  created_at timestamptz not null default now(),
  check (ends_at>starts_at),
  check (coalesce(title,'')<>'' or image_path is not null)
);
alter table public.commerce_stories enable row level security;
drop policy if exists "stories: lecture publique" on public.commerce_stories;
create policy "stories: lecture publique" on public.commerce_stories
  for select to anon,authenticated using (is_active and starts_at<=now() and ends_at>now()
    and public.pro_is_public_commerce(commerce_id));

-- Livreurs : identité minimale, position mise à jour, preuves de livraison.
create table if not exists public.commerce_drivers (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  profile_id uuid references public.profiles(id) on delete set null,
  full_name text not null check (char_length(trim(full_name)) between 2 and 120),
  phone text not null check (char_length(trim(phone)) between 8 and 30),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (commerce_id,phone)
);
alter table public.commerce_orders
  add column if not exists driver_id uuid references public.commerce_drivers(id),
  add column if not exists delivery_lat double precision,
  add column if not exists delivery_lng double precision,
  add column if not exists delivery_location_updated_at timestamptz,
  add column if not exists delivery_proof_path text,
  add column if not exists delivery_completed_at timestamptz;

create or replace function public.update_commerce_delivery_location(
  p_order uuid,p_lat double precision,p_lng double precision
) returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); o public.commerce_orders%rowtype;
begin
  select * into o from public.commerce_orders where id=p_order for update;
  if not found or uid is null then raise exception 'Commande introuvable.'; end if;
  if o.commerce_id<>uid and not exists (
    select 1 from public.commerce_drivers d
     where d.id=o.driver_id and d.profile_id=uid and d.is_active
  ) then raise exception 'Accès livreur refusé.'; end if;
  if p_lat is null or p_lng is null or p_lat not between -90 and 90 or p_lng not between -180 and 180 then
    raise exception 'Position invalide.';
  end if;
  update public.commerce_orders
     set delivery_lat=p_lat,delivery_lng=p_lng,
         delivery_location_updated_at=now(),updated_at=now()
   where id=o.id;
end $$;

create or replace function public.complete_commerce_delivery(p_order uuid,p_proof text)
returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); o public.commerce_orders%rowtype;
begin
  select * into o from public.commerce_orders where id=p_order for update;
  if not found or uid is null then raise exception 'Commande introuvable.'; end if;
  if o.commerce_id<>uid and not exists (
    select 1 from public.commerce_drivers d where d.id=o.driver_id and d.profile_id=uid and d.is_active
  ) then raise exception 'Accès livreur refusé.'; end if;
  update public.commerce_orders
     set status='completed',delivery_proof_path=nullif(trim(p_proof),''),
         delivery_completed_at=now(),completed_at=now(),updated_at=now()
   where id=o.id;
end $$;

-- Abonnements dédiés aux fonctionnalités commerçant.
create table if not exists public.commerce_subscription_plans (
  code text primary key,
  name_fr text not null,
  name_ar text not null,
  price_monthly numeric(12,3) not null check(price_monthly>=0),
  max_products integer not null check(max_products>0),
  max_stories integer not null check(max_stories>=0),
  featured boolean not null default false,
  commission_percent numeric(5,2) not null default 0 check(commission_percent between 0 and 100),
  is_active boolean not null default true
);
create table if not exists public.commerce_subscriptions (
  commerce_id uuid primary key references public.professional_profiles(user_id) on delete cascade,
  plan_code text not null references public.commerce_subscription_plans(code),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'active' check(status in('active','expired','cancelled')),
  updated_at timestamptz not null default now()
);
insert into public.commerce_subscription_plans(code,name_fr,name_ar,price_monthly,max_products,max_stories,featured,commission_percent)
values
 ('starter','Starter','ابتدائي',0,50,3,false,0),
 ('pro','Pro','احترافي',25,500,20,true,0),
 ('premium','Premium','مميز',60,5000,100,true,0)
on conflict(code) do nothing;

-- Précommandes et réapprovisionnements.
create table if not exists public.commerce_preorders (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  product_id uuid not null references public.commerce_products(id) on delete cascade,
  variant_id uuid references public.commerce_product_variants(id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  quantity integer not null check(quantity between 1 and 100000),
  status text not null default 'waiting' check(status in('waiting','available','cancelled','converted')),
  created_at timestamptz not null default now()
);
alter table public.commerce_preorders enable row level security;
drop policy if exists "precommandes: parties" on public.commerce_preorders;
create policy "precommandes: parties" on public.commerce_preorders
  for select to authenticated using (client_id=auth.uid() or commerce_id=auth.uid());

create or replace function public.create_commerce_preorder(p_product uuid,p_variant uuid,p_quantity integer)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); pid uuid; vid uuid; po uuid;
begin
  select commerce_id into pid from public.commerce_products where id=p_product and is_active;
  if pid is null or uid is null then raise exception 'Produit introuvable.'; end if;
  if p_variant is not null and not exists (
    select 1 from public.commerce_product_variants v
     where v.id=p_variant and v.product_id=p_product and v.is_active
  ) then raise exception 'Variante invalide.'; end if;
  if p_quantity not between 1 and 100000 then raise exception 'Quantité invalide.'; end if;
  insert into public.commerce_preorders(commerce_id,product_id,variant_id,client_id,quantity)
  values(pid,p_product,p_variant,uid,p_quantity) returning id into po;
  return po;
end $$;

-- Créneaux de retrait.
create table if not exists public.commerce_pickup_slots (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  starts_at timestamptz not null,
  capacity integer not null check(capacity between 1 and 1000),
  booked integer not null default 0 check(booked between 0 and capacity)
);
alter table public.commerce_orders add column if not exists pickup_slot_id uuid references public.commerce_pickup_slots(id);

-- Succursales et stock propre à chaque point de vente.
create table if not exists public.commerce_branches (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  name text not null check(char_length(trim(name)) between 1 and 120),
  phone text,
  address text,
  governorate_id smallint,
  delegation_id integer,
  latitude double precision,
  longitude double precision,
  is_active boolean not null default true
);
create table if not exists public.commerce_branch_stock (
  id uuid primary key default gen_random_uuid(),
  branch_id uuid references public.commerce_branches(id) on delete cascade,
  product_id uuid references public.commerce_products(id) on delete cascade,
  variant_id uuid references public.commerce_product_variants(id) on delete cascade,
  stock integer not null default 0 check(stock>=0)
);
create unique index if not exists commerce_branch_stock_unique
  on public.commerce_branch_stock(branch_id,product_id,coalesce(variant_id,'00000000-0000-0000-0000-000000000000'));
alter table public.commerce_orders add column if not exists branch_id uuid references public.commerce_branches(id);

-- Facturation fiscale avancée : données déclaratives, TVA, tampons et exports comptables.
create table if not exists public.commerce_fiscal_settings (
  commerce_id uuid primary key references public.professional_profiles(user_id) on delete cascade,
  legal_name text,
  tax_id text,
  vat_number text,
  fiscal_stamp numeric(12,3) not null default 0 check(fiscal_stamp>=0),
  vat_percent numeric(5,2) not null default 0 check(vat_percent between 0 and 100),
  legal_footer text,
  updated_at timestamptz not null default now()
);
alter table public.commerce_invoices
  add column if not exists subtotal_before_tax numeric(12,3),
  add column if not exists vat_amount numeric(12,3),
  add column if not exists fiscal_stamp numeric(12,3),
  add column if not exists branch_id uuid references public.commerce_branches(id);

-- Campagnes marketing hors paiement.
create table if not exists public.commerce_marketing_campaigns (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  title text not null check(char_length(trim(title)) between 2 and 120),
  body text not null check(char_length(trim(body)) between 3 and 1000),
  channel text not null check(channel in('push','in_app','sms')),
  audience text not null default 'all' check(audience in('all','loyalty','inactive')),
  status text not null default 'draft' check(status in('draft','scheduled','sent','cancelled')),
  scheduled_at timestamptz,
  sent_at timestamptz,
  created_at timestamptz not null default now()
);

-- Vérifications d'identité et demandes de droits des données.
create table if not exists public.identity_verifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  status text not null default 'pending' check(status in('pending','verified','rejected')),
  document_path text,
  note text,
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists public.privacy_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check(kind in('export','delete')),
  status text not null default 'pending' check(status in('pending','processing','completed','rejected')),
  created_at timestamptz not null default now(),
  completed_at timestamptz
);
alter table public.identity_verifications enable row level security;
alter table public.privacy_requests enable row level security;
drop policy if exists "identité: lecture propriétaire" on public.identity_verifications;
create policy "identité: lecture propriétaire" on public.identity_verifications
  for select to authenticated using (user_id=auth.uid());
drop policy if exists "confidentialité: lecture propriétaire" on public.privacy_requests;
create policy "confidentialité: lecture propriétaire" on public.privacy_requests
  for select to authenticated using (user_id=auth.uid());

create or replace function public.request_privacy_action(p_kind text)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); rid uuid;
begin
  if uid is null or p_kind not in('export','delete') then raise exception 'Demande invalide.'; end if;
  insert into public.privacy_requests(user_id,kind) values(uid,p_kind) returning id into rid;
  perform public.notify(uid,'privacy_request',jsonb_build_object('request_id',rid,'kind',p_kind));
  return rid;
end $$;

create or replace function public.save_commerce_story(
  p_title text,
  p_image text,
  p_product uuid,
  p_hours integer
) returns uuid
language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); sid uuid;
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id=uid and account_kind='commerce' and status='approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if char_length(trim(coalesce(p_title,'')))>80
     or (nullif(trim(coalesce(p_image,'')),'' ) is null and p_title is null)
     or p_hours not between 1 and 168 then raise exception 'Story invalide.'; end if;
  if p_product is not null and not exists (
    select 1 from public.commerce_products where id=p_product and commerce_id=uid
  ) then raise exception 'Produit introuvable.'; end if;
  insert into public.commerce_stories(commerce_id,title,image_path,product_id,ends_at)
  values(uid,nullif(trim(p_title),''),nullif(trim(p_image),''),p_product,now()+make_interval(hours=>p_hours))
  returning id into sid;
  return sid;
end $$;

create or replace function public.save_commerce_driver(p_name text,p_phone text)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); did uuid;
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id=uid and account_kind='commerce' and status='approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if char_length(trim(coalesce(p_name,''))) not between 2 and 120
     or char_length(trim(coalesce(p_phone,''))) not between 8 and 30
  then raise exception 'Identité du livreur invalide.'; end if;
  insert into public.commerce_drivers(commerce_id,full_name,phone)
  values(uid,btrim(p_name),btrim(p_phone))
  on conflict(commerce_id,phone) do update set full_name=excluded.full_name,is_active=true
  returning id into did;
  return did;
end $$;

create or replace function public.save_commerce_fiscal_settings(
  p_legal_name text,p_tax_id text,p_vat_number text,
  p_fiscal_stamp numeric,p_vat_percent numeric,p_footer text
) returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid();
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id=uid and account_kind='commerce' and status='approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if coalesce(p_fiscal_stamp,-1)<0 or coalesce(p_vat_percent,-1) not between 0 and 100 then
    raise exception 'Paramètres fiscaux invalides.';
  end if;
  insert into public.commerce_fiscal_settings
    (commerce_id,legal_name,tax_id,vat_number,fiscal_stamp,vat_percent,legal_footer,updated_at)
  values(uid,nullif(btrim(p_legal_name),''),nullif(btrim(p_tax_id),''),
         nullif(btrim(p_vat_number),''),coalesce(p_fiscal_stamp,0),
         coalesce(p_vat_percent,0),nullif(btrim(p_footer),''),now())
  on conflict(commerce_id) do update
    set legal_name=excluded.legal_name,tax_id=excluded.tax_id,
        vat_number=excluded.vat_number,fiscal_stamp=excluded.fiscal_stamp,
        vat_percent=excluded.vat_percent,legal_footer=excluded.legal_footer,updated_at=now();
end $$;

create or replace function public.create_commerce_pickup_slot(p_starts_at timestamptz,p_capacity integer)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); sid uuid;
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id=uid and account_kind='commerce' and status='approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if p_starts_at is null or p_starts_at<=now()+interval '1 hour'
     or p_capacity not between 1 and 1000 then raise exception 'Créneau invalide.'; end if;
  insert into public.commerce_pickup_slots(commerce_id,starts_at,capacity)
  values(uid,p_starts_at,p_capacity) returning id into sid;
  return sid;
end $$;

create or replace function public.create_commerce_branch(
  p_name text,p_phone text,p_address text,p_governorate smallint,
  p_delegation integer,p_lat double precision,p_lng double precision
) returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); bid uuid;
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id=uid and account_kind='commerce' and status='approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if char_length(trim(coalesce(p_name,''))) not between 1 and 120
     or (p_lat is not null and p_lat not between -90 and 90)
     or (p_lng is not null and p_lng not between -180 and 180)
  then raise exception 'Succursale invalide.'; end if;
  insert into public.commerce_branches
    (commerce_id,name,phone,address,governorate_id,delegation_id,latitude,longitude)
  values(uid,btrim(p_name),nullif(btrim(p_phone),''),nullif(btrim(p_address),''),
         p_governorate,p_delegation,p_lat,p_lng)
  returning id into bid;
  return bid;
end $$;

create or replace function public.save_commerce_campaign(
  p_title text,p_body text,p_channel text,p_audience text,p_scheduled_at timestamptz
) returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); cid uuid;
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id=uid and account_kind='commerce' and status='approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if char_length(trim(coalesce(p_title,''))) not between 2 and 120
     or char_length(trim(coalesce(p_body,''))) not between 3 and 1000
     or p_channel not in('push','in_app','sms')
     or p_audience not in('all','loyalty','inactive')
  then raise exception 'Campagne invalide.'; end if;
  if p_scheduled_at is not null and p_scheduled_at<=now() then
    raise exception 'La date doit être future.';
  end if;
  insert into public.commerce_marketing_campaigns
    (commerce_id,title,body,channel,audience,status,scheduled_at)
  values(uid,btrim(p_title),btrim(p_body),p_channel,p_audience,
         case when p_scheduled_at is null then 'draft' else 'scheduled' end,p_scheduled_at)
  returning id into cid;
  return cid;
end $$;

create or replace function public.request_identity_verification(p_document text)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); vid uuid;
begin
  if uid is null or char_length(trim(coalesce(p_document,'')))<3 then
    raise exception 'Document requis.';
  end if;
  insert into public.identity_verifications(user_id,document_path,status)
  values(uid,p_document,'pending')
  on conflict(user_id) do update set document_path=excluded.document_path,status='pending',
    reviewed_by=null,reviewed_at=null,created_at=now()
  returning id into vid;
  return vid;
end $$;

create or replace function public.my_commerce_messages(p_conversation uuid)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare uid uuid:=auth.uid(); result jsonb;
begin
  if uid is null or not public.commerce_conversation_member(p_conversation) then
    raise exception 'Conversation introuvable.';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',m.id,'sender_id',m.sender_id,'body',m.body,
    'attachment_path',m.attachment_path,'created_at',m.created_at
  ) order by m.created_at asc),'[]'::jsonb)
    into result
    from public.commerce_messages m
   where m.conversation_id=p_conversation;
  return result;
end $$;

revoke execute on function public.open_commerce_conversation(uuid,uuid) from public,anon;
grant execute on function public.open_commerce_conversation(uuid,uuid) to authenticated;
revoke execute on function public.send_commerce_message(uuid,text,text) from public,anon;
grant execute on function public.send_commerce_message(uuid,text,text) to authenticated;
revoke execute on function public.update_commerce_delivery_location(uuid,double precision,double precision) from public,anon;
grant execute on function public.update_commerce_delivery_location(uuid,double precision,double precision) to authenticated;
revoke execute on function public.complete_commerce_delivery(uuid,text) from public,anon;
grant execute on function public.complete_commerce_delivery(uuid,text) to authenticated;
revoke execute on function public.create_commerce_preorder(uuid,uuid,integer) from public,anon;
grant execute on function public.create_commerce_preorder(uuid,uuid,integer) to authenticated;
revoke execute on function public.request_privacy_action(text) from public,anon;
grant execute on function public.request_privacy_action(text) to authenticated;
revoke execute on function public.save_commerce_story(text,text,uuid,integer) from public,anon;
grant execute on function public.save_commerce_story(text,text,uuid,integer) to authenticated;
revoke execute on function public.save_commerce_driver(text,text) from public,anon;
grant execute on function public.save_commerce_driver(text,text) to authenticated;
revoke execute on function public.save_commerce_fiscal_settings(text,text,text,numeric,numeric,text) from public,anon;
grant execute on function public.save_commerce_fiscal_settings(text,text,text,numeric,numeric,text) to authenticated;
revoke execute on function public.create_commerce_pickup_slot(timestamptz,integer) from public,anon;
grant execute on function public.create_commerce_pickup_slot(timestamptz,integer) to authenticated;
revoke execute on function public.create_commerce_branch(text,text,text,smallint,integer,double precision,double precision) from public,anon;
grant execute on function public.create_commerce_branch(text,text,text,smallint,integer,double precision,double precision) to authenticated;
revoke execute on function public.save_commerce_campaign(text,text,text,text,timestamptz) from public,anon;
grant execute on function public.save_commerce_campaign(text,text,text,text,timestamptz) to authenticated;
revoke execute on function public.request_identity_verification(text) from public,anon;
grant execute on function public.request_identity_verification(text) to authenticated;
revoke execute on function public.my_commerce_messages(uuid) from public,anon;
grant execute on function public.my_commerce_messages(uuid) to authenticated;
