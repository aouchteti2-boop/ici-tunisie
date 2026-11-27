-- 039 — Paiement en ligne (Konnect : carte bancaire, e-DINAR, wallet) pour les commandes et les abonnements
-- Peut être relancé sans risque. Le paiement en ligne reste éteint tant que app_settings.online_payment_enabled = false.

create table if not exists public.online_payments (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('order', 'subscription')),
  target_id uuid not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  amount numeric(12, 3) not null check (amount > 0),
  provider text not null default 'konnect',
  payment_ref text unique,
  status text not null default 'pending' check (status in ('pending', 'paid', 'failed')),
  created_at timestamptz not null default now(),
  paid_at timestamptz
);
create index if not exists online_payments_target_idx on public.online_payments (kind, target_id);
alter table public.online_payments enable row level security;
drop policy if exists "paiements en ligne: lecture par le payeur" on public.online_payments;
create policy "paiements en ligne: lecture par le payeur" on public.online_payments
  for select to authenticated using (user_id = auth.uid());

create or replace function public.online_payment_is_enabled() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select (value #>> '{}')::boolean from app_settings where key = 'online_payment_enabled'), false)
$$;
grant execute on function public.online_payment_is_enabled() to authenticated;

-- 1) Le client (ou le pro pour son abonnement) prépare un paiement : vérifie que c'est bien à lui et ce qu'il doit payer
create or replace function public.online_payment_prepare(p_kind text, p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o public.commerce_orders%rowtype;
  s public.subscriptions%rowtype;
  amt numeric;
  descr text;
  pid uuid;
  pr public.profiles%rowtype;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if not public.online_payment_is_enabled() then
    raise exception 'Le paiement en ligne n''est pas encore activé.';
  end if;
  if p_kind = 'order' then
    select * into o from commerce_orders where id = p_id and client_id = uid;
    if not found then raise exception 'Commande introuvable.'; end if;
    if o.payment_status <> 'unpaid' then raise exception 'Cette commande est déjà payée.'; end if;
    if o.status in ('cancelled', 'rejected', 'completed') then raise exception 'Cette commande est clôturée.'; end if;
    if o.status = 'pending' then raise exception 'Le paiement s''ouvre dès que le commerçant accepte la commande.'; end if;
    amt := o.total;
    descr := 'Commande ' || o.number || ' - ' || coalesce(o.seller_name, 'Houmti');
  elsif p_kind = 'subscription' then
    select * into s from subscriptions where id = p_id and professional_id = uid;
    if not found then raise exception 'Abonnement introuvable.'; end if;
    if s.status <> 'pending_payment' then raise exception 'Cet abonnement est déjà réglé.'; end if;
    amt := s.price;
    descr := 'Abonnement Houmti ' || s.number || ' (' || s.months || ' mois)';
  else
    raise exception 'Paiement inconnu.';
  end if;
  if amt is null or amt <= 0 then raise exception 'Rien à payer.'; end if;
  insert into online_payments (kind, target_id, user_id, amount) values (p_kind, p_id, uid, amt) returning id into pid;
  select * into pr from profiles where id = uid;
  return jsonb_build_object(
    'payment_id', pid, 'amount', amt, 'description', descr,
    'first_name', coalesce(pr.first_name, ''), 'last_name', coalesce(pr.last_name, ''),
    'phone', coalesce(pr.phone, ''), 'email', coalesce((select email from auth.users where id = uid), ''));
end $$;
revoke execute on function public.online_payment_prepare(text, uuid) from public, anon;
grant execute on function public.online_payment_prepare(text, uuid) to authenticated;

-- 2) Réservé au serveur (fonction konnect) : relie la référence Konnect au paiement
create or replace function public.online_payment_attach(p_payment uuid, p_ref text) returns void
language sql security definer set search_path = public as $$
  update online_payments set payment_ref = p_ref where id = p_payment and status = 'pending'
$$;
revoke execute on function public.online_payment_attach(uuid, text) from public, anon, authenticated;

-- 3) Réservé au serveur : Konnect confirme. Montant reçu en millimes. Rejouable sans double comptage.
create or replace function public.online_payment_confirm(p_ref text, p_status text, p_amount_millimes bigint) returns text
language plpgsql security definer set search_path = public as $$
declare
  op public.online_payments%rowtype;
  o public.commerce_orders%rowtype;
begin
  select * into op from online_payments where payment_ref = p_ref for update;
  if not found then return 'inconnu'; end if;
  if op.status = 'paid' then return 'déjà payé'; end if;
  if p_status <> 'completed' then
    if p_status in ('failed', 'expired', 'cancelled', 'canceled') then
      update online_payments set status = 'failed' where id = op.id;
    end if;
    return 'non payé';
  end if;
  if coalesce(p_amount_millimes, 0) < round(op.amount * 1000) then
    return 'montant insuffisant';
  end if;
  update online_payments set status = 'paid', paid_at = now() where id = op.id;

  if op.kind = 'order' then
    select * into o from commerce_orders where id = op.target_id for update;
    if found and o.payment_status = 'unpaid' then
      update commerce_orders set payment_method = 'online', payment_status = 'paid', paid_at = now(), updated_at = now()
       where id = o.id;
      perform public.notify(o.client_id, 'commerce_order_paid', jsonb_build_object('order_id', o.id, 'number', o.number, 'total', o.total));
      perform public.notify(o.commerce_id, 'commerce_order_paid_online', jsonb_build_object('order_id', o.id, 'number', o.number, 'total', o.total));
    end if;
  elsif op.kind = 'subscription' then
    -- Sans connexion (serveur) : le déclencheur d'abonnement crée le paiement, le reçu et la notification
    update subscriptions set status = 'active', payment_method = 'online'
     where id = op.target_id and status = 'pending_payment';
  end if;
  return 'payé';
end $$;
revoke execute on function public.online_payment_confirm(text, text, bigint) from public, anon, authenticated;

-- Le client peut maintenant choisir « en ligne » quand c'est activé (règle déjà dans commerce_order_set_payment)
insert into public.app_settings (key, value) values ('online_payment_enabled', 'false'::jsonb)
on conflict (key) do nothing;

-- Le serveur (clé de service) garde le droit d'appeler ces fonctions
grant execute on function public.online_payment_attach(uuid, text) to service_role;
grant execute on function public.online_payment_confirm(text, text, bigint) to service_role;
