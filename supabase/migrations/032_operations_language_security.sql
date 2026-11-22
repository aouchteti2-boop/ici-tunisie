-- QR, employés/permissions, caisse, chauffeur, prévisions, personnalisation,
-- localisation/accessibilité, mode hors ligne et sécurité avancée.
-- À exécuter après 031_extended_houmti_platform.sql.
-- Aucun paiement en ligne n'est intégré.

-- QR commerce : lien public réutilisable, suivi des ouvertures et fidélité simple.
create table if not exists public.commerce_qr_codes (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  code text not null unique check(char_length(code) between 10 and 64),
  target text not null default 'catalog' check(target in ('catalog','product','loyalty','campaign')),
  product_id uuid references public.commerce_products(id) on delete set null,
  campaign_id uuid references public.commerce_marketing_campaigns(id) on delete set null,
  is_active boolean not null default true,
  scans integer not null default 0 check(scans>=0),
  created_at timestamptz not null default now()
);

create or replace function public.create_commerce_qr(p_target text,p_product uuid default null,p_campaign uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); qr public.commerce_qr_codes%rowtype;
begin
  if uid is null or not exists(select 1 from public.professional_profiles where user_id=uid and account_kind='commerce') then
    raise exception 'Réservé aux commerçants.';
  end if;
  if p_target not in('catalog','product','loyalty','campaign') then raise exception 'Cible QR invalide.'; end if;
  insert into public.commerce_qr_codes(commerce_id,code,target,product_id,campaign_id)
  values(uid,replace(gen_random_uuid()::text,'-',''),p_target,p_product,p_campaign)
  returning * into qr;
  return jsonb_build_object('id',qr.id,'code',qr.code,'target',qr.target);
end $$;

create or replace function public.scan_commerce_qr(p_code text)
returns uuid language plpgsql security definer set search_path=public as $$
declare qr public.commerce_qr_codes%rowtype;
begin
  select * into qr from public.commerce_qr_codes
   where code=p_code and is_active;
  if not found then raise exception 'QR invalide ou désactivé.'; end if;
  update public.commerce_qr_codes set scans=scans+1 where id=qr.id;
  return qr.commerce_id;
end $$;

-- Employés et permissions métier.
create table if not exists public.commerce_employees (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  profile_id uuid references public.profiles(id) on delete set null,
  name text not null,
  phone text,
  role text not null check(role in('manager','cashier','seller','driver','stock')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique(commerce_id,profile_id)
);

create table if not exists public.commerce_employee_permissions (
  employee_id uuid primary key references public.commerce_employees(id) on delete cascade,
  can_products boolean not null default false,
  can_orders boolean not null default false,
  can_pos boolean not null default false,
  can_stock boolean not null default false,
  can_delivery boolean not null default false,
  can_reports boolean not null default false,
  updated_at timestamptz not null default now()
);

create or replace function public.commerce_employee_can(p_commerce uuid,p_permission text)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(
    select 1 from public.commerce_employees e
    join public.commerce_employee_permissions p on p.employee_id=e.id
    where e.commerce_id=p_commerce and e.profile_id=auth.uid() and e.is_active
      and case p_permission
        when 'products' then p.can_products
        when 'orders' then p.can_orders
        when 'pos' then p.can_pos
        when 'stock' then p.can_stock
        when 'delivery' then p.can_delivery
        when 'reports' then p.can_reports
        else false end
  ) or exists(select 1 from public.professional_profiles pp
               where pp.user_id=p_commerce and pp.user_id=auth.uid() and pp.account_kind='commerce')
$$;

create or replace function public.save_commerce_employee(p_profile uuid,p_name text,p_phone text,p_role text)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); eid uuid;
begin
  if uid is null or not exists(select 1 from public.professional_profiles
    where user_id=uid and account_kind='commerce') then raise exception 'Réservé au commerçant.'; end if;
  if p_role not in('manager','cashier','seller','driver','stock') then raise exception 'Rôle invalide.'; end if;
  if char_length(trim(coalesce(p_name,''))) not between 2 and 120 then raise exception 'Nom invalide.'; end if;
  insert into public.commerce_employees(commerce_id,profile_id,name,phone,role)
  values(uid,p_profile,btrim(p_name),nullif(btrim(coalesce(p_phone,'')),''),p_role)
  on conflict(commerce_id,profile_id) do update set name=excluded.name,phone=excluded.phone,role=excluded.role,is_active=true
  returning id into eid;
  insert into public.commerce_employee_permissions(employee_id) values(eid)
  on conflict(employee_id) do nothing;
  return eid;
end $$;

-- Caisse / ventes comptoir : aucune intégration de paiement externe.
create table if not exists public.commerce_pos_sessions (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  branch_id uuid references public.commerce_branches(id) on delete set null,
  opened_by uuid not null references public.profiles(id),
  opened_at timestamptz not null default now(),
  closed_at timestamptz,
  opening_amount numeric(12,3) not null default 0 check(opening_amount>=0),
  closing_amount numeric(12,3) check(closing_amount>=0),
  status text not null default 'open' check(status in('open','closed')),
  notes text
);

create table if not exists public.commerce_pos_sales (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.commerce_pos_sessions(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  number text not null unique,
  customer_name text,
  items jsonb not null,
  subtotal numeric(12,3) not null check(subtotal>=0),
  discount numeric(12,3) not null default 0 check(discount>=0),
  total numeric(12,3) not null check(total>=0),
  method text not null check(method in('cash','transfer','manual')),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);
create index if not exists commerce_pos_sales_session_idx on public.commerce_pos_sales(session_id,created_at desc);

create or replace function public.open_commerce_pos(p_branch uuid,p_opening_amount numeric)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); cid uuid; sid uuid;
begin
  select user_id into cid from public.professional_profiles
   where user_id=uid and account_kind='commerce';
  if cid is null and uid is not null then
    select commerce_id into cid from public.commerce_employees
     where profile_id=uid and is_active limit 1;
  end if;
  if cid is null or not public.commerce_employee_can(cid,'pos') then
    raise exception 'Accès caisse refusé.';
  end if;
  if coalesce(p_opening_amount,-1)<0 then raise exception 'Montant invalide.'; end if;
  insert into public.commerce_pos_sessions(commerce_id,branch_id,opened_by,opening_amount)
  values(cid,p_branch,uid,p_opening_amount) returning id into sid;
  return sid;
end $$;

create or replace function public.close_commerce_pos(p_session uuid,p_closing_amount numeric,p_notes text default null)
returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); s public.commerce_pos_sessions%rowtype;
begin
  select * into s from public.commerce_pos_sessions where id=p_session for update;
  if not found or uid is null or not public.commerce_employee_can(s.commerce_id,'pos') then
    raise exception 'Caisse introuvable ou accès refusé.';
  end if;
  if s.status<> 'open' then raise exception 'Cette caisse est déjà clôturée.'; end if;
  if coalesce(p_closing_amount,-1)<0 then raise exception 'Montant invalide.'; end if;
  update public.commerce_pos_sessions
     set status='closed',closed_at=now(),closing_amount=p_closing_amount,
         notes=nullif(btrim(p_notes),'')
   where id=s.id;
end $$;

create or replace function public.create_commerce_pos_sale(
  p_session uuid,p_items jsonb,p_customer text,p_discount numeric,p_method text
) returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); s public.commerce_pos_sessions%rowtype;
  sale_id uuid; subtotal numeric:=0;
begin
  select * into s from public.commerce_pos_sessions where id=p_session for update;
  if not found or uid is null or s.status<> 'open'
     or not public.commerce_employee_can(s.commerce_id,'pos') then
    raise exception 'Caisse indisponible.';
  end if;
  if p_items is null or jsonb_typeof(p_items)<> 'array'
     or jsonb_array_length(p_items)<1 then raise exception 'Articles invalides.'; end if;
  if p_method not in('cash','transfer','manual') then raise exception 'Mode invalide.'; end if;
  if coalesce(p_discount,-1)<0 then raise exception 'Remise invalide.'; end if;
  select coalesce(sum((item->>'quantity')::numeric*(item->>'unit_price')::numeric),0)
    into subtotal
    from jsonb_array_elements(p_items) item;
  if coalesce(p_discount,0)>subtotal then raise exception 'Remise trop élevée.'; end if;
  insert into public.commerce_pos_sales
    (session_id,commerce_id,number,customer_name,items,subtotal,discount,total,method,created_by)
  values(s.id,s.commerce_id,
         'POS-'||to_char(now(),'YYYY')||'-'||lpad(nextval('public.commerce_order_number_seq')::text,8,'0'),
         nullif(btrim(p_customer),''),p_items,subtotal,p_discount,subtotal-p_discount,p_method,uid)
  returning id into sale_id;
  return sale_id;
end $$;

-- Mouvements d'inventaire et traçabilité.
create table if not exists public.commerce_inventory_movements (
  id bigint generated always as identity primary key,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  branch_id uuid references public.commerce_branches(id) on delete set null,
  product_id uuid not null references public.commerce_products(id) on delete cascade,
  variant_id uuid references public.commerce_product_variants(id) on delete cascade,
  quantity_delta integer not null,
  reason text not null check(reason in('sale','restock','adjustment','damage','return','transfer')),
  reference text,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);
create index if not exists commerce_inventory_movements_idx
  on public.commerce_inventory_movements(commerce_id,created_at desc);

create or replace function public.record_inventory_movement(
  p_branch uuid,p_product uuid,p_variant uuid,p_delta integer,p_reason text,p_reference text default null
) returns bigint language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); cid uuid; mid bigint;
begin
  select commerce_id into cid from public.commerce_products where id=p_product;
  if cid is null or uid is null or not public.commerce_employee_can(cid,'stock') then
    raise exception 'Accès stock refusé.';
  end if;
  if p_delta=0 or p_reason not in('sale','restock','adjustment','damage','return','transfer') then
    raise exception 'Mouvement invalide.';
  end if;
  if p_variant is null then
    update public.commerce_products set stock=greatest(0,stock+p_delta),updated_at=now() where id=p_product;
  else
    update public.commerce_product_variants set stock=greatest(0,stock+p_delta),updated_at=now()
     where id=p_variant and product_id=p_product;
  end if;
  insert into public.commerce_inventory_movements
    (commerce_id,branch_id,product_id,variant_id,quantity_delta,reason,reference,created_by)
  values(cid,p_branch,p_product,p_variant,p_delta,p_reason,nullif(btrim(p_reference),''),uid)
  returning id into mid;
  return mid;
end $$;

-- Profil chauffeur dédié : affectations et position en cours.
create table if not exists public.commerce_driver_assignments (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.commerce_drivers(id) on delete cascade,
  order_id uuid not null references public.commerce_orders(id) on delete cascade,
  status text not null default 'assigned' check(status in('assigned','accepted','picked_up','on_the_way','completed','cancelled')),
  assigned_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(order_id)
);

create or replace function public.assign_commerce_driver(p_order uuid,p_driver uuid)
returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); o public.commerce_orders%rowtype;
begin
  select * into o from public.commerce_orders where id=p_order;
  if not found or uid is null or (o.commerce_id<>uid and not public.commerce_employee_can(o.commerce_id,'delivery')) then
    raise exception 'Affectation refusée.';
  end if;
  if not exists(select 1 from public.commerce_drivers d where d.id=p_driver and d.commerce_id=o.commerce_id and d.is_active) then
    raise exception 'Livreur invalide.';
  end if;
  insert into public.commerce_driver_assignments(driver_id,order_id)
  values(p_driver,p_order)
  on conflict(order_id) do update set driver_id=excluded.driver_id,status='assigned',updated_at=now();
  update public.commerce_orders set driver_id=p_driver,updated_at=now() where id=p_order;
end $$;

create or replace function public.update_driver_assignment(p_assignment uuid,p_status text,p_lat double precision default null,p_lng double precision default null)
returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); a public.commerce_driver_assignments%rowtype;
begin
  select * into a from public.commerce_driver_assignments where id=p_assignment;
  if not found or uid is null then raise exception 'Affectation introuvable.'; end if;
  if not exists(select 1 from public.commerce_drivers d where d.id=a.driver_id and d.profile_id=uid and d.is_active) then
    raise exception 'Accès chauffeur refusé.';
  end if;
  if p_status not in('accepted','picked_up','on_the_way','completed','cancelled') then raise exception 'Statut invalide.'; end if;
  update public.commerce_driver_assignments set status=p_status,updated_at=now() where id=p_assignment;
  if p_status='completed' then
    perform public.complete_commerce_delivery(a.order_id,null);
  end if;
  if p_lat is not null and p_lng is not null then
    perform public.update_commerce_delivery_location(a.order_id,p_lat,p_lng);
  end if;
end $$;

-- Prévisions simples à partir des 90 derniers jours.
create or replace function public.commerce_demand_forecast(p_product uuid default null)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare uid uuid:=auth.uid(); cid uuid;
begin
  if p_product is not null then
    select commerce_id into cid from public.commerce_products where id=p_product;
  else
    cid:=uid;
  end if;
  if uid is null or cid<>uid then raise exception 'Accès refusé.'; end if;
  return coalesce((
    select jsonb_agg(x order by x.day_of_week)
    from (
      select extract(isodow from o.completed_at)::integer as day_of_week,
             round(avg((item->>'quantity')::numeric),2) as avg_quantity
      from public.commerce_orders o
      cross join lateral jsonb_array_elements(o.items) item
      where o.commerce_id=uid and o.status='completed'
        and o.completed_at>=now()-interval '90 days'
        and (p_product is null or item->>'product_id'=p_product::text)
      group by 1
    ) x
  ),'[]'::jsonb);
end $$;

-- Personnalisation locale et recommandations.
create table if not exists public.commerce_preferences (
  client_id uuid primary key references public.profiles(id) on delete cascade,
  preferred_categories jsonb not null default '[]'::jsonb,
  preferred_governorate smallint,
  preferred_delegation integer,
  font_scale numeric(3,2) not null default 1 check(font_scale between 0.8 and 1.6),
  high_contrast boolean not null default false,
  reduce_motion boolean not null default false,
  language text not null default 'fr' check(language in('fr','ar','en')),
  offline_enabled boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.commerce_preferences enable row level security;
drop policy if exists "preferences: propriétaire" on public.commerce_preferences;
create policy "preferences: propriétaire" on public.commerce_preferences
  for all to authenticated using(client_id=auth.uid()) with check(client_id=auth.uid());

create or replace function public.save_personal_preferences(
  p_categories jsonb,p_governorate smallint,p_delegation integer,
  p_font_scale numeric,p_high_contrast boolean,p_reduce_motion boolean,p_language text,p_offline boolean
) returns void language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if p_language not in('fr','ar','en') then raise exception 'Langue invalide.'; end if;
  if p_font_scale not between 0.8 and 1.6 then raise exception 'Échelle invalide.'; end if;
  insert into public.commerce_preferences
    (client_id,preferred_categories,preferred_governorate,preferred_delegation,
     font_scale,high_contrast,reduce_motion,language,offline_enabled,updated_at)
  values(uid,coalesce(p_categories,'[]'::jsonb),p_governorate,p_delegation,
         p_font_scale,p_high_contrast,p_reduce_motion,p_language,p_offline,now())
  on conflict(client_id) do update set
    preferred_categories=excluded.preferred_categories,
    preferred_governorate=excluded.preferred_governorate,
    preferred_delegation=excluded.preferred_delegation,
    font_scale=excluded.font_scale,high_contrast=excluded.high_contrast,
    reduce_motion=excluded.reduce_motion,language=excluded.language,
    offline_enabled=excluded.offline_enabled,updated_at=now();
end $$;

-- File hors ligne : les mutations sont envoyées une fois reconnecté.
create table if not exists public.offline_sync_queue (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles(id) on delete cascade,
  entity text not null,
  operation text not null check(operation in('create','update','delete')),
  payload jsonb not null,
  status text not null default 'pending' check(status in('pending','syncing','synced','failed')),
  error text,
  created_at timestamptz not null default now(),
  synced_at timestamptz
);
create index if not exists offline_sync_queue_client_idx on public.offline_sync_queue(client_id,created_at);
alter table public.offline_sync_queue enable row level security;
drop policy if exists "offline sync: propriétaire" on public.offline_sync_queue;
create policy "offline sync: propriétaire" on public.offline_sync_queue
  for all to authenticated using(client_id=auth.uid()) with check(client_id=auth.uid());

create or replace function public.enqueue_offline_action(p_entity text,p_operation text,p_payload jsonb)
returns uuid language plpgsql security definer set search_path=public as $$
declare uid uuid:=auth.uid(); qid uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if char_length(trim(coalesce(p_entity,''))) not between 1 and 80 then raise exception 'Entité invalide.'; end if;
  if p_operation not in('create','update','delete') or p_payload is null then raise exception 'Action invalide.'; end if;
  insert into public.offline_sync_queue(client_id,entity,operation,payload)
  values(uid,btrim(p_entity),p_operation,p_payload) returning id into qid;
  return qid;
end $$;

-- Sécurité renforcée : sessions, tentatives et comptes suspects.
create table if not exists public.security_login_events (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles(id) on delete set null,
  email_hash text,
  success boolean not null,
  ip_hash text,
  user_agent text,
  created_at timestamptz not null default now()
);
create index if not exists security_login_events_user_idx on public.security_login_events(user_id,created_at desc);

create table if not exists public.security_account_flags (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  flag text not null check(flag in('none','review','suspicious','blocked')),
  reason text,
  expires_at timestamptz,
  updated_at timestamptz not null default now()
);

create or replace function public.my_security_status()
returns jsonb language sql stable security definer set search_path=public as $$
  select jsonb_build_object(
    'failed_attempts',(
      select count(*)::integer from public.security_login_events
       where user_id=auth.uid() and success=false and created_at>=now()-interval '15 minutes'
    ),
    'active_flag',coalesce((
      select f.flag from public.security_account_flags f
       where f.user_id=auth.uid() and (f.expires_at is null or f.expires_at>now())
    ),'none')
  )
$$;

-- Révoquer et limiter les droits des nouvelles fonctions sensibles.
revoke execute on function public.create_commerce_qr(text,uuid,uuid) from public,anon;
grant execute on function public.create_commerce_qr(text,uuid,uuid) to authenticated;
revoke execute on function public.scan_commerce_qr(text) from public,anon;
grant execute on function public.scan_commerce_qr(text) to anon,authenticated;
revoke execute on function public.save_commerce_employee(uuid,text,text,text) from public,anon;
grant execute on function public.save_commerce_employee(uuid,text,text,text) to authenticated;
revoke execute on function public.record_inventory_movement(uuid,uuid,uuid,integer,text,text) from public,anon;
grant execute on function public.record_inventory_movement(uuid,uuid,uuid,integer,text,text) to authenticated;
revoke execute on function public.assign_commerce_driver(uuid,uuid) from public,anon;
grant execute on function public.assign_commerce_driver(uuid,uuid) to authenticated;
revoke execute on function public.update_driver_assignment(uuid,text,double precision,double precision) from public,anon;
grant execute on function public.update_driver_assignment(uuid,text,double precision,double precision) to authenticated;
revoke execute on function public.commerce_demand_forecast(uuid) from public,anon;
grant execute on function public.commerce_demand_forecast(uuid) to authenticated;
revoke execute on function public.save_personal_preferences(jsonb,smallint,integer,numeric,boolean,boolean,text,boolean) from public,anon;
grant execute on function public.save_personal_preferences(jsonb,smallint,integer,numeric,boolean,boolean,text,boolean) to authenticated;
revoke execute on function public.enqueue_offline_action(text,text,jsonb) from public,anon;
grant execute on function public.enqueue_offline_action(text,text,jsonb) to authenticated;
revoke execute on function public.open_commerce_pos(uuid,numeric) from public,anon;
grant execute on function public.open_commerce_pos(uuid,numeric) to authenticated;
revoke execute on function public.close_commerce_pos(uuid,numeric,text) from public,anon;
grant execute on function public.close_commerce_pos(uuid,numeric,text) to authenticated;
revoke execute on function public.create_commerce_pos_sale(uuid,jsonb,text,numeric,text) from public,anon;
grant execute on function public.create_commerce_pos_sale(uuid,jsonb,text,numeric,text) to authenticated;
revoke execute on function public.my_security_status() from public,anon;
grant execute on function public.my_security_status() to authenticated;
