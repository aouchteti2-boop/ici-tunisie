-- M08 : abonnements des professionnels (revenu de ICI), paiements, reçus, revenus.
-- À exécuter dans Supabase > SQL Editor (après 001 à 011). Peut être exécuté plusieurs fois.
-- Modèle : ICI gagne de l'argent avec l'abonnement des professionnels. Sans abonnement actif, un professionnel
-- n'apparaît plus aux clients. Le paiement d'une prestation (client -> professionnel) se fait en espèces, hors plateforme.

create table if not exists public.app_settings (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.app_settings enable row level security;
drop policy if exists "paramètres: lecture" on public.app_settings;
create policy "paramètres: lecture" on public.app_settings for select to authenticated using (true);
insert into public.app_settings (key, value) values
  ('require_subscription', 'true'::jsonb),
  ('payment_instructions', jsonb_build_object(
     'fr', 'Payez le montant indiqué en espèces ou par virement, puis communiquez la référence au support ICI. L''abonnement est activé après confirmation du paiement.',
     'ar', 'ادفع المبلغ المبيّن نقدا أو بتحويل، ثم أعلم دعم ICI بالمرجع. يتم تفعيل الاشتراك بعد تأكيد الدفع.'))
on conflict (key) do nothing;

-- Formules d'abonnement. ATTENTION : les prix ci-dessous sont des EXEMPLES à modifier (Table Editor > subscription_plans).
create table if not exists public.subscription_plans (
  code text primary key,
  months integer not null check (months > 0),
  price numeric(10, 3) not null check (price >= 0),
  name_fr text not null,
  name_ar text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true
);
alter table public.subscription_plans enable row level security;
drop policy if exists "formules: lecture" on public.subscription_plans;
create policy "formules: lecture" on public.subscription_plans for select to authenticated using (is_active);
insert into public.subscription_plans (code, months, price, name_fr, name_ar, sort_order) values
  ('monthly', 1, 30, 'Mensuel', 'شهري', 1),
  ('quarterly', 3, 80, 'Trimestriel', 'ثلاثي', 2),
  ('semester', 6, 150, 'Semestriel', 'سداسي', 3),
  ('annual', 12, 280, 'Annuel', 'سنوي', 4)
on conflict (code) do nothing;

create sequence if not exists public.subscription_number_seq;
create sequence if not exists public.payment_seq;
create sequence if not exists public.invoice_number_seq;

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default ('A-' || lpad(nextval('public.subscription_number_seq')::text, 6, '0')),
  professional_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  plan_code text references public.subscription_plans(code),
  months integer not null check (months > 0),
  price numeric(10, 3) not null check (price >= 0),
  status text not null default 'pending_payment' check (status in ('pending_payment', 'active', 'expired', 'cancelled')),
  payment_method text check (payment_method is null or payment_method in ('cash', 'transfer', 'd17', 'online', 'trial')),
  starts_at timestamptz,
  ends_at timestamptz,
  paid_at timestamptz,
  notes text,
  created_at timestamptz not null default now()
);
create index if not exists subscriptions_pro_idx on public.subscriptions (professional_id, status);
create unique index if not exists subscriptions_one_pending on public.subscriptions (professional_id) where status = 'pending_payment';

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique default ('P-' || lpad(nextval('public.payment_seq')::text, 8, '0')),
  kind text not null check (kind in ('subscription', 'booking')),
  subscription_id uuid references public.subscriptions(id),
  booking_id uuid references public.bookings(id),
  payer_id uuid references public.profiles(id),
  payee_id uuid references public.profiles(id),
  amount numeric(10, 3) not null check (amount >= 0),
  method text not null check (method in ('cash', 'transfer', 'd17', 'online', 'trial')),
  provider text,
  status text not null default 'paid' check (status in ('pending', 'paid', 'failed', 'refunded')),
  paid_at timestamptz,
  confirmed_by uuid,
  created_at timestamptz not null default now()
);
-- Un paiement ne peut pas être comptabilisé deux fois
create unique index if not exists payments_one_paid_per_subscription on public.payments (subscription_id) where status = 'paid' and subscription_id is not null;
create unique index if not exists payments_one_paid_per_booking on public.payments (booking_id) where status = 'paid' and booking_id is not null;

create table if not exists public.invoices (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default ('F-' || to_char(now(), 'YYYY') || '-' || lpad(nextval('public.invoice_number_seq')::text, 6, '0')),
  payment_id uuid not null unique references public.payments(id),
  professional_id uuid not null references public.professional_profiles(user_id),
  description text not null,
  amount numeric(10, 3) not null,
  customer_name text,
  issued_at timestamptz not null default now()
);

alter table public.subscriptions enable row level security;
alter table public.payments enable row level security;
alter table public.invoices enable row level security;
drop policy if exists "abonnements: lecture par le professionnel" on public.subscriptions;
create policy "abonnements: lecture par le professionnel" on public.subscriptions
  for select to authenticated using (professional_id = auth.uid());
drop policy if exists "paiements: lecture par les parties" on public.payments;
create policy "paiements: lecture par les parties" on public.payments
  for select to authenticated using (payer_id = auth.uid() or payee_id = auth.uid());
drop policy if exists "reçus: lecture par le professionnel" on public.invoices;
create policy "reçus: lecture par le professionnel" on public.invoices
  for select to authenticated using (professional_id = auth.uid());

-- Un abonnement est-il actif ? (si « require_subscription » est désactivé dans app_settings, tous les pros approuvés sont visibles)
create or replace function public.pro_has_active_subscription(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select not coalesce((select (value #>> '{}')::boolean from app_settings where key = 'require_subscription'), true)
      or exists (select 1 from subscriptions s
                  where s.professional_id = uid and s.status = 'active'
                    and s.starts_at <= now() and s.ends_at > now())
$$;
create or replace function public.pro_is_public(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.pro_is_approved(uid) and public.pro_has_active_subscription(uid)
$$;

-- Essai gratuit de 30 jours pour les professionnels déjà approuvés (pour ne pas casser les tests en cours)
insert into public.subscriptions (professional_id, plan_code, months, price, status, payment_method, starts_at, ends_at, paid_at, notes)
select p.user_id, null, 1, 0, 'active', 'trial', now(), now() + interval '30 days', now(), 'Essai gratuit (migration)'
  from public.professional_profiles p
 where p.status = 'approved' and not exists (select 1 from public.subscriptions s where s.professional_id = p.user_id);

-- Visibilité publique : professionnel approuvé ET abonnement actif
drop policy if exists "zones: lecture publique des approuvés" on public.professional_areas;
create policy "zones: lecture publique des approuvés" on public.professional_areas
  for select to authenticated using (public.pro_is_public(user_id));
drop policy if exists "catégories pro: lecture publique des approuvés" on public.professional_categories;
create policy "catégories pro: lecture publique des approuvés" on public.professional_categories
  for select to authenticated using (public.pro_is_public(user_id));
drop policy if exists "portfolio: lecture publique des approuvés" on public.portfolio_items;
create policy "portfolio: lecture publique des approuvés" on public.portfolio_items
  for select to authenticated using (public.pro_is_public(user_id));
drop policy if exists "horaires: lecture publique des approuvés" on public.availability_rules;
create policy "horaires: lecture publique des approuvés" on public.availability_rules
  for select to authenticated using (public.pro_is_public(user_id));
drop policy if exists "services: lecture publique des actifs" on public.services;
create policy "services: lecture publique des actifs" on public.services
  for select to authenticated using (is_active and public.pro_is_public(user_id));

create or replace function public.search_professionals(
  p_ids uuid[] default null, p_q text default null, p_category uuid default null, p_subcategory uuid default null,
  p_governorate smallint default null, p_delegation integer default null,
  p_min_price numeric default null, p_max_price numeric default null, p_weekday smallint default null,
  p_limit integer default 20, p_offset integer default 0
) returns table (
  user_id uuid, business_name text, description text, photo_path text,
  governorate_id smallint, delegation_id integer, min_price numeric, services_count integer
)
language sql stable security definer set search_path = public as $$
  select p.user_id, p.business_name, p.description, p.photo_path, p.governorate_id, p.delegation_id,
         (select min(s.price) from services s
           where s.user_id = p.user_id and s.is_active and s.price is not null
             and (p_category is null or s.category_id = p_category)) as min_price,
         (select count(*)::integer from services s where s.user_id = p.user_id and s.is_active) as services_count
    from professional_profiles p
   where public.pro_is_public(p.user_id)
     and (p_ids is null or p.user_id = any(p_ids))
     and (p_category is null or exists (select 1 from professional_categories c
            where c.user_id = p.user_id and c.category_id = p_category))
     and (p_subcategory is null or exists (select 1 from services s
            where s.user_id = p.user_id and s.is_active and s.subcategory_id = p_subcategory))
     and (p_governorate is null or exists (select 1 from professional_areas a
            where a.user_id = p.user_id and a.governorate_id = p_governorate
              and (a.delegation_id is null or p_delegation is null or a.delegation_id = p_delegation)))
     and (p_weekday is null or exists (select 1 from availability_rules r
            where r.user_id = p.user_id and r.weekday = p_weekday))
     and ((p_min_price is null and p_max_price is null) or exists (select 1 from services s
            where s.user_id = p.user_id and s.is_active and s.price is not null
              and (p_category is null or s.category_id = p_category)
              and (p_min_price is null or s.price >= p_min_price)
              and (p_max_price is null or s.price <= p_max_price)))
     and (coalesce(p_q, '') = ''
          or p.business_name ilike '%' || p_q || '%'
          or coalesce(p.description, '') ilike '%' || p_q || '%'
          or exists (select 1 from services s
                      where s.user_id = p.user_id and s.is_active and s.title ilike '%' || p_q || '%'))
   order by p.business_name
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
$$;

-- Une nouvelle demande ne peut être envoyée qu'à un professionnel visible (approuvé et abonné)
create or replace function public.assignment_public_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.pro_is_public(new.professional_id) then
    raise exception 'Ce professionnel n''est plus disponible.';
  end if;
  return new;
end $$;
drop trigger if exists assignment_public_guard_trg on public.request_assignments;
create trigger assignment_public_guard_trg before insert on public.request_assignments
  for each row execute function public.assignment_public_guard();

-- Le professionnel demande un abonnement
create or replace function public.request_subscription(p_plan text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  pl subscription_plans%rowtype;
  sid uuid;
begin
  if uid is null or not public.pro_is_approved(uid) then raise exception 'Réservé aux professionnels approuvés.'; end if;
  select * into pl from subscription_plans where code = p_plan and is_active;
  if not found then raise exception 'Formule introuvable.'; end if;
  if exists (select 1 from subscriptions where professional_id = uid and status = 'pending_payment') then
    raise exception 'Vous avez déjà une demande d''abonnement en attente.';
  end if;
  insert into subscriptions (professional_id, plan_code, months, price)
  values (uid, pl.code, pl.months, pl.price) returning id into sid;
  return sid;
end $$;

create or replace function public.cancel_subscription_request(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update subscriptions set status = 'cancelled'
   where id = p_id and professional_id = auth.uid() and status = 'pending_payment';
  if not found then raise exception 'Demande introuvable.'; end if;
end $$;

-- Activation : réservée à l'administration (tableau de bord Supabase), jamais depuis l'application
create or replace function public.subscriptions_before_update() returns trigger
language plpgsql security definer set search_path = public as $$
declare base timestamptz;
begin
  if auth.uid() is not null then
    if not (old.status = 'pending_payment' and new.status = 'cancelled' and old.professional_id = auth.uid()) then
      raise exception 'Modification non autorisée.';
    end if;
    return new;
  end if;
  if old.status = 'pending_payment' and new.status = 'active' then
    new.payment_method := coalesce(new.payment_method, 'cash');
    select greatest(now(), coalesce(max(ends_at), now())) into base
      from subscriptions where professional_id = new.professional_id and status = 'active' and id <> new.id;
    new.starts_at := base;
    new.ends_at := base + make_interval(months => new.months);
    new.paid_at := now();
  end if;
  return new;
end $$;
drop trigger if exists subscriptions_before_update_trg on public.subscriptions;
create trigger subscriptions_before_update_trg before update on public.subscriptions
  for each row execute function public.subscriptions_before_update();

create or replace function public.subscriptions_after_update() returns trigger
language plpgsql security definer set search_path = public as $$
declare pid uuid; biz text; plan_name text;
begin
  if old.status = 'pending_payment' and new.status = 'active' then
    insert into payments (kind, subscription_id, payer_id, amount, method, status, paid_at, confirmed_by)
    values ('subscription', new.id, new.professional_id, new.price, new.payment_method, 'paid', new.paid_at, auth.uid())
    returning id into pid;
    select business_name into biz from professional_profiles where user_id = new.professional_id;
    select name_fr into plan_name from subscription_plans where code = new.plan_code;
    insert into invoices (payment_id, professional_id, description, amount, customer_name)
    values (pid, new.professional_id,
            'Abonnement ' || coalesce(plan_name, '') || ' (' || new.months || ' mois) du '
              || to_char(new.starts_at at time zone 'Africa/Tunis', 'DD/MM/YYYY') || ' au '
              || to_char(new.ends_at at time zone 'Africa/Tunis', 'DD/MM/YYYY'),
            new.price, biz);
    perform public.notify(new.professional_id, 'subscription_activated', jsonb_build_object('subscription_id', new.id));
  end if;
  return new;
end $$;
drop trigger if exists subscriptions_after_update_trg on public.subscriptions;
create trigger subscriptions_after_update_trg after update on public.subscriptions
  for each row execute function public.subscriptions_after_update();

-- Rappels : abonnement qui expire dans 7 jours, ou expiré (appelé à l'ouverture de l'écran Abonnement)
create or replace function public.subscription_reminder() returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); last_end timestamptz;
begin
  select max(ends_at) into last_end from subscriptions where professional_id = uid and status = 'active';
  if last_end is null then return; end if;
  if last_end > now() and last_end < now() + interval '7 days'
     and not exists (select 1 from notifications where user_id = uid and kind = 'subscription_expiring' and created_at > now() - interval '6 days') then
    perform public.notify(uid, 'subscription_expiring', '{}'::jsonb);
  elsif last_end <= now() and last_end > now() - interval '7 days'
     and not exists (select 1 from notifications where user_id = uid and kind = 'subscription_expired' and created_at > last_end) then
    perform public.notify(uid, 'subscription_expired', '{}'::jsonb);
  end if;
end $$;

-- Aide pour l'administration (à lancer depuis le SQL Editor) : offrir un essai gratuit
create or replace function public.admin_grant_trial(p_pro uuid, p_days integer default 30) returns void
language sql security definer set search_path = public as $$
  insert into subscriptions (professional_id, plan_code, months, price, status, payment_method, starts_at, ends_at, paid_at, notes)
  values (p_pro, null, 1, 0, 'active', 'trial', now(), now() + make_interval(days => p_days), now(), 'Essai gratuit')
$$;
revoke execute on function public.admin_grant_trial(uuid, integer) from public, anon, authenticated;

-- Paiement d'une prestation en espèces : le professionnel confirme la réception (réservation « completed » -> « paid »)
create or replace function public.booking_action(p_booking_id uuid, p_action text, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  b bookings%rowtype;
  is_pro boolean;
  is_cli boolean;
begin
  select * into b from bookings where id = p_booking_id for update;
  if not found then raise exception 'Réservation introuvable.'; end if;
  is_pro := b.professional_id = uid;
  is_cli := b.client_id = uid;
  if not (is_pro or is_cli) then raise exception 'Accès refusé.'; end if;

  if p_action = 'on_way' and is_pro and b.status = 'scheduled' then
    update bookings set status = 'pro_on_way' where id = b.id;
  elsif p_action = 'start' and is_pro and b.status in ('scheduled', 'pro_on_way') then
    update bookings set status = 'in_progress' where id = b.id;
  elsif p_action = 'finish' and is_pro and b.status = 'in_progress' then
    update bookings set status = 'awaiting_confirmation' where id = b.id;
  elsif p_action = 'confirm' and is_cli and b.status = 'awaiting_confirmation' then
    update bookings set status = 'completed' where id = b.id;
  elsif p_action = 'mark_paid' and is_pro and b.status in ('completed', 'payment_pending') then
    update bookings set status = 'paid' where id = b.id;
    insert into payments (kind, booking_id, payer_id, payee_id, amount, method, status, paid_at)
    values ('booking', b.id, b.client_id, b.professional_id, b.price, 'cash', 'paid', now());
  elsif p_action = 'cancel' and ((is_cli and b.status = 'scheduled') or (is_pro and b.status in ('scheduled', 'pro_on_way'))) then
    update bookings
       set status = 'cancelled',
           cancelled_by = case when is_pro then 'professional' else 'client' end,
           cancel_reason = left(nullif(trim(p_reason), ''), 500),
           cancelled_at = now()
     where id = b.id;
  else
    raise exception 'Action impossible.';
  end if;
end $$;

-- Revenus du professionnel (prestations payées en espèces)
create or replace function public.my_revenue() returns table (total numeric, month_total numeric, paid_count integer, pending_amount numeric)
language sql stable security definer set search_path = public as $$
  select coalesce(sum(p.amount), 0),
         coalesce(sum(p.amount) filter (where p.paid_at >= date_trunc('month', now())), 0),
         count(*)::integer,
         coalesce((select sum(b.price) from bookings b
                    where b.professional_id = auth.uid() and b.status in ('completed', 'payment_pending')), 0)
    from payments p
   where p.kind = 'booking' and p.status = 'paid' and p.payee_id = auth.uid()
$$;

revoke execute on function public.request_subscription(text) from public, anon;
revoke execute on function public.cancel_subscription_request(uuid) from public, anon;
revoke execute on function public.subscription_reminder() from public, anon;
revoke execute on function public.my_revenue() from public, anon;
grant execute on function public.request_subscription(text) to authenticated;
grant execute on function public.cancel_subscription_request(uuid) to authenticated;
grant execute on function public.subscription_reminder() to authenticated;
grant execute on function public.my_revenue() to authenticated;
