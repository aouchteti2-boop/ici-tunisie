-- 157 · Fiche produit complète
--   Chaque catégorie a ses champs (obligatoires *) et ses « points à vérifier » pour le client.
--   Un produit en ligne doit avoir : tous les champs obligatoires, une description d'au moins N caractères, au moins N photos.
--   Le client voit la fiche complète + ce qu'il doit vérifier à la réception.

alter table mk.categories add column if not exists fields jsonb not null default '[]';
alter table mk.categories add column if not exists checks jsonb not null default '[]';
alter table mk.categories add column if not exists min_photos int not null default 2;
alter table mk.categories add column if not exists min_desc int not null default 30;

create or replace function mk.tmp157_f(k text, fr text, ar text, en text, req boolean default true) returns jsonb language sql immutable as $$
  select jsonb_build_object('k', k, 'fr', fr, 'ar', ar, 'en', en, 'req', req) $$;
create or replace function mk.tmp157_c(fr text, ar text, en text) returns jsonb language sql immutable as $$
  select jsonb_build_object('fr', fr, 'ar', ar, 'en', en) $$;

-- Valeurs de départ (seulement si l'admin n'a encore rien mis)
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('material', 'Matière', 'القماش', 'Material'), mk.tmp157_f('sizes', 'Tailles disponibles', 'القياسات', 'Available sizes'),
    mk.tmp157_f('color', 'Couleur', 'اللون', 'Color'), mk.tmp157_f('fit', 'Coupe', 'القصّة', 'Fit', false), mk.tmp157_f('care', 'Entretien / lavage', 'التنظيف', 'Care', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('La taille correspond au guide des tailles', 'القياس كيف جدول القياسات', 'Size matches the size guide'),
    mk.tmp157_c('La matière et les coutures (pas de fil qui sort, pas de trou)', 'القماش والخياطة (ما فماش خيط خارج ولا ثقب)', 'Fabric and seams (no loose threads, no holes)'),
    mk.tmp157_c('La couleur est la même que sur la photo', 'اللون كيف التصويرة', 'Color matches the photo'),
    mk.tmp157_c('Pas de tache ni d''odeur', 'ما فماش تبقيعة ولا ريحة', 'No stains or smell'))
 where slug = 'fashion' and fields = '[]';
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('size', 'Pointures disponibles', 'النمر', 'Available sizes'), mk.tmp157_f('material', 'Matière (dessus / semelle)', 'المادة (الفوق / الصمّالة)', 'Material (upper / sole)'),
    mk.tmp157_f('color', 'Couleur', 'اللون', 'Color'), mk.tmp157_f('brand', 'Marque', 'الماركة', 'Brand', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('La pointure est la bonne (essayez les deux)', 'النمرة صحيحة (جرّب الزوز)', 'Right size (try both shoes)'),
    mk.tmp157_c('Les deux chaussures sont identiques', 'الزوز صبابط كيف كيف', 'Both shoes are identical'),
    mk.tmp157_c('La semelle est bien collée, pas de colle qui dépasse', 'الصمّالة ملصوقة مليح', 'Sole is well glued'),
    mk.tmp157_c('Pas de rayure ni de pli sur le cuir', 'ما فماش تخدّش ولا تكسير في الجلد', 'No scratches or creases'))
 where slug = 'shoes' and fields = '[]';
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('brand', 'Marque', 'الماركة', 'Brand'), mk.tmp157_f('volume', 'Contenance (ml / g)', 'الكمية (ml / g)', 'Volume (ml / g)'),
    mk.tmp157_f('expiry', 'Date d''expiration', 'تاريخ انتهاء الصلوحية', 'Expiry date'), mk.tmp157_f('skin', 'Type de peau / usage', 'نوع البشرة / الاستعمال', 'Skin type / use', false),
    mk.tmp157_f('origin', 'Origine', 'المصدر', 'Origin', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('La date d''expiration n''est pas passée', 'تاريخ الصلوحية ما فاتش', 'Not expired'),
    mk.tmp157_c('L''emballage est scellé, jamais ouvert', 'العلبة مسكّرة وما تحلّتش', 'Packaging sealed, never opened'),
    mk.tmp157_c('Le numéro de lot est sur la boîte et le produit', 'نمرة اللوت موجودة على العلبة والمنتوج', 'Batch number on box and product'),
    mk.tmp157_c('Odeur et texture normales', 'الريحة والملمس عاديين', 'Normal smell and texture'))
 where slug = 'beauty' and fields = '[]';
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('brand', 'Marque', 'الماركة', 'Brand'), mk.tmp157_f('model', 'Modèle exact', 'الموديل بالضبط', 'Exact model'),
    mk.tmp157_f('capacity', 'Mémoire / capacité / puissance', 'الذاكرة / السعة / القوة', 'Memory / capacity / power'),
    mk.tmp157_f('included', 'Accessoires inclus', 'الأكسسوارات اللي معاه', 'Included accessories'),
    mk.tmp157_f('warranty', 'Garantie', 'الضمان', 'Warranty'), mk.tmp157_f('serial', 'IMEI / n° de série', 'IMEI / النمرة التسلسلية', 'IMEI / serial number', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('L''appareil s''allume et fonctionne', 'الجهاز يشعل ويخدم', 'Device turns on and works'),
    mk.tmp157_c('Tous les accessoires annoncés sont là (chargeur, câble…)', 'الأكسسوارات الكل موجودين (شارجور، كابل…)', 'All listed accessories are there (charger, cable…)'),
    mk.tmp157_c('Le numéro de série / IMEI est le même sur la boîte et l''appareil', 'نمرة السيري / IMEI كيف كيف على العلبة والجهاز', 'Serial / IMEI matches box and device'),
    mk.tmp157_c('Pas de rayure, de choc ni d''écran cassé', 'ما فماش تخدّش ولا ضربة ولا شاشة مكسّرة', 'No scratches, dents or cracked screen'),
    mk.tmp157_c('Le bon de garantie est fourni', 'ورقة الضمان موجودة', 'Warranty card is provided'))
 where slug = 'electronics' and fields = '[]';
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('material', 'Matière', 'المادة', 'Material'), mk.tmp157_f('dimensions', 'Dimensions (L × l × h)', 'القياسات (طول × عرض × علو)', 'Dimensions (L × W × H)'),
    mk.tmp157_f('color', 'Couleur', 'اللون', 'Color', false), mk.tmp157_f('assembly', 'Montage nécessaire ?', 'يلزمو تركيب؟', 'Assembly needed?', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('Les dimensions sont les bonnes', 'القياسات صحيحة', 'Dimensions are right'),
    mk.tmp157_c('Rien de cassé, fêlé ou rayé', 'حتى شي مكسور ولا مشقوق ولا مخدّش', 'Nothing broken, cracked or scratched'),
    mk.tmp157_c('Toutes les pièces et vis pour le montage sont là', 'القطع والبراغي الكل موجودين', 'All parts and screws are there'))
 where slug = 'home' and fields = '[]';
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('age', 'Âge conseillé', 'العمر المناسب', 'Recommended age'), mk.tmp157_f('material', 'Matière', 'المادة', 'Material'),
    mk.tmp157_f('safety', 'Norme de sécurité (CE…)', 'معيار السلامة (CE…)', 'Safety standard (CE…)', false), mk.tmp157_f('sizes', 'Tailles', 'القياسات', 'Sizes', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('L''âge indiqué convient à l''enfant', 'العمر المكتوب يناسب الصغير', 'Age fits the child'),
    mk.tmp157_c('Pas de petite pièce qui se détache, pas de bord coupant', 'ما فماش قطعة صغيرة تتنحّى ولا حاشية تجرح', 'No loose small parts or sharp edges'),
    mk.tmp157_c('Le marquage de sécurité (CE) est sur l''emballage', 'علامة السلامة (CE) موجودة على العلبة', 'Safety mark (CE) on the packaging'))
 where slug = 'kids' and fields = '[]';
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('weight', 'Poids / quantité', 'الوزن / الكمية', 'Weight / quantity'), mk.tmp157_f('expiry', 'Date limite de consommation', 'آخر أجل للاستهلاك', 'Best before'),
    mk.tmp157_f('ingredients', 'Ingrédients / allergènes', 'المكوّنات / الحساسية', 'Ingredients / allergens'), mk.tmp157_f('origin', 'Origine', 'المصدر', 'Origin', false),
    mk.tmp157_f('storage', 'Conservation', 'طريقة الحفظ', 'Storage', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('La date limite n''est pas passée', 'آخر أجل ما فاتش', 'Not past the date'),
    mk.tmp157_c('L''emballage est fermé et pas gonflé', 'العلبة مسكّرة وموش منفوخة', 'Packaging closed and not swollen'),
    mk.tmp157_c('Le poids correspond à l''annonce', 'الوزن كيف المكتوب', 'Weight matches the listing'))
 where slug = 'food' and fields = '[]';
update mk.categories set fields = jsonb_build_array(
    mk.tmp157_f('brand', 'Marque', 'الماركة', 'Brand', false), mk.tmp157_f('model', 'Modèle / référence', 'الموديل / المرجع', 'Model / reference', false),
    mk.tmp157_f('size', 'Taille / dimensions', 'القياس', 'Size / dimensions', false)),
  checks = jsonb_build_array(
    mk.tmp157_c('Le produit est le même que sur les photos et la description', 'المنتوج كيف التصاور والوصف', 'Product matches photos and description'),
    mk.tmp157_c('Rien de cassé ni de manquant', 'حتى شي مكسور ولا ناقص', 'Nothing broken or missing'))
 where slug = 'other' and fields = '[]';

-- Ce qui manque à la fiche (vide = complète)
create or replace function mk.product_sheet_missing(p_category int, p_description text, p_images text[], p_specs jsonb) returns text[]
language plpgsql stable security definer set search_path = mk, public as $$
declare c mk.categories; f jsonb; miss text[] := '{}';
begin
  if p_category is null then return array['Catégorie']; end if;
  select * into c from mk.categories where id = p_category;
  if c.id is null then return array['Catégorie']; end if;
  if char_length(btrim(coalesce(p_description, ''))) < c.min_desc then miss := miss || ('Description (' || c.min_desc || ' caractères minimum)'); end if;
  if coalesce(array_length(p_images, 1), 0) < c.min_photos then miss := miss || (c.min_photos || ' photos minimum'); end if;
  for f in select * from jsonb_array_elements(c.fields) loop
    if coalesce((f->>'req')::boolean, false) and not exists (
         select 1 from jsonb_array_elements(case when jsonb_typeof(p_specs) = 'array' then p_specs else '[]' end) s
          where (s->>'id' = f->>'k' or lower(btrim(s->>'k')) = lower(f->>'fr')) and char_length(btrim(coalesce(s->>'v', ''))) > 0) then
      miss := miss || (f->>'fr');
    end if;
  end loop;
  return miss;
end $$;

-- Enregistrer : un produit EN LIGNE doit avoir une fiche complète
do $$ declare d text; a text := '  if p_old_price is not null and p_old_price <= p_price then raise exception ''L''''ancien prix doit être plus haut.''; end if;'; begin
  d := pg_get_functiondef('public.mk_product_save(uuid, text, text, integer, numeric, numeric, integer, text[], jsonb, jsonb, boolean)'::regprocedure);
  if position('product_sheet_missing' in d) > 0 then return; end if;
  if position(a in d) = 0 then raise exception 'mk_product_save : motif introuvable'; end if;
  execute replace(d, a, a || '
  if coalesce(p_active, true) and cardinality(mk.product_sheet_missing(p_category, p_description, p_images, p_specs)) > 0 then
    raise exception ''Fiche incomplète : %. Complétez-la ou enregistrez le produit hors ligne.'', array_to_string(mk.product_sheet_missing(p_category, p_description, p_images, p_specs), '', '');
  end if;');
end $$;

-- Page produit : catégorie (champs + points à vérifier) et ce qui manque (pour le commerçant)
create or replace function public.mk_product(p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select to_jsonb(p) || jsonb_build_object('merchant', mk.merchant_card(m), 'terms', mk.terms_for(m), 'flash', mk.flash_for(p.id),
    'delivery_fee', coalesce((select (c.prices->>'default')::numeric from mk.companies c where c.id = m.preferred_company and c.status = 'approved'),
                             ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric),
    'category', (select jsonb_build_object('id', c.id, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'name_en', c.name_en, 'fields', c.fields, 'checks', c.checks)
                   from mk.categories c where c.id = p.category_id),
    'sheet_missing', case when m.owner_id = auth.uid() or mk.is_admin()
                          then to_jsonb(mk.product_sheet_missing(p.category_id, p.description, p.images, p.specs)) end)
    from mk.products p join mk.merchants m on m.id = p.merchant_id
   where p.id = p_id and ((p.active and mk.merchant_public(m)) or m.owner_id = auth.uid() or mk.is_admin())
$$;

-- Admin : champs et points à vérifier d'une catégorie
create or replace function public.mk_admin_category_sheet(p_id int, p_fields jsonb, p_checks jsonb, p_min_photos int, p_min_desc int) returns void
language plpgsql security definer set search_path = mk, public as $$
begin
  perform mk.alog('category_sheet', 'category', p_id::text, null);
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if jsonb_typeof(p_fields) <> 'array' or jsonb_typeof(p_checks) <> 'array' then raise exception 'Valeur invalide.'; end if;
  if jsonb_array_length(p_fields) > 20 or jsonb_array_length(p_checks) > 15 then raise exception 'Trop d''éléments.'; end if;
  update mk.categories set fields = p_fields, checks = p_checks,
         min_photos = least(greatest(coalesce(p_min_photos, 2), 1), 8), min_desc = least(greatest(coalesce(p_min_desc, 30), 0), 500)
   where id = p_id;
  if not found then raise exception 'Catégorie introuvable.'; end if;
end $$;

drop function if exists mk.tmp157_f(text, text, text, text, boolean);
drop function if exists mk.tmp157_c(text, text, text);
revoke all on function mk.product_sheet_missing(int, text, text[], jsonb) from public, anon, authenticated;
revoke all on function public.mk_admin_category_sheet(int, jsonb, jsonb, int, int) from public, anon;
grant execute on function public.mk_admin_category_sheet(int, jsonb, jsonb, int, int) to authenticated;
