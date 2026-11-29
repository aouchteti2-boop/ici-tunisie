-- 049 : vente flash liée à un produit, livraison simple, suppression de produit, position par délégation

-- ===== 1. Position : centre de chaque délégation (avant : centre du gouvernorat) =====
alter table public.delegations add column if not exists latitude double precision;
alter table public.delegations add column if not exists longitude double precision;
update public.delegations d set latitude = v.lat, longitude = v.lng
  from (values
(1,36.7436,10.11417),
(2,36.785,10.18),
(3,36.776,10.142),
(4,36.798,10.17),
(5,36.84933,10.30033),
(6,36.81257,10.13029),
(7,36.90261,10.29388),
(8,36.82952,10.29252),
(9,36.8,10.128),
(10,36.818,10.14),
(11,36.77,10.192),
(12,36.832,10.142),
(13,36.825,10.16),
(14,36.845,10.18),
(15,36.762,10.18),
(16,36.785,10.11),
(17,36.77,10.205),
(18,36.833,10.192),
(19,36.8534,10.32569),
(20,36.806,10.168),
(21,36.8,10.185),
(22,36.9062,10.02974),
(23,36.93379,10.1746),
(24,36.86752,10.11175),
(25,36.88512,10.22426),
(26,37.02823,10.15554),
(27,36.83582,10.10686),
(28,36.87255,10.16247),
(29,36.7833,10.27832),
(30,36.58723,10.30133),
(31,36.65387,10.1312),
(32,36.77827,10.22926),
(33,36.69,10.24),
(34,36.71963,10.34021),
(35,36.67853,10.38384),
(36,36.71148,10.17077),
(37,36.74718,10.30508),
(38,36.72141,10.2176),
(39,36.72083,10.27708),
(40,36.74057,10.24043),
(41,36.85401,9.75335),
(42,36.82809,10.03584),
(43,36.71057,10.02569),
(44,36.81195,10.08285),
(45,36.78364,9.75201),
(46,36.83742,10.08306),
(47,36.84546,9.93394),
(48,36.67648,9.84917),
(49,36.80518,10.69956),
(50,36.7105,10.48238),
(51,36.48242,10.68053),
(52,36.82044,10.87591),
(53,36.70045,10.66426),
(54,36.63615,10.79029),
(55,36.8516,11.07029),
(56,36.88316,11.08284),
(57,36.437,10.56856),
(58,36.57138,10.45983),
(59,36.7271,10.82633),
(60,37.02635,10.97223),
(61,36.52542,10.69782),
(62,36.52523,10.5837),
(63,36.50897,10.76233),
(64,36.63242,10.65427),
(65,36.31517,10.24069),
(66,36.4061,10.2006),
(67,36.20117,10.13145),
(68,36.11626,9.97639),
(69,36.3499,9.93488),
(70,36.47085,9.93087),
(71,37.255,9.88),
(72,37.05646,10.01976),
(73,37.13095,9.7276),
(74,37.11115,9.19238),
(75,37.21375,10.10342),
(76,37.21831,9.95214),
(77,37.09312,9.85608),
(78,36.98408,9.67795),
(79,36.89563,9.37977),
(80,37.0886,9.49249),
(81,37.16595,10.17982),
(82,37.1523,9.99865),
(83,37.25889,9.89026),
(84,37.25889,9.89026),
(85,36.51641,9.08877),
(86,36.5759,9.39758),
(87,36.445,9.23118),
(88,37.03824,9.06485),
(89,36.70719,9.6224),
(90,36.52536,9.68622),
(91,36.79741,9.22887),
(92,36.75,9.2),
(93,36.77,9.08),
(94,36.92083,8.73409),
(95,36.47694,8.55938),
(96,36.51936,8.71492),
(97,36.51936,8.71492),
(98,36.46334,8.39523),
(99,36.64949,8.66438),
(100,36.55498,8.95575),
(101,36.6867,8.90499),
(102,36.80732,8.75),
(103,36.35782,8.64505),
(104,35.97092,8.5252),
(105,36.08792,8.96016),
(106,36.1714,8.45496),
(107,36.32432,8.77783),
(108,36.17,8.68),
(109,36.18,8.73),
(110,35.82247,8.40034),
(111,35.72524,8.55385),
(112,35.8105,8.64825),
(113,35.85286,8.96352),
(114,35.94154,8.81868),
(115,36.04599,9.31015),
(116,36.04599,9.31015),
(117,36.18608,9.12355),
(118,35.69948,9.11707),
(119,35.85888,9.16438),
(120,35.78908,9.37639),
(121,36.23667,9.35657),
(122,36.33836,9.07084),
(123,36.35169,9.45695),
(124,36.30881,9.59795),
(125,36.12036,9.60026),
(126,35.745,10.585),
(127,35.8,10.63),
(128,35.8,10.6),
(129,35.827,10.638),
(130,35.83,10.61),
(131,35.6911,10.34326),
(132,35.98453,10.43706),
(133,35.67733,10.52723),
(134,35.88452,10.23959),
(135,35.80392,10.47475),
(136,35.85217,10.42474),
(137,36.02277,10.45394),
(138,35.87524,10.58852),
(139,36.13365,10.33461),
(140,36.26557,10.38133),
(141,35.88222,10.55782),
(142,35.55273,10.70106),
(143,35.64326,10.95935),
(144,35.66,10.88),
(145,35.75,10.71),
(146,35.70421,10.6715),
(147,35.76086,10.79142),
(148,35.5931,10.90626),
(149,35.68562,10.84021),
(150,35.64207,10.86884),
(151,35.62,10.76),
(152,35.56088,10.8104),
(153,35.7,10.8),
(154,35.60808,11.00364),
(155,35.37789,10.87526),
(156,35.45683,11.02292),
(157,35.46629,10.33949),
(158,35.17965,10.98863),
(159,35.51601,11.00601),
(160,35.41522,10.9667),
(161,35.29708,10.28816),
(162,35.34029,10.56452),
(163,35.29744,10.68062),
(164,35.30985,10.98095),
(165,35.24895,10.40561),
(166,35.24137,11.06127),
(167,35.42418,10.75364),
(168,34.67,10.68),
(169,34.31517,9.99763),
(170,34.74,10.76),
(171,34.7527,10.77649),
(172,34.75,10.7),
(173,34.83722,10.74737),
(174,34.8287,10.80989),
(175,34.99609,10.30403),
(176,34.51624,10.43509),
(177,34.75954,11.23661),
(178,35.07951,10.89857),
(179,34.48758,10.24256),
(180,35.14738,10.72713),
(181,34.95517,10.87528),
(182,34.66329,10.0764),
(183,34.70088,10.49328),
(184,35.92248,9.97357),
(185,35.85288,9.63859),
(186,35.27116,9.83564),
(187,35.41559,9.80269),
(188,35.69022,10.12204),
(189,35.69022,10.12204),
(190,35.34737,9.62501),
(191,35.674,9.69455),
(192,35.6556,9.48813),
(193,35.11448,10.05631),
(194,35.69353,9.90533),
(195,35.3493,10.09524),
(196,35.80453,9.77717),
(197,35.62836,8.67984),
(198,35.54489,9.15142),
(199,35.18802,9.1022),
(200,34.78936,8.53253),
(201,35.11801,8.73441),
(202,35.11801,8.73441),
(203,35.64371,8.94101),
(204,34.99171,8.98065),
(205,35.54766,8.5059),
(206,35.34831,8.53567),
(207,34.90652,8.45021),
(208,35.18,8.86),
(209,35.51603,8.90857),
(210,34.86688,9.5724),
(211,34.99031,9.42235),
(212,34.99031,9.42235),
(213,34.84535,9.14816),
(214,34.81815,9.77928),
(215,35.10187,9.87095),
(216,34.47654,9.76049),
(217,34.6167,9.39645),
(218,34.62346,9.62772),
(219,35.26009,9.42709),
(220,34.97057,9.927),
(221,35.05,9.18),
(222,35.25377,9.27315),
(223,34.91408,9.27827),
(224,34.10246,9.94024),
(225,33.60571,9.95179),
(226,34.02163,9.99448),
(227,34.15339,9.64512),
(228,33.49159,9.83613),
(229,33.55418,10.26476),
(230,33.9118,9.51349),
(231,33.94793,10.0545),
(232,33.89074,10.10183),
(233,33.88,10.07),
(234,33.885,10.1),
(235,33.80005,9.69171),
(236,33.43483,10.11476),
(237,33.41311,11.03648),
(238,33.57754,10.51511),
(239,33.37722,10.54341),
(240,33.37722,10.54341),
(241,33.78006,10.96808),
(242,33.85456,10.85197),
(243,33.75107,10.808),
(244,33.22684,10.13165),
(245,33.0352,11.10317),
(246,32.77869,10.19847),
(247,32.81821,10.63665),
(248,32.79379,10.94707),
(249,32.17528,10.05805),
(250,33.05829,10.26971),
(251,32.04003,10.58488),
(252,33.14655,10.42989),
(253,32.83,10.53),
(254,34.48152,9.10361),
(255,34.64429,8.40543),
(256,34.65358,8.83407),
(257,34.5529,9.19375),
(258,34.38093,8.2109),
(259,34.48,8.27),
(260,34.23664,8.43178),
(261,34.19202,8.72637),
(262,34.50914,8.76768),
(263,34.45,8.78),
(264,34.40389,8.86769),
(265,34.25388,9.00291),
(266,34.32779,9.36341),
(267,33.93226,8.10506),
(268,34.28627,7.92711),
(269,33.86032,7.88859),
(270,33.75723,7.69316),
(271,33.98,8.17),
(272,34.01864,8.41566),
(273,33.96079,8.89039),
(274,33.36397,8.06271),
(275,33.68,8.97),
(276,33.73,8.97),
(277,33.10919,8.76781),
(278,33.07778,9.43648),
(279,33.47,9.03)  ) as v(id, lat, lng)
 where d.id = v.id;

-- Les fonctions de recherche utilisent la délégation quand la position exacte n'est pas donnée
do $$
declare fn text; d text; n int;
begin
  foreach fn in array array['search_professionals', 'find_products'] loop
    select pg_get_functiondef(p.oid) into d from pg_proc p
     where p.proname = fn and p.pronamespace = 'public'::regnamespace;
    if d is null or position('dl.latitude' in d) > 0 then continue; end if;
    d := replace(d, 'coalesce(p.latitude, g.latitude)', 'coalesce(p.latitude, dl.latitude, g.latitude)');
    d := replace(d, 'coalesce(p.longitude, g.longitude)', 'coalesce(p.longitude, dl.longitude, g.longitude)');
    n := length(d);
    d := regexp_replace(d, '(left join (public\.)?governorates g on g\.id = p\.governorate_id)',
                        '\1 left join public.delegations dl on dl.id = p.delegation_id');
    if length(d) = n then raise exception 'patch position impossible: %', fn; end if;
    execute d;
  end loop;
end $$;

-- ===== 2. Livraison simple : plus besoin de zones pour l'activer =====
create or replace function public.set_commerce_delivery_settings(p_enabled boolean, p_delivery_fee numeric, p_minimum_order numeric, p_zones text[])
returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); clean_zones text[];
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id = uid and account_kind = 'commerce' and status = 'approved'
  ) then
    raise exception 'Réservé aux commerçants approuvés.';
  end if;
  if coalesce(p_delivery_fee, -1) < 0 or coalesce(p_minimum_order, -1) < 0 then
    raise exception 'Les frais et le minimum doivent être positifs ou nuls.';
  end if;
  if coalesce(cardinality(p_zones), 0) > 20 then raise exception 'Maximum 20 zones de livraison.'; end if;
  select coalesce(array_agg(distinct trim(z)), '{}'::text[]) into clean_zones
    from unnest(coalesce(p_zones, '{}'::text[])) as zones(z)
   where trim(z) <> '' and char_length(trim(z)) <= 80;
  insert into public.commerce_delivery_settings (commerce_id, enabled, delivery_fee, minimum_order, zones, updated_at)
  values (uid, coalesce(p_enabled, false), p_delivery_fee, p_minimum_order, clean_zones, now())
  on conflict (commerce_id) do update
    set enabled = excluded.enabled, delivery_fee = excluded.delivery_fee,
        minimum_order = excluded.minimum_order, zones = excluded.zones, updated_at = now();
end $$;
revoke execute on function public.set_commerce_delivery_settings(boolean, numeric, numeric, text[]) from public, anon;
grant execute on function public.set_commerce_delivery_settings(boolean, numeric, numeric, text[]) to authenticated;

-- Filtre « livraison » de la recherche : la livraison activée suffit
do $$
declare d text;
begin
  select pg_get_functiondef('public.search_professionals'::regproc) into d;
  d := replace(d, 'where d.commerce_id = p.user_id and d.enabled and cardinality(d.zones) > 0', 'where d.commerce_id = p.user_id and d.enabled');
  execute d;
end $$;

-- ===== 3. Vente flash sur un produit =====
alter table public.flash_offers add column if not exists product_id uuid references public.commerce_products(id) on delete set null;
alter table public.flash_offers add column if not exists flash_price numeric(12,3) check (flash_price is null or flash_price > 0);

-- Prix flash en cours d'un produit (null s'il n'y en a pas)
create or replace function public.product_flash_price(p_product uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select min(f.flash_price) from flash_offers f
   where f.product_id = p_product and f.flash_price is not null and f.ends_at > now()
$$;
revoke execute on function public.product_flash_price(uuid) from public, anon;
grant execute on function public.product_flash_price(uuid) to authenticated;

drop function if exists public.create_flash_offer(text, text, integer);
create or replace function public.create_flash_offer(p_title text, p_details text, p_hours integer,
                                                      p_product uuid default null, p_price numeric default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); fid uuid; biz text; f record; prod commerce_products%rowtype; t text;
begin
  if uid is null or not public.pro_is_public(uid) then
    raise exception 'Votre fiche doit être approuvée et abonnée pour publier une offre.';
  end if;
  if (select count(*) from flash_offers where owner_id = uid and ends_at > now()) >= 3 then
    raise exception 'Maximum 3 offres flash en même temps.';
  end if;
  if (select count(*) from flash_offers where owner_id = uid and created_at > now() - interval '24 hours') >= 6 then
    raise exception 'Maximum 6 offres flash par jour.';
  end if;
  t := btrim(coalesce(p_title, ''));
  if p_product is not null then
    select * into prod from commerce_products where id = p_product and commerce_id = uid and is_active;
    if not found then raise exception 'Produit introuvable.'; end if;
    if p_price is null or p_price <= 0 or p_price >= prod.price then
      raise exception 'Le prix flash doit être plus bas que le prix normal (% DT).', prod.price;
    end if;
    if exists (select 1 from flash_offers where product_id = p_product and ends_at > now()) then
      raise exception 'Ce produit a déjà une vente flash en cours.';
    end if;
    if char_length(t) < 3 then
      t := left(prod.title || ' -' || round((1 - p_price / prod.price) * 100)::int || ' %', 80);
    end if;
  elsif char_length(t) < 3 then
    raise exception 'Titre trop court.';
  end if;
  insert into flash_offers (owner_id, title, details, ends_at, product_id, flash_price)
  values (uid, t, nullif(btrim(coalesce(p_details, '')), ''),
          now() + make_interval(hours => greatest(1, least(coalesce(p_hours, 3), 12))),
          p_product, case when p_product is not null then round(p_price, 3) end)
  returning id into fid;
  select business_name into biz from professional_profiles where user_id = uid;
  for f in
    select fa.user_id from favorites fa
     where fa.professional_id = uid
       and not exists (select 1 from notifications n
                        where n.user_id = fa.user_id and n.kind = 'flash_offer'
                          and n.data->>'owner_id' = uid::text and n.created_at > now() - interval '20 hours')
  loop
    perform public.notify(f.user_id, 'flash_offer',
      jsonb_build_object('owner_id', uid, 'offer_id', fid, 'product_id', p_product, 'business', biz, 'title', t));
  end loop;
  return fid;
end $$;
revoke execute on function public.create_flash_offer(text, text, integer, uuid, numeric) from public, anon;
grant execute on function public.create_flash_offer(text, text, integer, uuid, numeric) to authenticated;

drop function if exists public.flash_offers_near(double precision, double precision, integer);
create or replace function public.flash_offers_near(p_lat double precision default null, p_lng double precision default null, p_limit integer default 20)
returns table (id uuid, owner_id uuid, title text, details text, ends_at timestamptz, business_name text,
               account_kind text, photo_path text, cover_path text, distance_km numeric,
               product_id uuid, flash_price numeric, product_title text, product_price numeric, image_path text)
language sql stable security definer set search_path = public as $$
  select f.id, f.owner_id, f.title, f.details, f.ends_at, p.business_name, p.account_kind, p.photo_path, p.cover_path,
         case when p_lat is null or p_lng is null or coalesce(p.latitude, dl.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, dl.latitude, g.latitude),
                                             coalesce(p.longitude, dl.longitude, g.longitude))::numeric, 1) end,
         cp.id, f.flash_price, cp.title, cp.price, cp.image_path
    from flash_offers f
    join professional_profiles p on p.user_id = f.owner_id
    left join governorates g on g.id = p.governorate_id
    left join delegations dl on dl.id = p.delegation_id
    left join commerce_products cp on cp.id = f.product_id and cp.is_active
   where f.ends_at > now() and public.pro_is_public(f.owner_id)
     and (f.product_id is null or cp.id is not null)
   order by 10 asc nulls last, f.ends_at asc
   limit least(greatest(p_limit, 1), 50)
$$;
revoke execute on function public.flash_offers_near(double precision, double precision, integer) from public, anon;
grant execute on function public.flash_offers_near(double precision, double precision, integer) to authenticated;

-- Commande : prix flash appliqué côté serveur + zone de livraison facultative
do $$
declare d text; n int;
begin
  select pg_get_functiondef('public.create_commerce_order(uuid,text,text,text,text,text,jsonb,text,integer)'::regprocedure) into d;
  if position('product_flash_price' in d) = 0 then
    n := length(d);
    d := replace(d, 'unit_price := product.price;', 'unit_price := coalesce(public.product_flash_price(product.id), product.price);');
    if length(d) = n then raise exception 'patch prix flash impossible'; end if;
  end if;
  if position('cardinality(settings.zones)' in d) = 0 then
    n := length(d);
    d := replace(d, 'if p_delivery_zone is null or not exists (',
                    'if coalesce(cardinality(settings.zones), 0) > 0 and (p_delivery_zone is null or not exists (');
    d := replace(d, ') then raise exception ''Cette zone de livraison', ')) then raise exception ''Cette zone de livraison');
    if length(d) <> n + 50 + 1 then raise exception 'patch zones impossible (%)', length(d) - n; end if;
  end if;
  d := replace(d, 'case when p_fulfillment = ''delivery'' then trim(p_delivery_zone) end',
                  'case when p_fulfillment = ''delivery'' then coalesce(nullif(trim(p_delivery_zone), ''''), ''Livraison'') end');
  execute d;
end $$;

-- ===== 4. Supprimer un produit (il reste dans l'historique des commandes) =====
alter table public.commerce_products add column if not exists deleted_at timestamptz;
create or replace function public.delete_commerce_product(p_product uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update commerce_products set is_active = false, deleted_at = now(), updated_at = now()
   where id = p_product and commerce_id = auth.uid() and deleted_at is null;
  if not found then raise exception 'Produit introuvable.'; end if;
  update flash_offers set ends_at = now() where product_id = p_product and ends_at > now();
end $$;
revoke execute on function public.delete_commerce_product(uuid) from public, anon;
grant execute on function public.delete_commerce_product(uuid) to authenticated;
