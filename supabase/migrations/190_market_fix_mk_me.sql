-- Correctif : la migration 176 (équipe) a réécrit mk_me à partir d'une ancienne version et a perdu des champs
-- ajoutés par 140, 141, 149, 150, 151 et 152. Conséquence : l'app redemandait sans cesse d'accepter les conditions,
-- et ne voyait plus la fermeture temporaire, le type de vendeur, le blocage ni le code admin.
create or replace function public.mk_me() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'account', (select to_jsonb(a) - 'phone8' from mk.accounts a where a.user_id = auth.uid()),
    'addresses', (select coalesce(jsonb_agg(to_jsonb(x) order by x.is_default desc, x.created_at), '[]') from mk.addresses x where x.user_id = auth.uid()),
    'merchant', coalesce(
      (select jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'verification', m.verification, 'review_note', m.review_note,
                   'subscribed_until', m.subscribed_until, 'terms_version', m.terms_version, 'kind', m.kind,
                   'upgrade_request', m.upgrade_request - 'doc_path', 'block_kind', m.block_kind, 'block_note', m.block_note,
                   'individual_terms_version', m.individual_terms_version, 'closed_until', m.closed_until, 'closed_note', m.closed_note)
         from mk.merchants m where m.owner_id = auth.uid()),
      (select jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'verification', m.verification, 'member_role', mm.role,
                   'kind', m.kind, 'closed_until', m.closed_until, 'closed_note', m.closed_note, 'block_kind', m.block_kind)
         from mk.merchant_members mm join mk.merchants m on m.id = mm.merchant_id
        where mm.user_id = auth.uid() and mm.active order by mm.created_at limit 1)),
    'company', (select jsonb_build_object('id', c.id, 'name', c.name, 'status', c.status, 'review_note', c.review_note, 'terms_version', c.terms_version)
                  from mk.companies c where c.id = mk.my_company('manager')),
    'driver', (select jsonb_build_object('company_id', c.id, 'company', c.name) from mk.company_members cm join mk.companies c on c.id = cm.company_id
                where cm.user_id = auth.uid() and cm.role = 'driver' and cm.active and c.status = 'approved' limit 1),
    'admin', mk.is_admin(),
    'staff', public.mk_my_staff(),
    'admin_needs_code', (not mk.aal_ok()) and (public.admin_role_any() is not null or exists (select 1 from mk.staff where user_id = auth.uid())))
$$;
grant execute on function public.mk_me() to authenticated;
