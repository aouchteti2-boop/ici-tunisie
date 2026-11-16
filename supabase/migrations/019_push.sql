-- Notifications push (Firebase) : le téléphone sonne même quand l'application est fermée.
-- À exécuter après 018. Peut être relancé.

-- 1. Téléphones des utilisateurs (un « jeton » Firebase par téléphone)
create table if not exists public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  platform text,
  updated_at timestamptz not null default now()
);
create index if not exists device_tokens_user_idx on public.device_tokens (user_id);
alter table public.device_tokens enable row level security;  -- pas d'accès direct : seulement via les fonctions

create or replace function public.register_device(p_token text, p_platform text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or coalesce(length(p_token), 0) < 20 or length(p_token) > 4096 then return; end if;
  insert into device_tokens (token, user_id, platform, updated_at) values (p_token, auth.uid(), left(p_platform, 20), now())
  on conflict (token) do update set user_id = auth.uid(), platform = excluded.platform, updated_at = now();
end $$;

create or replace function public.unregister_device(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from device_tokens where token = p_token and user_id = auth.uid()
$$;
revoke execute on function public.register_device(text, text) from public, anon;
revoke execute on function public.unregister_device(text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;
grant execute on function public.unregister_device(text) to authenticated;

-- 2. Réglages de l'envoi (adresse de la fonction « push » et mot secret). Aucun accès depuis l'application.
create table if not exists public.push_config (
  id integer primary key default 1 check (id = 1),
  function_url text,
  secret text
);
alter table public.push_config enable row level security;

-- 3. À chaque nouvelle notification, le serveur demande à la fonction « push » d'envoyer le message au téléphone
create extension if not exists pg_net with schema extensions;

create or replace function public.trg_send_push() returns trigger
language plpgsql security definer set search_path = public as $$
declare c push_config%rowtype;
begin
  select * into c from push_config where id = 1;
  if c.function_url is null or c.secret is null then return new; end if;
  if not exists (select 1 from device_tokens where user_id = new.user_id) then return new; end if;
  perform net.http_post(
    url := c.function_url,
    body := jsonb_build_object('notification_id', new.id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret),
    timeout_milliseconds := 5000
  );
  return new;
exception when others then
  return new;  -- l'envoi du push ne doit jamais bloquer la notification
end $$;
drop trigger if exists send_push_trg on public.notifications;
create trigger send_push_trg after insert on public.notifications
  for each row execute function public.trg_send_push();
