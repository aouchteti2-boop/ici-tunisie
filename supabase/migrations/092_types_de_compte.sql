-- 092 : type de compte depuis le tableau de bord admin : client, livreur, pro (services) ou commerçant.
-- « Pro » et « commerçant » sont tous deux des comptes professionnels ; seul account_kind change.

-- Liste des utilisateurs : type de fiche pro, et filtres Livreurs / Pros / Commerçants
create or replace function public.admin_list_users(p_role text default null, p_q text default null, p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('users', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select p.id, u.email, p.first_name, p.last_name, p.phone, p.role, p.is_active, p.created_at,
           u.last_sign_in_at, pp.business_name, pp.status as pro_status, pp.account_kind
      from profiles p join auth.users u on u.id = p.id
      left join professional_profiles pp on pp.user_id = p.id
     where (coalesce(p_role, '') = '' or p.role::text = p_role
            or (p_role = 'admins' and p.role::text in ('admin_main', 'admin_validation', 'admin_ops', 'admin_finance', 'support'))
            or (p_role in ('service', 'commerce') and p.role::text = 'professional' and pp.account_kind = p_role))
       and (coalesce(p_q, '') = '' or u.email ilike '%' || p_q || '%' or p.phone ilike '%' || p_q || '%'
            or p.first_name ilike '%' || p_q || '%' or p.last_name ilike '%' || p_q || '%'
            or pp.business_name ilike '%' || p_q || '%')
     order by p.created_at desc
     limit 100 offset greatest(coalesce(p_offset, 0), 0)) x), '[]'::jsonb);
end $$;

-- Changer le type de compte : client | driver | service (pro) | commerce (commerçant)
create or replace function public.admin_set_account_type(p_user uuid, p_type text)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid := auth.uid(); cur text; kind text;
begin
  if a is null or not public.admin_can('admins') then raise exception 'Accès refusé.'; end if;
  if p_type not in ('client', 'driver', 'service', 'commerce') then raise exception 'Type de compte invalide.'; end if;
  if p_user = a then raise exception 'Vous ne pouvez pas changer votre propre rôle.'; end if;
  select role::text into cur from profiles where id = p_user;
  if cur is null then raise exception 'Utilisateur introuvable.'; end if;

  if p_type in ('client', 'driver') then
    return public.admin_set_user_role(p_user, p_type);
  end if;

  -- Pro ou commerçant : d'abord un compte professionnel (fiche à re-valider), puis le bon type de fiche
  if cur <> 'professional' then
    perform public.admin_set_user_role(p_user, 'professional');
  end if;
  select account_kind into kind from professional_profiles where user_id = p_user;
  if kind is distinct from p_type then
    update professional_profiles set account_kind = p_type, updated_at = now() where user_id = p_user;
    if cur = 'professional' then
      perform public.notify(p_user, 'role_changed', jsonb_build_object('from', coalesce(kind, 'service'), 'to', p_type));
    end if;
    perform public.admin_log(a, 'user_role', 'user', p_user::text, jsonb_build_object('kind_from', kind, 'kind_to', p_type));
  end if;
  return 'ok';
end $$;
revoke all on function public.admin_set_account_type(uuid, text) from public, anon;
grant execute on function public.admin_set_account_type(uuid, text) to authenticated;
