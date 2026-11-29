-- 044 — Nouvelles catégories (bouton « Plus ») : commerces et services
-- Peut être relancé sans risque (une catégorie existante n'est pas modifiée).
insert into public.categories (slug, name_fr, name_ar, kind, icon, sort_order, allow_orders, allow_bookings, allow_delivery)
select v.slug, v.name_fr, v.name_ar, v.kind, v.icon, v.sort_order, v.orders, v.bookings, v.delivery
  from (values
    -- Commerces
    ('opticiens',          'Opticiens',                     'نظّاراتي',              'commerce', 'visibility',          200, true,  true,  false),
    ('pressing',           'Pressing et laverie',           'مصبنة',                 'commerce', 'local_laundry_service', 201, true,  true,  true),
    ('electronique',       'Électroménager et électronique','إلكترونيك وكهرومنزلي',   'commerce', 'tv',                  202, true,  false, true),
    ('parfumerie',         'Parfumerie et cosmétiques',     'عطورات ومستحضرات',      'commerce', 'auto_awesome',        203, true,  false, true),
    ('animaleries',        'Animalerie',                    'محل حيوانات',            'commerce', 'pets',                204, true,  false, true),
    ('bijouteries',        'Bijouterie',                    'صياغة',                 'commerce', 'diamond',             205, true,  false, false),
    ('meubles-deco',       'Meubles et décoration',         'أثاث وديكور',            'commerce', 'chair',               206, true,  false, true),
    ('pieces-auto',        'Pièces auto',                   'قطع غيار',              'commerce', 'car_repair',          207, true,  false, true),
    ('salles-sport',       'Salles de sport',               'قاعات رياضة',            'commerce', 'fitness_center',      208, false, true,  false),
    ('jouets',             'Jouets et articles enfants',    'لعب وأدوات صغار',        'commerce', 'toys',                209, true,  false, true),
    -- Services
    ('couture-retouches',  'Couture et retouches',          'خياطة',                 'service',  'design_services',     200, false, true,  false),
    ('traiteur',           'Traiteur',                      'طبّاخ مناسبات',          'service',  'room_service',        201, false, true,  false),
    ('garde-enfants',      'Garde d''enfants',              'رعاية الصغار',           'service',  'child_care',          202, false, true,  false),
    ('aide-seniors',       'Aide aux personnes âgées',      'مساعدة كبار السن',       'service',  'elderly',             203, false, true,  false),
    ('vitrerie-aluminium', 'Vitrerie et aluminium',         'بلّار وألمنيوم',          'service',  'window',              204, false, true,  false),
    ('etancheite',         'Étanchéité',                    'عزل السطوح',            'service',  'roofing',             205, false, true,  false),
    ('desinsectisation',   'Désinsectisation',              'مكافحة الحشرات',         'service',  'pest_control',        206, false, true,  false),
    ('ferronnerie',        'Ferronnerie et soudure',        'حدادة وتلحيم',           'service',  'handyman',            207, false, true,  false)
  ) as v(slug, name_fr, name_ar, kind, icon, sort_order, orders, bookings, delivery)
 where not exists (select 1 from public.categories c where c.slug = v.slug);

-- « Autres » reste toujours à la fin
update public.categories set sort_order = 999 where slug in ('autres-commerces', 'autres');
