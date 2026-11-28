-- 042 — « Disponible maintenant » jusqu'à 24 heures (au lieu de 12)
-- Peut être relancé sans risque.
create or replace function public.set_available_now(p_hours integer) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); until_at timestamptz;
begin
  if uid is null or not exists (select 1 from professional_profiles where user_id = uid) then
    raise exception 'Réservé aux professionnels.';
  end if;
  if coalesce(p_hours, 0) <= 0 then
    delete from pro_available_now where user_id = uid;
    return null;
  end if;
  until_at := now() + make_interval(hours => least(p_hours, 24));
  insert into pro_available_now (user_id, until_at) values (uid, until_at)
  on conflict (user_id) do update set until_at = excluded.until_at;
  return until_at;
end $$;
revoke execute on function public.set_available_now(integer) from public, anon;
grant execute on function public.set_available_now(integer) to authenticated;
