-- Comptes de test de l'aperçu (client, commerçant, société, livreur) pour les captures automatiques.
-- Appelable uniquement par le serveur (fonction mk-test-session). Boutique et société restent « en attente » :
-- elles n'apparaissent pas au public et ne reçoivent aucune vraie commande.
create or replace function public.mk_test_user_id(p_email text) returns uuid language sql stable security definer set search_path = public as $$
  select id from auth.users where email = lower(p_email) and email like 'test.%@lena.tn'
$$;
revoke all on function public.mk_test_user_id(text) from public, anon, authenticated;
grant execute on function public.mk_test_user_id(text) to service_role;

create or replace function public.mk_test_setup(p_user uuid, p_role text) returns void language plpgsql security definer set search_path = mk, public as $$
declare n text := case p_role when 'client' then '1' when 'merchant' then '2' when 'company' then '3' else '4' end;
        co uuid; owner uuid;
begin
  if not exists (select 1 from auth.users where id = p_user and email like 'test.%@lena.tn') then raise exception 'Compte de test seulement.'; end if;
  insert into mk.accounts (user_id, full_name, phone, phone8, phone_verified_at, language)
  values (p_user, 'Test ' || initcap(p_role) || ' (aperçu)', '9999000' || n, '9999000' || n, now(), 'fr')
  on conflict (user_id) do update set phone_verified_at = coalesce(mk.accounts.phone_verified_at, now());
  if p_role = 'client' and not exists (select 1 from mk.addresses where user_id = p_user) then
    insert into mk.addresses (user_id, label, address, city, governorate, is_default) values (p_user, 'Maison', 'Rue du Test 1', 'Tunis', 'Tunis', true);
  elsif p_role = 'merchant' and not exists (select 1 from mk.merchants where owner_id = p_user) then
    insert into mk.merchants (owner_id, name, description, phone, governorate, status)
    values (p_user, 'Boutique Test (aperçu)', 'Compte de test LENA', '99990002', 'Tunis', 'pending');
  elsif p_role = 'company' and not exists (select 1 from mk.companies where owner_id = p_user) then
    insert into mk.companies (owner_id, name, phone, address, governorates, status)
    values (p_user, 'Société Test (aperçu)', '99990003', 'Tunis', array['Tunis'], 'pending') returning id into co;
    insert into mk.company_members (company_id, user_id, role, name, phone) values (co, p_user, 'manager', 'Test Société', '99990003')
      on conflict (company_id, user_id) do nothing;
  elsif p_role = 'driver' then
    select c.id into co from mk.companies c join auth.users u on u.id = c.owner_id where u.email = 'test.company@lena.tn';
    if co is null then raise exception 'Créez d''abord la société de test.'; end if;
    insert into mk.company_members (company_id, user_id, role, name, phone, vehicle) values (co, p_user, 'driver', 'Test Livreur', '99990004', 'Moto')
      on conflict (company_id, user_id) do nothing;
  end if;
end $$;
revoke all on function public.mk_test_setup(uuid, text) from public, anon, authenticated;
grant execute on function public.mk_test_setup(uuid, text) to service_role;
