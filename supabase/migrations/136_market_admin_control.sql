-- LENA : centre de contrôle admin. À traiter, recherche globale, actions sur les commandes,
-- modération des produits, blocage des clients, livreurs, annonces, historique des actions admin.

-- ================================================================ Historique des actions admin
create table if not exists mk.admin_log (
  id bigserial primary key,
  admin_id uuid references auth.users(id),
  action text not null,
  target text, target_id text, note text,
  at timestamptz not null default now()
);
alter table mk.admin_log enable row level security;
create or replace function mk.alog(p_action text, p_target text, p_id text, p_note text) returns void language sql security definer set search_path = mk, public as $$
  insert into mk.admin_log (admin_id, action, target, target_id, note) values (auth.uid(), p_action, p_target, p_id, left(p_note, 500))
$$;
revoke all on function mk.alog(text, text, text, text) from public, anon, authenticated;

create or replace function public.mk_admin_log(p_limit int default 100) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'action', l.action, 'target', l.target, 'target_id', l.target_id, 'note', l.note, 'at', l.at,
      'admin', (select email from auth.users u where u.id = l.admin_id)) order by l.id desc), '[]')
    from (select * from mk.admin_log order by id desc limit least(coalesce(p_limit, 100), 500)) l);
end $$;

-- ================================================================ À traiter (boîte de réception de l'admin)
create or replace function public.mk_admin_inbox() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'merchants', (select count(*) from mk.merchants where status in ('pending', 'under_review')),
    'companies', (select count(*) from mk.companies where status in ('pending', 'under_review')),
    'requests', (select count(*) from mk.product_requests where status in ('open', 'confirmed', 'on_the_way')),
    'disputes', (select count(*) from mk.disputes where status = 'open'),
    'appeals', (select count(*) from mk.refusals where status = 'appealed'),
    'reports', (select count(*) from mk.reports where status = 'open'),
    'subscriptions', (select count(*) from mk.subscription_requests where status = 'pending'),
    'stuck_merchant', (select count(*) from mk.orders where status = 'pending_merchant' and created_at < now() - interval '24 hours'),
    'stuck_assign', (select count(*) from mk.orders where status = 'awaiting_assignment' and updated_at < now() - interval '24 hours'),
    'stuck_delivery', (select count(*) from mk.orders where status in ('assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery') and updated_at < now() - interval '72 hours'),
    'today_orders', (select count(*) from mk.orders where created_at::date = current_date),
    'today_sales', (select coalesce(sum(subtotal - coalesce(discount, 0)), 0) from mk.orders where created_at::date = current_date and status not in ('rejected', 'cancelled')),
    'blocked', (select count(*) from mk.accounts where blocked_at is not null));
end $$;

-- ================================================================ Recherche globale
create or replace function public.mk_admin_search(p_q text) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare q text := btrim(coalesce(p_q, '')); d text := regexp_replace(coalesce(p_q, ''), '\D', '', 'g');
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(q) < 2 then return '{}'::jsonb; end if;
  return jsonb_build_object(
    'orders', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'customer', o.customer_name, 'total', o.total)), '[]') from
      (select * from mk.orders where number ilike '%' || q || '%' or customer_name ilike '%' || q || '%' or (char_length(d) >= 4 and phone8 like '%' || d || '%') order by created_at desc limit 8) o),
    'merchants', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'phone', m.phone)), '[]') from
      (select * from mk.merchants where name ilike '%' || q || '%' or (char_length(d) >= 4 and phone like '%' || d || '%') limit 6) m),
    'customers', (select coalesce(jsonb_agg(jsonb_build_object('user_id', a.user_id, 'name', a.full_name, 'phone', a.phone, 'blocked', a.blocked_at is not null)), '[]') from
      (select * from mk.accounts where full_name ilike '%' || q || '%' or (char_length(d) >= 4 and phone8 like '%' || d || '%') limit 6) a),
    'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'active', p.active, 'hidden', p.admin_hidden,
        'merchant', (select name from mk.merchants where id = p.merchant_id))), '[]') from
      (select * from mk.products where name ilike '%' || q || '%' limit 6) p),
    'companies', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'status', c.status)), '[]') from
      (select * from mk.companies where name ilike '%' || q || '%' limit 4) c));
end $$;

-- ================================================================ Actions sur une commande
create or replace function public.mk_admin_order_action(p_id uuid, p_action text, p_status text, p_company uuid, p_note text)
returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; c mk.companies;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison (elle est gardée dans l''historique).'; end if;
  select * into o from mk.orders where id = p_id for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if p_action = 'cancel' then
    if o.status in ('delivered', 'returned', 'cancelled', 'rejected') then raise exception 'Commande déjà terminée.'; end if;
    update mk.orders set status = 'cancelled', reason = 'admin', updated_at = now() where id = p_id;
    perform mk.event(p_id, 'cancelled', 'admin', p_note);
  elsif p_action = 'status' then
    if p_status not in ('pending_merchant', 'accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit',
                        'out_for_delivery', 'delivered', 'refused', 'failed', 'returning', 'returned', 'cancelled') then raise exception 'Statut invalide.'; end if;
    update mk.orders set status = p_status, updated_at = now() where id = p_id;
    perform mk.event(p_id, p_status, 'admin', p_note);
  elsif p_action = 'reassign' then
    select * into c from mk.companies where id = p_company and status = 'approved';
    if c.id is null then raise exception 'Choisissez une société approuvée.'; end if;
    update mk.orders set company_id = c.id, driver_id = null, status = 'assigned_company', updated_at = now() where id = p_id;
    perform mk.event(p_id, 'assigned_company', 'admin', c.name || ' · ' || p_note);
    perform mk.notify(c.owner_id, 'parcel_new', jsonb_build_object('order_id', p_id, 'number', o.number, 'governorate', o.governorate));
  else
    raise exception 'Action inconnue.';
  end if;
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', (select status from mk.orders where id = p_id)));
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status',
    jsonb_build_object('order_id', p_id, 'number', o.number, 'status', (select status from mk.orders where id = p_id)));
  perform mk.alog('order_' || p_action, 'order', o.number, coalesce(p_status, '') || ' ' || p_note);
end $$;

-- ================================================================ Produits : masquer / réafficher
alter table mk.products add column if not exists admin_hidden boolean not null default false;
create or replace function mk.trg_products_admin_hidden() returns trigger language plpgsql as $$
begin
  if new.admin_hidden then new.active := false; end if;
  return new;
end $$;
drop trigger if exists mk_products_admin_hidden on mk.products;
create trigger mk_products_admin_hidden before insert or update on mk.products for each row execute function mk.trg_products_admin_hidden();

create or replace function public.mk_admin_products(p_q text default null, p_hidden boolean default false) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'stock', p.stock, 'active', p.active,
      'hidden', p.admin_hidden, 'image', p.images[1], 'sold', p.sold, 'merchant', m.name, 'merchant_id', m.id,
      'reports', (select count(*) from mk.reports r where r.target_type = 'product' and r.target_id = p.id and r.status = 'open')) order by p.created_at desc), '[]')
    from (select * from mk.products where (p_q is null or name ilike '%' || p_q || '%') and (not p_hidden or admin_hidden) order by created_at desc limit 200) p
    join mk.merchants m on m.id = p.merchant_id);
end $$;

create or replace function public.mk_admin_product_hide(p_id uuid, p_hide boolean, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare p mk.products;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_hide and char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison pour le commerçant.'; end if;
  update mk.products set admin_hidden = p_hide, active = case when p_hide then false else active end, updated_at = now() where id = p_id returning * into p;
  if p.id is null then raise exception 'Produit introuvable.'; end if;
  perform mk.notify((select owner_id from mk.merchants where id = p.merchant_id), case when p_hide then 'product_hidden' else 'product_restored' end,
    jsonb_build_object('product_id', p.id, 'name', p.name, 'note', p_note));
  perform mk.alog(case when p_hide then 'product_hide' else 'product_restore' end, 'product', p.name, p_note);
end $$;

-- ================================================================ Clients : bloquer / débloquer
alter table mk.accounts add column if not exists blocked_at timestamptz;
alter table mk.accounts add column if not exists blocked_reason text;

create or replace function mk.trg_block_check() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if exists (select 1 from mk.accounts where user_id = new.client_id and blocked_at is not null) then
    raise exception 'Votre compte est suspendu. Contactez LENA.';
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_block_check on mk.orders;
create trigger mk_orders_block_check before insert on mk.orders for each row execute function mk.trg_block_check();
drop trigger if exists mk_requests_block_check on mk.product_requests;
create trigger mk_requests_block_check before insert on mk.product_requests for each row execute function mk.trg_block_check();

create or replace function public.mk_admin_customer_block(p_user uuid, p_block boolean, p_reason text) returns void language plpgsql security definer set search_path = mk, public as $$
declare a mk.accounts;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_block and char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  if p_user = auth.uid() then raise exception 'Vous ne pouvez pas bloquer votre propre compte.'; end if;
  update mk.accounts set blocked_at = case when p_block then now() end, blocked_reason = case when p_block then left(p_reason, 300) end, updated_at = now()
   where user_id = p_user returning * into a;
  if a.user_id is null then raise exception 'Client introuvable.'; end if;
  perform mk.alog(case when p_block then 'customer_block' else 'customer_unblock' end, 'customer', coalesce(a.full_name, '') || ' ' || coalesce(a.phone, ''), p_reason);
end $$;

create or replace function public.mk_admin_customers(p_q text default null) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('user_id', a.user_id, 'name', a.full_name, 'phone', a.phone, 'verified', a.phone_verified_at is not null,
      'blocked', a.blocked_at is not null, 'blocked_reason', a.blocked_reason,
      'email', (select email from auth.users u where u.id = a.user_id),
      'orders', (select count(*) from mk.orders o where o.client_id = a.user_id),
      'delivered', (select count(*) from mk.orders o where o.client_id = a.user_id and o.status = 'delivered'),
      'refused', (select count(*) from mk.orders o where o.client_id = a.user_id and o.status = 'refused'),
      'created_at', a.created_at) order by a.created_at desc), '[]')
    from (select * from mk.accounts a where p_q is null or a.full_name ilike '%' || p_q || '%'
            or a.phone8 like '%' || regexp_replace(p_q, '\D', '', 'g') || '%' order by created_at desc limit 300) a);
end $$;

-- ================================================================ Livreurs (toutes sociétés)
create or replace function public.mk_admin_drivers() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', cm.id, 'name', cm.name, 'phone', cm.phone, 'vehicle', cm.vehicle, 'active', cm.active,
      'company', c.name,
      'current', (select count(*) from mk.orders o where o.driver_id = cm.user_id and o.status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')),
      'delivered', (select count(*) from mk.orders o where o.driver_id = cm.user_id and o.status = 'delivered'),
      'failed', (select count(*) from mk.orders o where o.driver_id = cm.user_id and o.status in ('refused', 'failed'))) order by c.name, cm.name), '[]')
    from mk.company_members cm join mk.companies c on c.id = cm.company_id where cm.role = 'driver');
end $$;

create or replace function public.mk_admin_driver_toggle(p_member uuid, p_active boolean, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.company_members;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  update mk.company_members set active = p_active where id = p_member and role = 'driver' returning * into m;
  if m.id is null then raise exception 'Livreur introuvable.'; end if;
  perform mk.alog(case when p_active then 'driver_on' else 'driver_off' end, 'driver', coalesce(m.name, ''), p_note);
end $$;

-- ================================================================ Annonces (notification à un groupe d'utilisateurs)
create or replace function public.mk_admin_broadcast(p_segment text, p_title text, p_body text) returns int language plpgsql security definer set search_path = mk, public as $$
declare u uuid; n int := 0;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(btrim(coalesce(p_title, ''))) < 3 or char_length(btrim(coalesce(p_body, ''))) < 3 then raise exception 'Écrivez un titre et un message.'; end if;
  if p_segment not in ('all', 'clients', 'merchants', 'companies', 'drivers') then raise exception 'Groupe inconnu.'; end if;
  for u in
    select distinct x from (
      select a.user_id x from mk.accounts a where p_segment in ('all', 'clients') and a.blocked_at is null
      union select m.owner_id from mk.merchants m where p_segment in ('all', 'merchants') and m.status = 'approved'
      union select c.owner_id from mk.companies c where p_segment in ('all', 'companies') and c.status = 'approved'
      union select cm.user_id from mk.company_members cm where p_segment in ('all', 'drivers') and cm.role = 'driver' and cm.active
    ) s where x is not null
  loop
    perform mk.notify(u, 'announcement', jsonb_build_object('title', left(btrim(p_title), 80), 'body', left(btrim(p_body), 300)));
    n := n + 1;
  end loop;
  perform mk.alog('broadcast', p_segment, n::text, p_title);
  return n;
end $$;

-- ================================================================ Droits
do $$ declare f text; begin
  foreach f in array array['public.mk_admin_log(int)', 'public.mk_admin_inbox()', 'public.mk_admin_search(text)',
    'public.mk_admin_order_action(uuid, text, text, uuid, text)', 'public.mk_admin_products(text, boolean)', 'public.mk_admin_product_hide(uuid, boolean, text)',
    'public.mk_admin_customer_block(uuid, boolean, text)', 'public.mk_admin_customers(text)', 'public.mk_admin_drivers()',
    'public.mk_admin_driver_toggle(uuid, boolean, text)', 'public.mk_admin_broadcast(text, text, text)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
