-- 038 — Paiement des commandes, encaissement, portefeuille client, facture automatique, messages ≤ 1000 caractères
-- Peut être relancé sans risque.

-- ===== 1. Paiement de la commande =====
alter table public.commerce_orders add column if not exists payment_method text;
alter table public.commerce_orders add column if not exists payment_status text not null default 'unpaid';
alter table public.commerce_orders add column if not exists paid_at timestamptz;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'commerce_orders_payment_method_check') then
    alter table public.commerce_orders add constraint commerce_orders_payment_method_check
      check (payment_method is null or payment_method in ('cash_on_pickup', 'cash_on_delivery', 'online'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'commerce_orders_payment_status_check') then
    alter table public.commerce_orders add constraint commerce_orders_payment_status_check
      check (payment_status in ('unpaid', 'paid', 'refunded'));
  end if;
end $$;

-- Anciennes commandes : mode déduit du retrait / de la livraison ; les commandes terminées sont considérées payées
update public.commerce_orders
   set payment_method = case when fulfillment = 'delivery' then 'cash_on_delivery' else 'cash_on_pickup' end
 where payment_method is null;
update public.commerce_orders
   set payment_status = 'paid', paid_at = coalesce(completed_at, updated_at)
 where status = 'completed' and payment_status = 'unpaid';

-- Mode par défaut + encaissement automatique quand une commande payable sur place est terminée
create or replace function public.trg_commerce_order_payment() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.payment_method is null then
    new.payment_method := case when new.fulfillment = 'delivery' then 'cash_on_delivery' else 'cash_on_pickup' end;
  end if;
  if tg_op = 'UPDATE' then
    if new.status = 'completed' and old.status is distinct from 'completed'
       and new.payment_status = 'unpaid' and new.payment_method <> 'online' then
      new.payment_status := 'paid';
      new.paid_at := now();
    end if;
    if new.status in ('cancelled', 'rejected') and new.payment_status = 'paid'
       and old.status is distinct from new.status then
      new.payment_status := 'refunded';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists commerce_order_payment on public.commerce_orders;
create trigger commerce_order_payment before insert or update on public.commerce_orders
  for each row execute function public.trg_commerce_order_payment();

-- Le client choisit / change son mode de paiement tant que la commande n'est pas payée
create or replace function public.commerce_order_set_payment(p_order uuid, p_method text) returns void
language plpgsql security definer set search_path = public as $$
declare o public.commerce_orders%rowtype; online_on boolean;
begin
  select * into o from commerce_orders where id = p_order and client_id = auth.uid() for update;
  if not found then raise exception 'Commande introuvable.'; end if;
  if o.payment_status <> 'unpaid' then raise exception 'Cette commande est déjà payée.'; end if;
  if o.status in ('cancelled', 'rejected', 'completed') then raise exception 'Cette commande est clôturée.'; end if;
  if p_method not in ('cash_on_pickup', 'cash_on_delivery', 'online') then raise exception 'Mode de paiement invalide.'; end if;
  if p_method = 'cash_on_delivery' and o.fulfillment <> 'delivery' then raise exception 'Le paiement à la livraison demande une livraison.'; end if;
  if p_method = 'cash_on_pickup' and o.fulfillment <> 'pickup' then raise exception 'Le paiement au retrait demande un retrait en boutique.'; end if;
  select coalesce((value #>> '{}')::boolean, false) into online_on from app_settings where key = 'online_payment_enabled';
  if p_method = 'online' and not coalesce(online_on, false) then
    raise exception 'Le paiement en ligne arrive bientôt. Payez au retrait ou à la livraison.';
  end if;
  update commerce_orders set payment_method = p_method, updated_at = now() where id = p_order;
end $$;
revoke execute on function public.commerce_order_set_payment(uuid, text) from public, anon;
grant execute on function public.commerce_order_set_payment(uuid, text) to authenticated;

-- Le commerçant encaisse : l'argent entre dans « Mes revenus », le client le voit dans son portefeuille
create or replace function public.commerce_order_mark_paid(p_order uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o public.commerce_orders%rowtype;
begin
  select * into o from commerce_orders where id = p_order and commerce_id = auth.uid() for update;
  if not found then raise exception 'Commande introuvable.'; end if;
  if o.status in ('pending', 'cancelled', 'rejected') then raise exception 'Acceptez d''abord la commande.'; end if;
  if o.payment_status = 'paid' then return; end if;
  update commerce_orders set payment_status = 'paid', paid_at = now(), updated_at = now() where id = p_order;
  perform public.notify(o.client_id, 'commerce_order_paid', jsonb_build_object('order_id', o.id, 'number', o.number, 'total', o.total));
end $$;
revoke execute on function public.commerce_order_mark_paid(uuid) from public, anon;
grant execute on function public.commerce_order_mark_paid(uuid) to authenticated;

-- ===== 2. Facture automatique à l'acceptation, au nom du client =====
alter table public.commerce_invoices add column if not exists order_id uuid references public.commerce_orders(id) on delete set null;
alter table public.commerce_invoices add column if not exists status text not null default 'valid';
create unique index if not exists commerce_invoices_order_id_key on public.commerce_invoices (order_id) where order_id is not null;

create or replace function public.trg_commerce_order_invoice() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'accepted' and old.status = 'pending' then
    insert into commerce_invoices (commerce_id, seller_name, customer_name, customer_phone, items, total, order_id)
    values (new.commerce_id,
            coalesce((select business_name from professional_profiles where user_id = new.commerce_id), new.seller_name, 'Houmti'),
            new.customer_name, new.customer_phone, new.items, new.total, new.id)
    on conflict (order_id) where order_id is not null do nothing;
  elsif new.status in ('cancelled', 'rejected') and old.status is distinct from new.status then
    update commerce_invoices set status = 'cancelled' where order_id = new.id;
  end if;
  return new;
end $$;
drop trigger if exists commerce_order_invoice on public.commerce_orders;
create trigger commerce_order_invoice after update of status on public.commerce_orders
  for each row execute function public.trg_commerce_order_invoice();

-- Factures des commandes déjà acceptées (une seule fois, sans doublon)
insert into public.commerce_invoices (commerce_id, seller_name, customer_name, customer_phone, items, total, order_id, created_at)
select o.commerce_id, coalesce(p.business_name, o.seller_name, 'Houmti'), o.customer_name, o.customer_phone, o.items, o.total, o.id,
       coalesce(o.first_responded_at, o.updated_at)
  from public.commerce_orders o
  left join public.professional_profiles p on p.user_id = o.commerce_id
 where o.status in ('accepted', 'preparing', 'ready', 'picked_up', 'on_the_way', 'completed')
   and not exists (select 1 from public.commerce_invoices i where i.order_id = o.id);

-- Le client peut voir la facture de sa commande
drop policy if exists "factures commerce: lecture par le client" on public.commerce_invoices;
create policy "factures commerce: lecture par le client" on public.commerce_invoices
  for select to authenticated
  using (order_id is not null and exists (select 1 from public.commerce_orders o where o.id = order_id and o.client_id = auth.uid()));

-- ===== 3. Liste des commandes : paiement + facture =====
create or replace function public.my_commerce_orders(p_as text default 'client') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
    from (
      select o.id, o.number, o.commerce_id, o.client_id, o.seller_name, o.customer_name,
             o.customer_phone, o.fulfillment, o.delivery_zone, o.delivery_address,
             o.items, o.subtotal, o.coupon_code, o.discount, o.points_discount,
             o.points_used, o.delivery_fee, o.total, o.points_earned, o.status,
             o.cancellation_reason, o.cancelled_by, o.driver_name, o.driver_phone,
             o.estimated_delivery_minutes,
             o.payment_method, o.payment_status, o.paid_at,
             o.created_at, o.updated_at,
             (select i.id from public.commerce_invoices i where i.order_id = o.id and i.status = 'valid') as invoice_id,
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

-- ===== 4. Mes revenus : commandes ENCAISSÉES + ventes au comptoir (sans compter deux fois) =====
create or replace function public.my_revenue()
returns table(total numeric, month_total numeric, paid_count integer, pending_amount numeric)
language sql stable security definer set search_path = public as $$
  with revenue as (
    select p.amount, p.paid_at as created_at
      from public.payments p
     where p.kind = 'booking' and p.status = 'paid' and p.payee_id = auth.uid()
    union all
    select i.total as amount, i.created_at
      from public.commerce_invoices i
     where i.commerce_id = auth.uid() and i.order_id is null and i.status = 'valid'
    union all
    select o.total as amount, o.paid_at as created_at
      from public.commerce_orders o
     where o.commerce_id = auth.uid() and o.payment_status = 'paid'
  )
  select coalesce(sum(r.amount), 0),
         coalesce(sum(r.amount) filter (where r.created_at >= date_trunc('month', now())), 0),
         count(*)::integer,
         coalesce((select sum(b.price) from public.bookings b
                    where b.professional_id = auth.uid()
                      and b.status in ('completed', 'payment_pending')), 0)
         + coalesce((select sum(o.total) from public.commerce_orders o
                      where o.commerce_id = auth.uid() and o.payment_status = 'unpaid'
                        and o.status in ('accepted', 'preparing', 'ready', 'picked_up', 'on_the_way')), 0)
    from revenue r
$$;

-- ===== 5. Portefeuille du client : ce qu'il a payé, ce qu'il doit, le détail =====
create or replace function public.my_wallet() returns jsonb
language sql stable security definer set search_path = public as $$
  with items as (
    select 'order' as kind, o.number, o.seller_name as name, o.total as amount,
           o.payment_status as status, coalesce(o.paid_at, o.created_at) as at, o.id
      from public.commerce_orders o
     where o.client_id = auth.uid() and o.status not in ('cancelled', 'rejected')
    union all
    select 'booking', b.number, coalesce(pp.business_name, ''), p.amount,
           case when p.status = 'paid' then 'paid' else 'unpaid' end, coalesce(p.paid_at, p.created_at), p.id
      from public.payments p
      join public.bookings b on b.id = p.booking_id
      left join public.professional_profiles pp on pp.user_id = p.payee_id
     where p.payer_id = auth.uid() and p.kind = 'booking'
  )
  select jsonb_build_object(
    'total_paid', coalesce((select sum(amount) from items where status = 'paid'), 0),
    'month_paid', coalesce((select sum(amount) from items where status = 'paid' and at >= date_trunc('month', now())), 0),
    'to_pay',     coalesce((select sum(amount) from items where status = 'unpaid'), 0),
    'items',      coalesce((select jsonb_agg(to_jsonb(i) order by i.at desc) from (select * from items order by at desc limit 100) i), '[]'::jsonb)
  )
  where auth.uid() is not null
$$;
revoke execute on function public.my_wallet() from public, anon;
grant execute on function public.my_wallet() to authenticated;

-- Paiement en ligne : désactivé tant qu'aucun prestataire n'est branché (l'admin le passera à true)
insert into public.app_settings (key, value) values ('online_payment_enabled', 'false'::jsonb)
  on conflict (key) do nothing;

-- ===== 6. Messages : 1000 caractères maximum =====
create or replace function public.trg_message_max_length() returns trigger
language plpgsql set search_path = public as $$
begin
  if char_length(coalesce(new.body, '')) > 1000 then
    raise exception 'Message trop long (1000 caractères maximum).';
  end if;
  return new;
end $$;
drop trigger if exists message_max_length on public.messages;
create trigger message_max_length before insert or update of body on public.messages
  for each row execute function public.trg_message_max_length();
drop trigger if exists message_max_length on public.commerce_messages;
create trigger message_max_length before insert or update of body on public.commerce_messages
  for each row execute function public.trg_message_max_length();
