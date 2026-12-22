-- LENA se paie sur la livraison : livraison 10 DT par défaut, dont 3 DT pour LENA sur chaque colis livré.
-- La société de livraison encaisse et reverse la part LENA ; le commerçant ne paie plus de commission (0 %).
-- Une société qui ne reverse pas dans les délais ne reçoit plus de colis, puis est débloquée dès que c'est payé.

update mk.settings set value = value || '{"default_delivery_fee": 10}' where key = 'platform';
update mk.settings set value = value || '{"commission_free": 0, "commission_subscribed": 0}' where key = 'fees';
-- Tarif de base des sociétés aligné sur 10 DT (elles gardent 7 DT, LENA 3 DT)
update mk.companies set prices = coalesce(prices, '{}') || '{"default": 10}', updated_at = now()
 where coalesce((prices->>'default')::numeric, 0) < 10;
insert into mk.settings (key, value) values ('lena_share', '{"per_parcel": 3, "days": 15, "limit": 150}')
on conflict (key) do nothing;

alter table mk.orders add column if not exists lena_share numeric;
alter table mk.companies add column if not exists lena_blocked_at timestamptz;
alter table mk.companies add column if not exists lena_warned_at timestamptz;

create table if not exists mk.company_lena_payments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references mk.companies(id),
  amount numeric not null check (amount > 0),
  note text,
  declared_by uuid,
  declared_at timestamptz not null default now(),
  confirmed_at timestamptz,
  rejected_at timestamptz,
  by_admin uuid
);
create index if not exists mk_clp_company on mk.company_lena_payments (company_id);
alter table mk.company_lena_payments enable row level security;
revoke all on mk.company_lena_payments from anon, authenticated;

-- Part LENA figée au moment de la livraison (colis confié à une société seulement)
create or replace function mk.trg_order_lena_share() returns trigger language plpgsql set search_path = mk, public as $$
begin
  if new.status = 'delivered' and old.status is distinct from 'delivered' and new.company_id is not null and new.lena_share is null then
    new.lena_share := mk.setting_num('lena_share', 'per_parcel', 3);
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_lena_share on mk.orders;
create trigger mk_orders_lena_share before update of status on mk.orders for each row execute function mk.trg_order_lena_share();

-- Solde d'une société envers LENA
create or replace function mk.company_lena_state(p_company uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  with o as (select coalesce(sum(lena_share), 0) owed, count(*) filter (where lena_share > 0) parcels, min(coalesce(cod_collected_at, updated_at)) filter (where lena_share > 0) first_at
               from mk.orders where company_id = p_company and status = 'delivered'),
       p as (select coalesce(sum(amount) filter (where confirmed_at is not null), 0) paid,
                    coalesce(sum(amount) filter (where confirmed_at is null and rejected_at is null), 0) pending,
                    max(confirmed_at) last_paid
               from mk.company_lena_payments where company_id = p_company)
  select jsonb_build_object('per_parcel', mk.setting_num('lena_share', 'per_parcel', 3), 'parcels', o.parcels,
    'owed', o.owed, 'paid', p.paid, 'pending', p.pending, 'due', greatest(o.owed - p.paid, 0),
    'since', coalesce(p.last_paid, o.first_at), 'days', mk.setting_num('lena_share', 'days', 15),
    'limit', mk.setting_num('lena_share', 'limit', 150))
  from o, p
$$;
revoke all on function mk.company_lena_state(uuid) from public, anon, authenticated;

-- Blocage / déblocage automatique
create or replace function mk.company_lena_check(p_company uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare c mk.companies; s jsonb := mk.company_lena_state(p_company); due numeric := (s->>'due')::numeric;
        days int := (s->>'days')::int; lim numeric := (s->>'limit')::numeric; since timestamptz := (s->>'since')::timestamptz;
begin
  select * into c from mk.companies where id = p_company;
  if c.id is null then return; end if;
  if due <= 0 then
    if c.lena_blocked_at is not null then
      update mk.companies set lena_blocked_at = null, lena_warned_at = null, updated_at = now() where id = c.id;
      perform mk.notify(c.owner_id, 'company_lena_unblocked', jsonb_build_object('name', c.name));
    end if;
    return;
  end if;
  if c.lena_blocked_at is null and (due >= lim or since < now() - make_interval(days => days)) then
    update mk.companies set lena_blocked_at = now(), updated_at = now() where id = c.id;
    perform mk.notify(c.owner_id, 'company_lena_blocked', jsonb_build_object('due', due));
    perform mk.notify_admins('company_lena_blocked', jsonb_build_object('company_id', c.id, 'name', c.name, 'due', due));
  elsif c.lena_blocked_at is null and (due >= lim * 0.8 or since < now() - make_interval(days => greatest(days - 3, 0)))
        and (c.lena_warned_at is null or c.lena_warned_at < now() - interval '1 day') then
    update mk.companies set lena_warned_at = now() where id = c.id;
    perform mk.notify(c.owner_id, 'company_lena_warning', jsonb_build_object('due', due, 'days', 3));
  end if;
end $$;
revoke all on function mk.company_lena_check(uuid) from public, anon, authenticated;

create or replace function mk.companies_lena_tick() returns void language plpgsql security definer set search_path = mk, public as $$
declare x uuid;
begin
  for x in select id from mk.companies where status = 'approved' loop
    perform mk.company_lena_check(x);
  end loop;
end $$;
revoke all on function mk.companies_lena_tick() from public, anon, authenticated;
select cron.unschedule('lena-mk-company-share') where exists (select 1 from cron.job where jobname = 'lena-mk-company-share');
select cron.schedule('lena-mk-company-share', '29 * * * *', 'select mk.companies_lena_tick()');

-- Une société bloquée ne reçoit plus de nouveaux colis
create or replace function mk.company_eligible(c mk.companies, o mk.orders) returns boolean
language sql stable security definer set search_path = mk, public as $$
  select c.status = 'approved'
     and c.lena_blocked_at is null
     and c.is_demo = coalesce((select m.is_demo from mk.merchants m where m.id = o.merchant_id), false)
     and not exists (select 1 from mk.offer_declines d where d.order_id = o.id and d.company_id = c.id)
$$;

-- Espace société : ce qu'elle doit à LENA
create or replace function public.mk_company_lena() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager');
begin
  if c is null then raise exception 'Réservé au responsable de la société.'; end if;
  return mk.company_lena_state(c) || jsonb_build_object(
    'blocked', (select lena_blocked_at is not null from mk.companies where id = c),
    'pay_info', (select value->>'pay_info' from mk.settings where key = 'disputes'),
    'history', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'amount', amount, 'note', note, 'declared_at', declared_at,
                 'confirmed_at', confirmed_at, 'rejected_at', rejected_at) order by declared_at desc)
               from (select * from mk.company_lena_payments where company_id = c order by declared_at desc limit 20) h), '[]'));
end $$;

create or replace function public.mk_company_lena_declare(p_amount numeric, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager'); n text;
begin
  if c is null then raise exception 'Réservé au responsable de la société.'; end if;
  if coalesce(p_amount, 0) <= 0 then raise exception 'Montant invalide.'; end if;
  if (select count(*) from mk.company_lena_payments where company_id = c and confirmed_at is null and rejected_at is null) >= 3 then
    raise exception 'Vous avez déjà des versements en attente de confirmation.';
  end if;
  insert into mk.company_lena_payments (company_id, amount, note, declared_by) values (c, round(p_amount, 3), left(btrim(coalesce(p_note, '')), 300), auth.uid());
  select name into n from mk.companies where id = c;
  perform mk.notify_admins('company_lena_declared', jsonb_build_object('company_id', c, 'name', n, 'amount', round(p_amount, 3)));
end $$;

-- Administration : sociétés et versements à confirmer
create or replace function public.mk_admin_company_lena() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'settings', (select value from mk.settings where key = 'lena_share'),
    'companies', coalesce((select jsonb_agg(mk.company_lena_state(c.id) || jsonb_build_object('company_id', c.id, 'name', c.name,
                   'phone', c.phone, 'blocked', c.lena_blocked_at is not null) order by c.name)
                 from mk.companies c where c.status = 'approved'), '[]'),
    'pending', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'company', c.name, 'amount', p.amount, 'note', p.note,
                 'declared_at', p.declared_at) order by p.declared_at)
               from mk.company_lena_payments p join mk.companies c on c.id = p.company_id
              where p.confirmed_at is null and p.rejected_at is null), '[]'));
end $$;

create or replace function public.mk_admin_company_lena_confirm(p_id uuid, p_ok boolean) returns void language plpgsql security definer set search_path = mk, public as $$
declare p mk.company_lena_payments; o uuid;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select * into p from mk.company_lena_payments where id = p_id for update;
  if p.id is null or p.confirmed_at is not null or p.rejected_at is not null then raise exception 'Versement introuvable ou déjà traité.'; end if;
  if p_ok then update mk.company_lena_payments set confirmed_at = now(), by_admin = auth.uid() where id = p_id;
  else update mk.company_lena_payments set rejected_at = now(), by_admin = auth.uid() where id = p_id; end if;
  select owner_id into o from mk.companies where id = p.company_id;
  perform mk.notify(o, case when p_ok then 'company_lena_confirmed' else 'company_lena_rejected' end, jsonb_build_object('amount', p.amount));
  perform mk.alog(case when p_ok then 'lena_share_confirm' else 'lena_share_reject' end, 'company', p.company_id::text, p.amount::text);
  perform mk.company_lena_check(p.company_id);
end $$;

create or replace function public.mk_admin_lena_share_save(p_per_parcel numeric, p_days int, p_limit numeric) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_per_parcel < 0 or p_per_parcel > 50 or p_days not between 1 and 90 or p_limit not between 10 and 10000 then raise exception 'Valeurs invalides.'; end if;
  update mk.settings set value = jsonb_build_object('per_parcel', p_per_parcel, 'days', p_days, 'limit', p_limit) where key = 'lena_share';
  perform mk.alog('lena_share_settings', 'admin', null, p_per_parcel || ' DT / ' || p_days || ' j / ' || p_limit || ' DT');
end $$;

revoke all on function public.mk_company_lena(), public.mk_company_lena_declare(numeric, text), public.mk_admin_company_lena(),
  public.mk_admin_company_lena_confirm(uuid, boolean), public.mk_admin_lena_share_save(numeric, int, numeric) from public, anon;
grant execute on function public.mk_company_lena(), public.mk_company_lena_declare(numeric, text), public.mk_admin_company_lena(),
  public.mk_admin_company_lena_confirm(uuid, boolean), public.mk_admin_lena_share_save(numeric, int, numeric) to authenticated;
