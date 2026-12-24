-- LENA Studio : logo et photo de couverture de la boutique, modifiables depuis le Studio (téléphone ou ordinateur).
-- Lecture : appel sans argument. Les images doivent être dans le dossier du propriétaire (mk-public/<uid>/…).
create or replace function public.mk_merchant_branding(p_logo text default null, p_cover text default null,
  p_clear_logo boolean default false, p_clear_cover boolean default false)
returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1 for update;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  if (p_logo is not null and (p_logo not like auth.uid()::text || '/%' or p_logo ~ '\.\.' or length(p_logo) > 300))
     or (p_cover is not null and (p_cover not like auth.uid()::text || '/%' or p_cover ~ '\.\.' or length(p_cover) > 300)) then
    raise exception 'Image invalide.';
  end if;
  if p_logo is not null or p_cover is not null or p_clear_logo or p_clear_cover then
    update mk.merchants set
      logo_path = case when p_clear_logo then null else coalesce(p_logo, logo_path) end,
      cover_path = case when p_clear_cover then null else coalesce(p_cover, cover_path) end,
      updated_at = now()
     where id = m.id
     returning * into m;
  end if;
  return jsonb_build_object('logo', m.logo_path, 'cover', m.cover_path);
end $$;
revoke all on function public.mk_merchant_branding(text, text, boolean, boolean) from public, anon;
grant execute on function public.mk_merchant_branding(text, text, boolean, boolean) to authenticated;
