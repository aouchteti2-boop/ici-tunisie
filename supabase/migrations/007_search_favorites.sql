-- M04a : recherche de professionnels, profil public, favoris.
-- À exécuter dans Supabase > SQL Editor (après 001 à 006). Peut être exécuté plusieurs fois.

-- Lecture publique (utilisateurs connectés) des données NON sensibles d'un professionnel APPROUVÉ.
-- Le téléphone, l'e-mail, le nom du responsable et l'adresse précise ne sont jamais exposés.
drop policy if exists "zones: lecture publique des approuvés" on public.professional_areas;
create policy "zones: lecture publique des approuvés" on public.professional_areas
  for select to authenticated using (public.pro_is_approved(user_id));

drop policy if exists "catégories pro: lecture publique des approuvés" on public.professional_categories;
create policy "catégories pro: lecture publique des approuvés" on public.professional_categories
  for select to authenticated using (public.pro_is_approved(user_id));

drop policy if exists "portfolio: lecture publique des approuvés" on public.portfolio_items;
create policy "portfolio: lecture publique des approuvés" on public.portfolio_items
  for select to authenticated using (public.pro_is_approved(user_id));

drop policy if exists "horaires: lecture publique des approuvés" on public.availability_rules;
create policy "horaires: lecture publique des approuvés" on public.availability_rules
  for select to authenticated using (public.pro_is_approved(user_id));

drop policy if exists "services: lecture publique des actifs" on public.services;
create policy "services: lecture publique des actifs" on public.services
  for select to authenticated using (is_active and public.pro_is_approved(user_id));

-- Favoris
create table if not exists public.favorites (
  user_id uuid not null references public.profiles(id) on delete cascade,
  professional_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, professional_id)
);
alter table public.favorites enable row level security;
drop policy if exists "favoris: lecture par le propriétaire" on public.favorites;
create policy "favoris: lecture par le propriétaire" on public.favorites
  for select to authenticated using (auth.uid() = user_id);
drop policy if exists "favoris: ajout" on public.favorites;
create policy "favoris: ajout" on public.favorites
  for insert to authenticated
  with check (auth.uid() = user_id and user_id <> professional_id and public.pro_is_approved(professional_id));
drop policy if exists "favoris: suppression" on public.favorites;
create policy "favoris: suppression" on public.favorites
  for delete to authenticated using (auth.uid() = user_id);

-- Recherche (une seule fonction pour la liste, les filtres, la pagination et les favoris)
create or replace function public.search_professionals(
  p_ids uuid[] default null,
  p_q text default null,
  p_category uuid default null,
  p_subcategory uuid default null,
  p_governorate smallint default null,
  p_delegation integer default null,
  p_min_price numeric default null,
  p_max_price numeric default null,
  p_weekday smallint default null,
  p_limit integer default 20,
  p_offset integer default 0
) returns table (
  user_id uuid, business_name text, description text, photo_path text,
  governorate_id smallint, delegation_id integer, min_price numeric, services_count integer
)
language sql stable security definer set search_path = public as $$
  select p.user_id, p.business_name, p.description, p.photo_path, p.governorate_id, p.delegation_id,
         (select min(s.price) from services s
           where s.user_id = p.user_id and s.is_active and s.price is not null
             and (p_category is null or s.category_id = p_category)) as min_price,
         (select count(*)::integer from services s where s.user_id = p.user_id and s.is_active) as services_count
    from professional_profiles p
   where p.status = 'approved'
     and (p_ids is null or p.user_id = any(p_ids))
     and (p_category is null or exists (select 1 from professional_categories c
            where c.user_id = p.user_id and c.category_id = p_category))
     and (p_subcategory is null or exists (select 1 from services s
            where s.user_id = p.user_id and s.is_active and s.subcategory_id = p_subcategory))
     and (p_governorate is null or exists (select 1 from professional_areas a
            where a.user_id = p.user_id and a.governorate_id = p_governorate
              and (a.delegation_id is null or p_delegation is null or a.delegation_id = p_delegation)))
     and (p_weekday is null or exists (select 1 from availability_rules r
            where r.user_id = p.user_id and r.weekday = p_weekday))
     and ((p_min_price is null and p_max_price is null) or exists (select 1 from services s
            where s.user_id = p.user_id and s.is_active and s.price is not null
              and (p_category is null or s.category_id = p_category)
              and (p_min_price is null or s.price >= p_min_price)
              and (p_max_price is null or s.price <= p_max_price)))
     and (coalesce(p_q, '') = ''
          or p.business_name ilike '%' || p_q || '%'
          or coalesce(p.description, '') ilike '%' || p_q || '%'
          or exists (select 1 from services s
                      where s.user_id = p.user_id and s.is_active and s.title ilike '%' || p_q || '%'))
   order by p.business_name
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
$$;
revoke execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer) from public, anon;
grant execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer) to authenticated;
