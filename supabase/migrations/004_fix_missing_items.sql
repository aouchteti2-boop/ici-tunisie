-- Correctif : fonction pro_missing_items avec types explicites (déjà exécuté dans Supabase le 11/11/2026).
-- Sert à garder le dépôt GitHub identique à la base. Ne pas ré-exécuter si 003 a été corrigé.

-- Liste de ce qui manque encore (fonction interne)
create or replace function public.pro_missing_items(uid uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare
  p professional_profiles;
  m text[] := '{}';
  d record;
begin
  select * into p from professional_profiles where user_id = uid;
  if not found then return array['profile']; end if;
  if coalesce(trim(p.business_name), '') = '' then m := m || 'business_name'::text; end if;
  if coalesce(trim(p.manager_name), '') = '' then m := m || 'manager_name'::text; end if;
  if p.phone is null then m := m || 'phone'::text; end if;
  if coalesce(trim(p.email), '') = '' then m := m || 'email'::text; end if;
  if coalesce(trim(p.description), '') = '' then m := m || 'description'::text; end if;
  if p.governorate_id is null or p.delegation_id is null or coalesce(trim(p.address_text), '') = '' then
    m := m || 'address'::text;
  end if;
  if not exists (select 1 from professional_categories where user_id = uid) then m := m || 'categories'::text; end if;
  if not exists (select 1 from professional_areas where user_id = uid) then m := m || 'areas'::text; end if;
  for d in
    select dt.code from document_types dt
     where dt.required_by_default
        or exists (select 1 from category_document_requirements r
                     join professional_categories pc on pc.category_id = r.category_id and pc.user_id = uid
                    where r.document_code = dt.code)
  loop
    if not exists (select 1 from professional_documents x
                    where x.user_id = uid and x.type_code = d.code and x.status <> 'rejected') then
      m := m || ('doc:' || d.code);
    end if;
  end loop;
  return m;
end $$;
