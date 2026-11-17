-- Houmti v3 : photo de couverture, commerces en premier, promotions (validées par l'admin),
-- notifications supprimées après 30 jours. À exécuter après 023. Peut être relancé.

-- ---------------------------------------------------------------------------------------------
-- 1. Photo de couverture du pro / commerce (modifiable à tout moment, même pendant la validation)
-- ---------------------------------------------------------------------------------------------
alter table public.professional_profiles add column if not exists cover_path text;

create or replace function public.pro_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare missing text[];
begin
  -- Changer seulement la photo de profil ou de couverture : toujours permis
  if auth.uid() is not null
     and (to_jsonb(new) - 'photo_path' - 'cover_path' - 'updated_at')
         = (to_jsonb(old) - 'photo_path' - 'cover_path' - 'updated_at') then
    new.updated_at := now();
    return new;
  end if;
  if auth.uid() is not null then  -- appel depuis l'application (pas depuis le tableau de bord Supabase)
    if old.status = 'approved' and new.status = 'approved' then
      if (new.activity_type, new.business_name, new.manager_name, new.phone, new.email,
          new.governorate_id, new.delegation_id, new.address_text)
         is distinct from
         (old.activity_type, old.business_name, old.manager_name, old.phone, old.email,
          old.governorate_id, old.delegation_id, old.address_text) then
        raise exception 'modification sensible : nouvelle validation requise';
      end if;
      if coalesce(trim(new.description), '') = '' then
        raise exception 'description obligatoire';
      end if;
    elsif old.status not in ('draft', 'correction_requested') then
      raise exception 'dossier verrouillé';
    elsif new.status not in (old.status, 'pending') then
      raise exception 'changement de statut interdit';
    end if;
    new.review_note := old.review_note;
    new.reviewed_at := old.reviewed_at;
    new.submitted_at := old.submitted_at;
  end if;
  if new.status in ('pending', 'approved') and new.status is distinct from old.status then
    missing := public.pro_missing_items(new.user_id);
    if coalesce(array_length(missing, 1), 0) > 0 then
      raise exception 'dossier incomplet: %', array_to_string(missing, ',');
    end if;
  end if;
  if new.status = 'pending' and old.status is distinct from 'pending' then
    new.submitted_at := now();
  end if;
  if new.status in ('approved', 'rejected', 'correction_requested', 'suspended')
     and new.status is distinct from old.status then
    new.reviewed_at := now();
  end if;
  new.updated_at := now();
  return new;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 2. Promotions (publicités des pros et commerces, visibles après validation de l'admin)
-- ---------------------------------------------------------------------------------------------
create table if not exists public.promotions (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  title text not null check (char_length(title) between 3 and 80),
  body text check (body is null or char_length(body) <= 500),
  image_path text,
  ends_at date not null,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'hidden')),
  review_note text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists promotions_owner_idx on public.promotions (owner_id, created_at desc);
create index if not exists promotions_live_idx on public.promotions (status, ends_at);
alter table public.promotions enable row level security;  -- pas d'accès direct : seulement via les fonctions

create or replace function public.tn_today() returns date
language sql stable as $$ select (now() at time zone 'Africa/Tunis')::date $$;

-- Mes promotions (pro / commerce)
create or replace function public.my_promotions() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', p.id, 'title', p.title, 'body', p.body, 'image_path', p.image_path, 'ends_at', p.ends_at,
           'status', case when p.status = 'approved' and p.ends_at < public.tn_today() then 'expired' else p.status end,
           'review_note', p.review_note, 'created_at', p.created_at)
         order by p.created_at desc), '[]'::jsonb)
    from promotions p where p.owner_id = auth.uid()
$$;

-- Créer ou modifier une promotion : elle repart en attente de validation
create or replace function public.save_promotion(p_id uuid, p_title text, p_body text, p_image text, p_ends date)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); rid uuid; live integer;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if not public.pro_is_public(uid) then
    raise exception 'Votre fiche doit être validée et votre abonnement actif pour publier une promotion.';
  end if;
  if coalesce(char_length(trim(p_title)), 0) < 3 or char_length(trim(p_title)) > 80 then
    raise exception 'Titre : 3 à 80 caractères.';
  end if;
  if p_body is not null and char_length(p_body) > 500 then raise exception 'Texte : 500 caractères maximum.'; end if;
  if p_ends is null or p_ends < public.tn_today() or p_ends > public.tn_today() + 60 then
    raise exception 'La date de fin doit être dans les 60 prochains jours.';
  end if;
  if p_image is not null and p_image not like uid::text || '/promo/%' then
    raise exception 'Photo invalide.';
  end if;
  if p_id is null then
    select count(*) into live from promotions
     where owner_id = uid and status in ('pending', 'approved') and ends_at >= public.tn_today();
    if live >= 3 then raise exception 'Maximum 3 promotions en cours.'; end if;
    insert into promotions (owner_id, title, body, image_path, ends_at)
    values (uid, trim(p_title), nullif(trim(coalesce(p_body, '')), ''), p_image, p_ends)
    returning id into rid;
  else
    update promotions
       set title = trim(p_title), body = nullif(trim(coalesce(p_body, '')), ''), image_path = p_image,
           ends_at = p_ends, status = 'pending', review_note = null, reviewed_at = null, updated_at = now()
     where id = p_id and owner_id = uid
     returning id into rid;
    if rid is null then raise exception 'Promotion introuvable.'; end if;
  end if;
  return rid;
end $$;

create or replace function public.delete_promotion(p_id uuid) returns void
language sql security definer set search_path = public as $$
  delete from promotions where id = p_id and owner_id = auth.uid()
$$;

-- Promotions visibles par les clients : validées, en cours, d'un pro / commerce public.
-- Avec une position : les plus proches d'abord (dans p_max_km). Les commerces avant les pros.
create or replace function public.promotions_near(
  p_lat double precision default null, p_lng double precision default null, p_max_km numeric default 15,
  p_governorate smallint default null, p_owner uuid default null, p_limit integer default 30
) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(z) - 'sort_kind' order by z.sort_kind, z.distance_km nulls last, z.created_at desc), '[]'::jsonb)
    from (
      select pr.id, pr.owner_id, pr.title, pr.body, pr.image_path, pr.ends_at, pr.created_at,
             p.business_name, p.photo_path, p.cover_path, p.account_kind,
             case when p.account_kind = 'commerce' then 0 else 1 end as sort_kind,
             case when p_lat is null or p_lng is null or p.latitude is null then null
                  else round(public.haversine_km(p_lat, p_lng, p.latitude, p.longitude)::numeric, 1) end as distance_km
        from promotions pr
        join professional_profiles p on p.user_id = pr.owner_id
       where pr.status = 'approved' and pr.ends_at >= public.tn_today()
         and public.pro_is_public(pr.owner_id)
         and (p_owner is null or pr.owner_id = p_owner)
         and (p_governorate is null or p.governorate_id = p_governorate
              or exists (select 1 from professional_areas a where a.user_id = p.user_id and a.governorate_id = p_governorate))
         and (p_owner is not null or p_lat is null or p_lng is null or p.latitude is null
              or public.haversine_km(p_lat, p_lng, p.latitude, p.longitude) <= coalesce(p_max_km, 15))
       order by sort_kind, distance_km nulls last, pr.created_at desc
       limit least(greatest(coalesce(p_limit, 30), 1), 50)
    ) z
$$;

-- Admin : liste et validation
create or replace function public.admin_list_promotions(p_status text default 'pending') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('reviews', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select pr.id, pr.title, pr.body, pr.image_path, pr.ends_at, pr.status, pr.review_note, pr.created_at,
           p.business_name, p.account_kind
      from promotions pr join professional_profiles p on p.user_id = pr.owner_id
     where (coalesce(p_status, '') = '' or pr.status = p_status)
     order by pr.created_at desc limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_review_promotion(p_id uuid, p_action text, p_note text default null) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; o uuid; st text;
begin
  a := public.admin_begin('reviews');
  st := case p_action when 'approve' then 'approved' when 'reject' then 'rejected' when 'hide' then 'hidden' end;
  if st is null then raise exception 'Action inconnue.'; end if;
  if st = 'rejected' and coalesce(trim(p_note), '') = '' then raise exception 'Indiquez la raison du refus.'; end if;
  update promotions set status = st, review_note = nullif(trim(coalesce(p_note, '')), ''), reviewed_at = now(), updated_at = now()
   where id = p_id returning owner_id into o;
  if o is null then raise exception 'Promotion introuvable.'; end if;
  perform public.notify(o, case when st = 'approved' then 'promo_approved' else 'promo_rejected' end,
                        jsonb_build_object('promotion_id', p_id, 'note', nullif(trim(coalesce(p_note, '')), '')));
  perform public.admin_log(a, 'promo_' || p_action, 'promotion', p_id::text, jsonb_build_object('note', p_note));
  return 'ok';
end $$;

-- Tableau de bord : nombre de promotions en attente (lu par le site admin s'il existe)
create or replace function public.admin_pending_promotions() returns integer
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('reviews', false);
  return (select count(*)::integer from promotions where status = 'pending');
end $$;

-- ---------------------------------------------------------------------------------------------
-- 3. Recherche : couverture, nombre de promos, commerces en premier
-- ---------------------------------------------------------------------------------------------
drop function if exists public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric, text);
create function public.search_professionals(
  p_ids uuid[] default null, p_q text default null, p_category uuid default null, p_subcategory uuid default null,
  p_governorate smallint default null, p_delegation integer default null,
  p_min_price numeric default null, p_max_price numeric default null, p_weekday smallint default null,
  p_limit integer default 20, p_offset integer default 0, p_min_rating numeric default null,
  p_lat double precision default null, p_lng double precision default null, p_max_km numeric default null,
  p_kind text default null
) returns table (
  user_id uuid, business_name text, description text, photo_path text,
  governorate_id smallint, delegation_id integer, min_price numeric, services_count integer,
  rating_avg numeric, rating_count integer,
  latitude double precision, longitude double precision, is_exact boolean, distance_km numeric,
  account_kind text, public_phone text, open_now boolean, main_category jsonb,
  cover_path text, promo_count integer
)
language sql stable security definer set search_path = public as $$
  select y.user_id, y.business_name, y.description, y.photo_path, y.governorate_id, y.delegation_id,
         y.min_price, y.services_count, y.rating_avg, y.rating_count, y.lat, y.lng, y.is_exact, y.distance_km,
         y.account_kind, y.public_phone, y.open_now, y.main_category, y.cover_path, y.promo_count
    from (
      select x.*,
             case when p_lat is null or p_lng is null or x.lat is null then null
                  else round(public.haversine_km(p_lat, p_lng, x.lat, x.lng)::numeric, 1) end as distance_km
        from (
          select p.user_id, p.business_name, p.description, p.photo_path, p.governorate_id, p.delegation_id,
                 (select min(s.price) from services s
                   where s.user_id = p.user_id and s.is_active and s.price is not null
                     and (p_category is null or s.category_id = p_category)) as min_price,
                 (select count(*)::integer from services s where s.user_id = p.user_id and s.is_active) as services_count,
                 (select round(avg(r.rating)::numeric, 1) from reviews r where r.professional_id = p.user_id and not r.is_hidden) as rating_avg,
                 (select count(*)::integer from reviews r where r.professional_id = p.user_id and not r.is_hidden) as rating_count,
                 coalesce(p.latitude, g.latitude) as lat,
                 coalesce(p.longitude, g.longitude) as lng,
                 (p.latitude is not null) as is_exact,
                 p.account_kind,
                 case when p.account_kind = 'commerce' then p.phone end as public_phone,
                 exists (select 1 from availability_rules r
                          where r.user_id = p.user_id
                            and r.weekday = extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint
                            and (now() at time zone 'Africa/Tunis')::time >= r.start_time
                            and (now() at time zone 'Africa/Tunis')::time < r.end_time) as open_now,
                 (select jsonb_build_object('id', c.id, 'slug', c.slug, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'icon', c.icon, 'image_path', c.image_path)
                    from professional_categories pc join categories c on c.id = pc.category_id
                   where pc.user_id = p.user_id order by c.sort_order limit 1) as main_category,
                 p.cover_path,
                 (select count(*)::integer from promotions pr
                   where pr.owner_id = p.user_id and pr.status = 'approved' and pr.ends_at >= public.tn_today()) as promo_count
            from professional_profiles p
            left join governorates g on g.id = p.governorate_id
           where public.pro_is_public(p.user_id)
             and (p_kind is null or p.account_kind = p_kind)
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
        ) x
    ) y
   where (p_min_rating is null or coalesce(y.rating_avg, 0) >= p_min_rating)
     and (p_max_km is null or p_lat is null or (y.distance_km is not null and y.distance_km <= p_max_km))
   order by case when y.account_kind = 'commerce' then 0 else 1 end,
            case when p_lat is not null and p_lng is not null then y.distance_km end nulls last,
            y.business_name
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
$$;

-- ---------------------------------------------------------------------------------------------
-- 4. Notifications de plus de 30 jours : supprimées chaque nuit (pg_cron), sinon à chaque nouvelle notification
-- ---------------------------------------------------------------------------------------------
create or replace function public.purge_old_notifications() returns integer
language sql security definer set search_path = public as $$
  with d as (delete from notifications where created_at < now() - interval '30 days' returning 1)
  select count(*)::integer from d
$$;

-- Filet de sécurité sans pg_cron : nettoyage des anciennes notifications de la même personne
create or replace function public.trg_purge_user_notifications() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  delete from notifications where user_id = new.user_id and created_at < now() - interval '30 days';
  return new;
exception when others then
  return new;
end $$;
drop trigger if exists purge_user_notifications_trg on public.notifications;
create trigger purge_user_notifications_trg after insert on public.notifications
  for each row execute function public.trg_purge_user_notifications();

do $$
begin
  create extension if not exists pg_cron;
  begin
    perform cron.unschedule('houmti-purge-notifications');
  exception when others then null;
  end;
  perform cron.schedule('houmti-purge-notifications', '15 2 * * *', 'select public.purge_old_notifications()');
exception when others then
  raise notice 'pg_cron indisponible : le nettoyage se fera à chaque nouvelle notification.';
end $$;

select public.purge_old_notifications();

-- ---------------------------------------------------------------------------------------------
-- 5. Droits : seulement les comptes connectés ; les fonctions internes ne sont pas appelables
-- ---------------------------------------------------------------------------------------------
revoke execute on function public.my_promotions() from public, anon;
revoke execute on function public.save_promotion(uuid, text, text, text, date) from public, anon;
revoke execute on function public.delete_promotion(uuid) from public, anon;
revoke execute on function public.promotions_near(double precision, double precision, numeric, smallint, uuid, integer) from public, anon;
revoke execute on function public.admin_list_promotions(text) from public, anon;
revoke execute on function public.admin_review_promotion(uuid, text, text) from public, anon;
revoke execute on function public.admin_pending_promotions() from public, anon;
revoke execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric, text) from public, anon;
revoke execute on function public.purge_old_notifications() from public, anon, authenticated;
revoke execute on function public.trg_purge_user_notifications() from public, anon, authenticated;
revoke execute on function public.tn_today() from anon;

grant execute on function public.my_promotions() to authenticated;
grant execute on function public.save_promotion(uuid, text, text, text, date) to authenticated;
grant execute on function public.delete_promotion(uuid) to authenticated;
grant execute on function public.promotions_near(double precision, double precision, numeric, smallint, uuid, integer) to authenticated;
grant execute on function public.admin_list_promotions(text) to authenticated;
grant execute on function public.admin_review_promotion(uuid, text, text) to authenticated;
grant execute on function public.admin_pending_promotions() to authenticated;
grant execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric, text) to authenticated;
