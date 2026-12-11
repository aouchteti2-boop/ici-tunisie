-- Profil complété aussi pour les clients (nom, téléphone, 7ouma, adresse) ; jamais pour les admins
do $$
declare d text; old text := $x$  else
    return null;
  end if;$x$;
begin
  select pg_get_functiondef('public.my_profile_completion'::regproc) into d;
  if position('client_name' in d) > 0 then return; end if;
  if position(old in d) = 0 then raise exception 'my_profile_completion : motif introuvable'; end if;
  d := replace(d, old, $b$  elsif pr.role = 'client' then
    items := jsonb_build_array(
      jsonb_build_object('key', 'client_name', 'done', length(btrim(coalesce(pr.first_name, ''))) >= 2 and length(btrim(coalesce(pr.last_name, ''))) >= 2),
      jsonb_build_object('key', 'phone', 'done', length(btrim(coalesce(pr.phone, ''))) >= 8),
      jsonb_build_object('key', 'client_zone', 'done', exists (select 1 from client_zones where user_id = me)),
      jsonb_build_object('key', 'client_address', 'done', exists (select 1 from addresses where user_id = me)));
  else
    return null;
  end if;$b$);
  execute d;
end $$;
