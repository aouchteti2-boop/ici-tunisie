-- Nouvelle app LENA : les sociétés de livraison sont créées uniquement par l'administration LENA.
-- Personne (commerçant ou client) ne peut plus inscrire sa propre société.
revoke all on function public.mk_company_register(text, text, text, text, jsonb, text[], jsonb) from public, anon, authenticated;

create or replace function public.mk_admin_company_save(p_id uuid, p_owner_email text, p_name text, p_phone text, p_email text,
  p_address text, p_governorates text[], p_price numeric) returns uuid language plpgsql security definer set search_path = mk, public as $$
declare cid uuid; owner uuid;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 or mk.phone8(p_phone) is null then raise exception 'Nom et téléphone obligatoires.'; end if;
  if coalesce(p_price, 0) <= 0 then raise exception 'Prix de livraison obligatoire.'; end if;
  if p_id is null then
    select id into owner from auth.users where lower(email) = lower(btrim(coalesce(p_owner_email, ''))) and deleted_at is null;
    if owner is null then raise exception 'Aucun compte avec cet e-mail : le responsable doit d''abord créer son compte dans l''application.'; end if;
    if exists (select 1 from mk.companies where owner_id = owner) then raise exception 'Ce compte gère déjà une société de livraison.'; end if;
    insert into mk.companies (owner_id, name, phone, email, address, governorates, prices, status)
    values (owner, btrim(p_name), btrim(p_phone), nullif(btrim(coalesce(p_email, '')), ''), p_address, coalesce(p_governorates, '{}'),
            jsonb_build_object('default', p_price), 'approved')
    returning id into cid;
    insert into mk.company_members (company_id, user_id, role, name, phone) values (cid, owner, 'manager', btrim(p_name), btrim(p_phone))
    on conflict do nothing;
    insert into mk.review_events (target, target_id, status, note, by_user) values ('company', cid, 'approved', 'Créée par LENA', auth.uid());
    perform mk.notify(owner, 'company_review', jsonb_build_object('status', 'approved', 'note', 'Votre société a été créée par LENA.'));
  else
    update mk.companies set name = btrim(p_name), phone = btrim(p_phone), email = nullif(btrim(coalesce(p_email, '')), ''), address = p_address,
      governorates = coalesce(p_governorates, '{}'), prices = prices || jsonb_build_object('default', p_price), updated_at = now()
     where id = p_id returning id into cid;
    if cid is null then raise exception 'Société introuvable.'; end if;
  end if;
  perform public.admin_log(auth.uid(), 'mk_company_save', 'mk_company', cid::text, jsonb_build_object('name', p_name));
  return cid;
end $$;
revoke all on function public.mk_admin_company_save(uuid, text, text, text, text, text, text[], numeric) from public, anon;
grant execute on function public.mk_admin_company_save(uuid, text, text, text, text, text, text[], numeric) to authenticated;
