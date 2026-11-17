-- Push : ajoute la clé « anon » dans l'appel à la fonction push (sinon Supabase répond 401).
-- À exécuter après 019. Peut être relancé.
-- Remplacer COLLER_ICI_LA_CLE_ANON par la clé « anon » (elle commence par eyJ...).

alter table public.push_config add column if not exists auth_key text;
update public.push_config set auth_key = 'COLLER_ICI_LA_CLE_ANON' where id = 1;

create or replace function public.trg_send_push() returns trigger
language plpgsql security definer set search_path = public as $$
declare c push_config%rowtype; h jsonb;
begin
  select * into c from push_config where id = 1;
  if c.function_url is null or c.secret is null then return new; end if;
  if not exists (select 1 from device_tokens where user_id = new.user_id) then return new; end if;
  h := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret);
  if c.auth_key is not null and c.auth_key like 'eyJ%' then
    h := h || jsonb_build_object('Authorization', 'Bearer ' || c.auth_key, 'apikey', c.auth_key);
  end if;
  perform net.http_post(
    url := c.function_url,
    body := jsonb_build_object('notification_id', new.id),
    headers := h,
    timeout_milliseconds := 5000
  );
  return new;
exception when others then
  return new;  -- l'envoi du push ne doit jamais bloquer la notification
end $$;
