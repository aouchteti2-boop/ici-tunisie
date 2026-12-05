-- 089 : page publique de chaque boutique (lena.tn/s/<adresse>), visible sans compte.
-- Ajoute une adresse courte (slug) unique par boutique, et des fonctions de lecture publiques
-- qui ne renvoient que des informations déjà visibles dans l'app (pas de téléphone, pas de clients).

alter table public.professional_profiles add column if not exists slug text;
create unique index if not exists professional_profiles_slug_key on public.professional_profiles (slug) where slug is not null;

create or replace function public.slugify(p text)
returns text language sql immutable set search_path = public as $f$
  select nullif(trim(both '-' from regexp_replace(lower(translate(coalesce(p, ''),
    'àâäáãåçéèêëíìîïñóòôöõúùûüýÿÀÂÄÁÃÅÇÉÈÊËÍÌÎÏÑÓÒÔÖÕÚÙÛÜÝ', 'aaaaaaceeeeiiiinooooouuuuyyaaaaaaceeeeiiiinooooouuuuy')), '[^a-z0-9]+', '-', 'g')), '')
$f$;

create or replace function public.shop_slug_assign(p_id uuid, p_name text)
returns text language plpgsql security definer set search_path = public as $f$
declare base text := left(coalesce(public.slugify(p_name), 'boutique'), 40); s text := base; i int := 0;
begin
  base := trim(both '-' from base);
  if length(base) < 3 then base := 'boutique-' || left(replace(p_id::text, '-', ''), 6); end if;
  s := base;
  while exists (select 1 from public.professional_profiles where slug = s and user_id <> p_id)
        or s in ('app', 'admin', 'download', 'assets', 'lena', 'api', 's') loop
    i := i + 1;
    s := base || '-' || case when i < 5 then i::text else left(md5(p_id::text || i), 4) end;
  end loop;
  return s;
end $f$;

create or replace function public.trg_shop_slug()
returns trigger language plpgsql security definer set search_path = public as $f$
begin
  if new.account_kind = 'commerce' and new.slug is null and coalesce(btrim(new.business_name), '') <> '' then
    new.slug := public.shop_slug_assign(new.user_id, new.business_name);
  end if;
  return new;
end $f$;
drop trigger if exists shop_slug on public.professional_profiles;
create trigger shop_slug before insert or update of business_name, account_kind, slug on public.professional_profiles
  for each row execute function public.trg_shop_slug();
revoke all on function public.trg_shop_slug() from public, anon, authenticated;
revoke all on function public.shop_slug_assign(uuid, text) from public, anon, authenticated;

-- Adresses pour les boutiques existantes (sans changer autre chose)
do $$
declare r record;
begin
  for r in select user_id, business_name from public.professional_profiles
            where account_kind = 'commerce' and slug is null and coalesce(btrim(business_name), '') <> ''
            order by created_at loop
    update public.professional_profiles set slug = public.shop_slug_assign(r.user_id, r.business_name) where user_id = r.user_id;
  end loop;
end $$;

-- Page publique d'une boutique
create or replace function public.public_shop(p_slug text)
returns jsonb language plpgsql stable security definer set search_path = public as $f$
declare pp public.professional_profiles; res jsonb;
begin
  select * into pp from public.professional_profiles where slug = lower(btrim(p_slug)) and account_kind = 'commerce';
  if pp.user_id is null or not public.pro_is_public_commerce(pp.user_id) then return null; end if;
  select jsonb_build_object(
    'id', pp.user_id, 'slug', pp.slug, 'name', pp.business_name, 'description', pp.description,
    'activity', pp.activity_type, 'address', pp.address_text,
    'governorate', (select name_fr from public.governorates where id = pp.governorate_id),
    'governorate_ar', (select name_ar from public.governorates where id = pp.governorate_id),
    'photo_path', pp.photo_path, 'cover_path', pp.cover_path,
    'lat', pp.latitude, 'lng', pp.longitude,
    'accepts_bookings', coalesce(pp.accepts_bookings, false),
    'delivery', coalesce((select enabled from public.commerce_delivery_settings where commerce_id = pp.user_id), false),
    'rating', (select round(avg(rating)::numeric, 1) from public.commerce_reviews where commerce_id = pp.user_id and not coalesce(is_hidden, false)),
    'reviews_count', (select count(*) from public.commerce_reviews where commerce_id = pp.user_id and not coalesce(is_hidden, false)),
    'products', coalesce((select jsonb_agg(x order by x->>'sort') from (
        select jsonb_build_object('title', title, 'price', price, 'image_path', image_path,
                                  'in_stock', stock is null or stock > 0,
                                  'sort', to_char(9999999999 - extract(epoch from created_at), 'FM0000000000')) x
          from public.commerce_products
         where commerce_id = pp.user_id and is_active and deleted_at is null
           and coalesce(partner_status, 'accepted') <> 'pending'
         order by (stock is null or stock > 0) desc, created_at desc limit 48) t), '[]'::jsonb),
    'reviews', coalesce((select jsonb_agg(jsonb_build_object('rating', rating, 'comment', comment, 'date', created_at::date) order by created_at desc)
        from (select rating, comment, created_at from public.commerce_reviews
               where commerce_id = pp.user_id and not coalesce(is_hidden, false) and coalesce(btrim(comment), '') <> ''
               order by created_at desc limit 6) r), '[]'::jsonb)
  ) into res;
  return res;
end $f$;

-- Liste des boutiques publiques (pages statiques pour les aperçus WhatsApp / Facebook et le plan du site)
create or replace function public.public_shops_index()
returns table (slug text, name text, description text, photo_path text, cover_path text, governorate text, updated_at timestamptz)
language sql stable security definer set search_path = public as $f$
  select pp.slug, pp.business_name, left(pp.description, 300), pp.photo_path, pp.cover_path,
         (select name_fr from public.governorates where id = pp.governorate_id), pp.updated_at
    from public.professional_profiles pp
   where pp.account_kind = 'commerce' and pp.slug is not null and public.pro_is_public_commerce(pp.user_id)
   order by pp.business_name
$f$;

grant execute on function public.public_shop(text) to anon, authenticated;
grant execute on function public.public_shops_index() to anon, authenticated;
grant execute on function public.slugify(text) to anon, authenticated;

-- Pour le commerçant : son adresse publique, et la possibilité de la choisir
create or replace function public.my_shop_link()
returns jsonb language sql stable security definer set search_path = public as $f$
  select jsonb_build_object('slug', slug, 'url', 'https://lena.tn/s/' || slug, 'public', public.pro_is_public_commerce(user_id),
                            'name', business_name)
    from public.professional_profiles where user_id = auth.uid() and account_kind = 'commerce'
$f$;
revoke all on function public.my_shop_link() from public, anon;
grant execute on function public.my_shop_link() to authenticated;

create or replace function public.commerce_set_slug(p_slug text)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare s text := public.slugify(p_slug); me uuid := auth.uid();
begin
  if not exists (select 1 from public.professional_profiles where user_id = me and account_kind = 'commerce') then
    raise exception 'Réservé aux boutiques.';
  end if;
  if not exists (select 1 from public.professional_profiles where user_id = me and status = 'approved') then
    raise exception 'Disponible une fois votre boutique validée.';
  end if;
  if s is null or length(s) < 3 or length(s) > 40 then raise exception 'Adresse trop courte ou trop longue (3 à 40 caractères).'; end if;
  if s in ('app', 'admin', 'download', 'assets', 'lena', 'api', 's') then raise exception 'Cette adresse est réservée.'; end if;
  if exists (select 1 from public.professional_profiles where slug = s and user_id <> me) then raise exception 'Cette adresse est déjà prise.'; end if;
  update public.professional_profiles set slug = s where user_id = me;
  return public.my_shop_link();
end $f$;
revoke all on function public.commerce_set_slug(text) from public, anon;
grant execute on function public.commerce_set_slug(text) to authenticated;
