-- 1) Mode client pour les livreurs aussi : ils peuvent acheter, réserver et demander une course comme un client
create or replace function public.is_client(uid uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $$
  select exists (select 1 from profiles where id = uid and role in ('client', 'professional', 'driver') and is_active)
$$;

do $$
declare d text; old text := $a$  if my_role = 'driver' then raise exception 'Un livreur ne peut pas demander de course.'; end if;
$a$;
begin
  select pg_get_functiondef('public.delivery_create(uuid,smallint,integer,text,text,text,numeric,text,uuid,double precision,double precision,double precision,double precision,timestamp with time zone)'::regprocedure) into d;
  if position(old in d) > 0 then
    d := replace(d, old, $b$  if my_role = 'driver' and p_driver = me then raise exception 'Tu ne peux pas te choisir toi-même comme livreur.'; end if;
$b$);
    execute d;
  end if;
  -- un livreur ne voit pas / ne prend pas sa propre course
  select pg_get_functiondef('public.driver_open_jobs()'::regprocedure) into d;
  if position('j.requester_id <> me' in d) = 0 then
    old := $a$       and not public.is_blocked_pair(me, j.requester_id)$a$;
    if position(old in d) = 0 then raise exception 'driver_open_jobs : motif introuvable'; end if;
    d := replace(d, old, old || E'\n       and j.requester_id <> me');
    execute d;
  end if;
  select pg_get_functiondef('public.delivery_respond(uuid,boolean)'::regprocedure) into d;
  if position('propre course' in d) = 0 then
    old := $a$  if j.id is null then raise exception 'Course introuvable.'; end if;$a$;
    if position(old in d) = 0 then raise exception 'delivery_respond : motif introuvable'; end if;
    d := replace(d, old, old || E'\n  if j.requester_id = me then raise exception ''Tu ne peux pas prendre ta propre course.''; end if;');
    execute d;
  end if;
end $$;

-- 2) Profil complété : liste des points à remplir + pourcentage (boutique, pro, livreur)
create or replace function public.my_profile_completion()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
declare me uuid := auth.uid(); pr profiles; pp professional_profiles; dp driver_profiles; items jsonb; done int; total int;
begin
  select * into pr from profiles where id = me;
  if pr.id is null then return null; end if;
  if pr.role = 'driver' then
    select * into dp from driver_profiles where user_id = me;
    items := jsonb_build_array(
      jsonb_build_object('key', 'drv_vehicle', 'done', coalesce(dp.vehicle, '') <> ''),
      jsonb_build_object('key', 'drv_zone', 'done', dp.governorate_id is not null),
      jsonb_build_object('key', 'drv_price', 'done', coalesce(dp.base_price, 0) > 0),
      jsonb_build_object('key', 'drv_bio', 'done', length(btrim(coalesce(dp.bio, ''))) >= 20),
      jsonb_build_object('key', 'drv_cin', 'done', dp.cin_path is not null),
      jsonb_build_object('key', 'drv_license', 'done', dp.license_path is not null or dp.vehicle in ('velo', 'pied', 'trottinette')),
      jsonb_build_object('key', 'drv_license_exp', 'done', dp.license_expires is not null or dp.vehicle in ('velo', 'pied', 'trottinette')),
      jsonb_build_object('key', 'phone', 'done', length(btrim(coalesce(pr.phone, ''))) >= 8));
  elsif pr.role = 'professional' then
    select * into pp from professional_profiles where user_id = me;
    if pp.account_kind = 'commerce' then
      items := jsonb_build_array(
        jsonb_build_object('key', 'photo', 'done', pp.photo_path is not null),
        jsonb_build_object('key', 'cover', 'done', pp.cover_path is not null),
        jsonb_build_object('key', 'description', 'done', length(btrim(coalesce(pp.description, ''))) >= 30),
        jsonb_build_object('key', 'hours', 'done', exists (select 1 from availability_rules where user_id = me)),
        jsonb_build_object('key', 'position', 'done', pp.latitude is not null),
        jsonb_build_object('key', 'products', 'done', (select count(*) from commerce_products where commerce_id = me and is_active and deleted_at is null) >= 5),
        jsonb_build_object('key', 'product_photos', 'done', (select count(*) from commerce_products where commerce_id = me and is_active and deleted_at is null and image_path is not null) >= 3),
        jsonb_build_object('key', 'phone', 'done', length(btrim(coalesce(pp.phone, ''))) >= 8));
    else
      items := jsonb_build_array(
        jsonb_build_object('key', 'photo', 'done', pp.photo_path is not null),
        jsonb_build_object('key', 'description', 'done', length(btrim(coalesce(pp.description, ''))) >= 30),
        jsonb_build_object('key', 'services', 'done', exists (select 1 from services where user_id = me and is_active)),
        jsonb_build_object('key', 'hours', 'done', exists (select 1 from availability_rules where user_id = me)),
        jsonb_build_object('key', 'zones', 'done', exists (select 1 from professional_areas where user_id = me)),
        jsonb_build_object('key', 'portfolio', 'done', (select count(*) from portfolio_items where user_id = me) >= 3),
        jsonb_build_object('key', 'position', 'done', pp.latitude is not null),
        jsonb_build_object('key', 'phone', 'done', length(btrim(coalesce(pp.phone, ''))) >= 8));
    end if;
  else
    return null;
  end if;
  select count(*) filter (where (x->>'done')::boolean), count(*) into done, total from jsonb_array_elements(items) x;
  return jsonb_build_object('role', pr.role, 'items', items, 'done', done, 'total', total,
                            'pct', case when total = 0 then 100 else round(done * 100.0 / total) end);
end $$;
revoke all on function public.my_profile_completion() from public, anon;
grant execute on function public.my_profile_completion() to authenticated;
