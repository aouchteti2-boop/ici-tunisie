-- Photos des catégories (ajoutées depuis l'administration web). À exécuter après 016. Peut être relancé.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('category-images', 'category-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

drop policy if exists "photos catégories: envoi par l'administration" on storage.objects;
create policy "photos catégories: envoi par l'administration" on storage.objects
  for insert to authenticated with check (bucket_id = 'category-images' and public.admin_can('catalog'));
drop policy if exists "photos catégories: remplacement par l'administration" on storage.objects;
create policy "photos catégories: remplacement par l'administration" on storage.objects
  for update to authenticated using (bucket_id = 'category-images' and public.admin_can('catalog'));
drop policy if exists "photos catégories: suppression par l'administration" on storage.objects;
create policy "photos catégories: suppression par l'administration" on storage.objects
  for delete to authenticated using (bucket_id = 'category-images' and public.admin_can('catalog'));
drop policy if exists "photos catégories: lecture" on storage.objects;
create policy "photos catégories: lecture" on storage.objects
  for select to authenticated using (bucket_id = 'category-images');

create or replace function public.admin_set_category_image(p_id uuid, p_path text) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('catalog');
  if p_path is not null and p_path !~ '^[a-z0-9-]+/[A-Za-z0-9._-]+$' then raise exception 'Chemin invalide.'; end if;
  update categories set image_path = p_path where id = p_id;
  if not found then raise exception 'Catégorie introuvable.'; end if;
  perform public.admin_log(a, 'category_image', 'category', p_id::text, jsonb_build_object('path', p_path));
  return 'ok';
end $$;
revoke execute on function public.admin_set_category_image(uuid, text) from public, anon;
grant execute on function public.admin_set_category_image(uuid, text) to authenticated;

-- La liste admin renvoie aussi la photo
create or replace function public.admin_list_categories() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('catalog', false);
  return jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'slug', c.slug, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'icon', c.icon, 'image_path', c.image_path,
        'sort_order', c.sort_order, 'is_active', c.is_active,
        'pros', (select count(*) from professional_categories pc where pc.category_id = c.id),
        'documents', coalesce((select jsonb_agg(r.document_code) from category_document_requirements r where r.category_id = c.id), '[]'::jsonb),
        'subcategories', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name_fr', s.name_fr, 'name_ar', s.name_ar,
                            'sort_order', s.sort_order, 'is_active', s.is_active) order by s.sort_order, s.name_fr)
                            from subcategories s where s.category_id = c.id), '[]'::jsonb)
      ) order by c.sort_order, c.name_fr) from categories c), '[]'::jsonb),
    'document_types', coalesce((select jsonb_agg(to_jsonb(d) order by d.sort_order) from document_types d), '[]'::jsonb)
  );
end $$;
