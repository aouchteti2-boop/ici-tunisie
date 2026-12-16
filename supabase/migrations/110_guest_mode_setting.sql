-- 110 : réglage du mode invité (éteint). Lu par l'app avant toute connexion.
insert into public.app_settings (key, value)
values ('guest_mode', '{"enabled": false, "max_open": 3, "max_per_day": 5}'::jsonb)
on conflict (key) do nothing;

create or replace function public.guest_mode_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select value from app_settings where key = 'guest_mode'),
                  '{"enabled": false, "max_open": 3, "max_per_day": 5}'::jsonb)
$$;
revoke all on function public.guest_mode_settings() from public;
grant execute on function public.guest_mode_settings() to anon, authenticated;
