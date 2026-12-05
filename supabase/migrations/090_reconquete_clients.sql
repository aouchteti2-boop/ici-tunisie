-- 090 : reconquête des clients. La boutique choisit un message (et un code promo si elle veut) ;
-- chaque jour, les clients qui n'ont rien commandé chez elle depuis N jours reçoivent une notification.
-- Un même client ne reçoit pas ce message plus d'une fois tous les 60 jours par boutique,
-- et jamais s'il a désactivé les promotions dans ses préférences.

create table if not exists public.commerce_winback_settings (
  commerce_id uuid primary key references public.professional_profiles (user_id) on delete cascade,
  enabled boolean not null default false,
  days integer not null default 30 check (days between 14 and 180),
  message text not null default '' check (char_length(message) <= 200),
  coupon_code text,
  updated_at timestamptz not null default now()
);
alter table public.commerce_winback_settings enable row level security;

create table if not exists public.commerce_winback_log (
  id bigint generated always as identity primary key,
  commerce_id uuid not null,
  client_id uuid not null,
  sent_at timestamptz not null default now(),
  ordered_after boolean not null default false
);
create index if not exists commerce_winback_log_idx on public.commerce_winback_log (commerce_id, client_id, sent_at desc);
alter table public.commerce_winback_log enable row level security;

create or replace function public.winback_eligible(p_commerce uuid, p_days integer)
returns table (client_id uuid) language sql stable security definer set search_path = public as $f$
  select o.client_id
    from public.commerce_orders o
   where o.commerce_id = p_commerce and o.status = 'completed' and o.client_id is not null
   group by o.client_id
  having max(o.created_at) < now() - make_interval(days => p_days)
     and max(o.created_at) > now() - interval '365 days'
     and not exists (select 1 from public.commerce_orders x
                      where x.commerce_id = p_commerce and x.client_id = o.client_id
                        and x.status in ('pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way'))
     and not exists (select 1 from public.commerce_winback_log l
                      where l.commerce_id = p_commerce and l.client_id = o.client_id and l.sent_at > now() - interval '60 days')
     and coalesce((select promotions_nearby from public.notification_preferences np where np.user_id = o.client_id), true)
     and coalesce((select is_active from public.profiles p where p.id = o.client_id), false)
$f$;
revoke all on function public.winback_eligible(uuid, integer) from public, anon, authenticated;

create or replace function public.commerce_winback_get()
returns jsonb language sql stable security definer set search_path = public as $f$
  select jsonb_build_object(
    'enabled', coalesce(s.enabled, false), 'days', coalesce(s.days, 30), 'message', coalesce(s.message, ''),
    'coupon_code', s.coupon_code,
    'eligible_now', (select count(*) from public.winback_eligible(pp.user_id, coalesce(s.days, 30))),
    'sent_30d', (select count(*) from public.commerce_winback_log l where l.commerce_id = pp.user_id and l.sent_at > now() - interval '30 days'),
    'came_back_30d', (select count(*) from public.commerce_winback_log l where l.commerce_id = pp.user_id and l.sent_at > now() - interval '30 days' and l.ordered_after)
  )
    from public.professional_profiles pp
    left join public.commerce_winback_settings s on s.commerce_id = pp.user_id
   where pp.user_id = auth.uid() and pp.account_kind = 'commerce'
$f$;
revoke all on function public.commerce_winback_get() from public, anon;
grant execute on function public.commerce_winback_get() to authenticated;

create or replace function public.commerce_winback_set(p_enabled boolean, p_days integer, p_message text, p_coupon_code text)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare me uuid := auth.uid(); v_code text := nullif(upper(btrim(coalesce(p_coupon_code, ''))), ''); msg text := btrim(coalesce(p_message, ''));
begin
  if not exists (select 1 from public.professional_profiles where user_id = me and account_kind = 'commerce') then
    raise exception 'Réservé aux boutiques.';
  end if;
  if p_days is null or p_days < 14 or p_days > 180 then raise exception 'Choisissez entre 14 et 180 jours.'; end if;
  if char_length(msg) > 200 then raise exception 'Message trop long (200 caractères maximum).'; end if;
  if p_enabled and char_length(msg) < 5 then raise exception 'Écrivez un message pour vos clients.'; end if;
  if v_code is not null and not exists (select 1 from public.commerce_coupons cc where cc.commerce_id = me and upper(cc.code) = v_code and cc.is_active) then
    raise exception 'Code promo introuvable ou inactif dans votre boutique.';
  end if;
  insert into public.commerce_winback_settings (commerce_id, enabled, days, message, coupon_code, updated_at)
  values (me, coalesce(p_enabled, false), p_days, msg, v_code, now())
  on conflict (commerce_id) do update set enabled = excluded.enabled, days = excluded.days, message = excluded.message,
    coupon_code = excluded.coupon_code, updated_at = now();
  return public.commerce_winback_get();
end $f$;
revoke all on function public.commerce_winback_set(boolean, integer, text, text) from public, anon;
grant execute on function public.commerce_winback_set(boolean, integer, text, text) to authenticated;

-- Tous les jours : envoi (200 clients maximum par boutique et par jour) + suivi des retours
create or replace function public.winback_tick()
returns integer language plpgsql security definer set search_path = public as $f$
declare s record; c record; n integer := 0; k integer;
begin
  update public.commerce_winback_log l set ordered_after = true
   where not l.ordered_after and l.sent_at > now() - interval '60 days'
     and exists (select 1 from public.commerce_orders o where o.commerce_id = l.commerce_id and o.client_id = l.client_id
                  and o.created_at > l.sent_at and o.status not in ('cancelled', 'rejected'));
  for s in select ws.*, pp.business_name from public.commerce_winback_settings ws
             join public.professional_profiles pp on pp.user_id = ws.commerce_id
            where ws.enabled and char_length(ws.message) >= 5 and public.pro_is_public_commerce(ws.commerce_id) loop
    k := 0;
    for c in select e.client_id from public.winback_eligible(s.commerce_id, s.days) e limit 200 loop
      insert into public.commerce_winback_log (commerce_id, client_id) values (s.commerce_id, c.client_id);
      perform public.notify(c.client_id, 'winback', jsonb_build_object(
        'owner_id', s.commerce_id, 'business', s.business_name, 'message', s.message, 'coupon_code', s.coupon_code));
      k := k + 1;
    end loop;
    n := n + k;
  end loop;
  return n;
end $f$;
revoke all on function public.winback_tick() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('lena-winback') where exists (select 1 from cron.job where jobname = 'lena-winback');
    perform cron.schedule('lena-winback', '30 9 * * *', 'select public.winback_tick()');
  end if;
end $$;
