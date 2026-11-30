-- 053 (Phase 2) : Houmti Live — fil du quartier.
-- Seuls les commerçants et pros validés publient ; publication directe ; les clients aiment, commentent,
-- enregistrent, suivent (= favoris) et signalent. 3 signalements → post masqué en attendant l'admin.

-- ===== 1. Posts (on réutilise community_posts) =====
alter table public.community_posts drop constraint if exists community_posts_kind_check;
alter table public.community_posts add constraint community_posts_kind_check check (kind in
  ('announcement', 'promotion', 'opening', 'availability', 'event', 'sale', 'info', 'alert', 'other',
   'recommendation', 'question', 'offer'));
alter table public.community_posts add column if not exists updated_at timestamptz;
alter table public.community_posts add column if not exists comments_disabled boolean not null default false;
alter table public.community_posts add column if not exists likes_count integer not null default 0;
alter table public.community_posts add column if not exists comments_count integer not null default 0;
create index if not exists community_posts_feed_idx on public.community_posts (status, created_at desc);
create index if not exists community_posts_zone_idx on public.community_posts (governorate_id, delegation_id, created_at desc);

create table if not exists public.post_likes (
  post_id uuid not null references public.community_posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
alter table public.post_likes enable row level security;
drop policy if exists "likes: moi" on public.post_likes;
create policy "likes: moi" on public.post_likes for select to authenticated using (user_id = auth.uid());

create table if not exists public.post_comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.community_posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  status text not null default 'visible' check (status in ('visible', 'hidden')),
  created_at timestamptz not null default now()
);
create index if not exists post_comments_post_idx on public.post_comments (post_id, created_at);
alter table public.post_comments enable row level security;
-- lecture seulement par les fonctions ci-dessous

-- Favoris : on peut aussi enregistrer un post
alter table public.client_saves drop constraint if exists client_saves_kind_check;
alter table public.client_saves add constraint client_saves_kind_check check (kind in ('product', 'promotion', 'flash', 'post'));

-- Signalements : posts et commentaires
alter table public.reports drop constraint if exists reports_target_type_check;
alter table public.reports add constraint reports_target_type_check
  check (target_type in ('review', 'conversation', 'professional', 'post', 'comment'));

-- ===== 2. Publier / modifier / supprimer (commerçants et pros validés) =====
create or replace function public.live_publish(p_kind text, p_title text, p_body text, p_image text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); pro professional_profiles%rowtype; pid uuid; f record;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  select * into pro from professional_profiles where user_id = uid;
  if not found or not public.pro_is_public(uid) then
    raise exception 'Seuls les commerçants et pros validés peuvent publier.';
  end if;
  if p_kind not in ('announcement', 'promotion', 'opening', 'availability', 'event', 'sale', 'info', 'alert', 'other') then
    raise exception 'Catégorie invalide.';
  end if;
  if char_length(btrim(coalesce(p_title, ''))) not between 2 and 120
     or char_length(btrim(coalesce(p_body, ''))) not between 3 and 3000 then
    raise exception 'Titre (2 à 120) et texte (3 à 3000 caractères) obligatoires.';
  end if;
  if (select count(*) from community_posts where author_id = uid and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Maximum 5 publications par jour.';
  end if;
  insert into community_posts (author_id, commerce_id, governorate_id, delegation_id, kind, title, body, image_path, status)
  values (uid, uid, pro.governorate_id, pro.delegation_id, p_kind, btrim(p_title), btrim(p_body),
          nullif(btrim(coalesce(p_image, '')), ''), 'approved')
  returning id into pid;
  -- Les clients qui suivent (favoris) sont prévenus, une fois par jour par auteur, s'ils veulent les actualités
  for f in
    select fa.user_id from favorites fa
      left join notification_preferences np on np.user_id = fa.user_id
     where fa.professional_id = uid and coalesce(np.community_updates, true)
       and not exists (select 1 from notifications n where n.user_id = fa.user_id and n.kind = 'live_post'
                         and n.data->>'author_id' = uid::text and n.created_at > now() - interval '20 hours')
     limit 2000
  loop
    perform public.notify(f.user_id, 'live_post',
      jsonb_build_object('post_id', pid, 'author_id', uid, 'business', pro.business_name, 'title', btrim(p_title)));
  end loop;
  return pid;
end $$;

create or replace function public.live_update(p_id uuid, p_kind text, p_title text, p_body text, p_image text default null,
                                              p_comments_disabled boolean default false)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_kind not in ('announcement', 'promotion', 'opening', 'availability', 'event', 'sale', 'info', 'alert', 'other') then
    raise exception 'Catégorie invalide.';
  end if;
  if char_length(btrim(coalesce(p_title, ''))) not between 2 and 120
     or char_length(btrim(coalesce(p_body, ''))) not between 3 and 3000 then
    raise exception 'Titre (2 à 120) et texte (3 à 3000 caractères) obligatoires.';
  end if;
  update community_posts
     set kind = p_kind, title = btrim(p_title), body = btrim(p_body),
         image_path = nullif(btrim(coalesce(p_image, '')), ''), comments_disabled = coalesce(p_comments_disabled, false),
         updated_at = now()
   where id = p_id and author_id = auth.uid() and status <> 'hidden';
  if not found then raise exception 'Publication introuvable (ou masquée par l''administration).'; end if;
end $$;

create or replace function public.live_delete(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from community_posts where id = p_id and author_id = auth.uid();
  if not found then raise exception 'Publication introuvable.'; end if;
end $$;

-- ===== 3. Le fil =====
-- p_scope : 'zone' (ma zone ou celle choisie), 'following' (ceux que je suis), 'mine' (mes publications)
create or replace function public.live_feed(p_scope text default 'zone', p_governorate smallint default null,
                                            p_delegation integer default null, p_kind text default null,
                                            p_before timestamptz default null, p_limit integer default 20)
returns table (id uuid, author_id uuid, business_name text, account_kind text, photo_path text, kind text,
               title text, body text, image_path text, created_at timestamptz, updated_at timestamptz,
               likes_count integer, comments_count integer, comments_disabled boolean,
               liked boolean, saved boolean, following boolean, mine boolean, status text,
               governorate_id smallint, delegation_id integer)
language sql stable security definer set search_path = public as $$
  select c.id, c.author_id, p.business_name, p.account_kind, p.photo_path, c.kind, c.title, c.body, c.image_path,
         c.created_at, c.updated_at, c.likes_count, c.comments_count, c.comments_disabled,
         exists (select 1 from post_likes l where l.post_id = c.id and l.user_id = auth.uid()),
         exists (select 1 from client_saves s where s.user_id = auth.uid() and s.kind = 'post' and s.ref_id = c.id),
         exists (select 1 from favorites f where f.user_id = auth.uid() and f.professional_id = c.author_id),
         c.author_id = auth.uid(), c.status, c.governorate_id, c.delegation_id
    from community_posts c
    join professional_profiles p on p.user_id = c.author_id
   where auth.uid() is not null
     and (c.status = 'approved' or (p_scope = 'mine' and c.author_id = auth.uid()))
     and (p_kind is null or c.kind = p_kind)
     and (p_before is null or c.created_at < p_before)
     and case p_scope
           when 'mine' then c.author_id = auth.uid()
           when 'following' then exists (select 1 from favorites f where f.user_id = auth.uid() and f.professional_id = c.author_id)
           else (p_governorate is null or c.governorate_id = p_governorate)
                and (p_delegation is null or c.delegation_id is null or c.delegation_id = p_delegation)
         end
   order by c.created_at desc
   limit least(greatest(coalesce(p_limit, 20), 1), 50)
$$;

create or replace function public.live_post(p_id uuid)
returns table (id uuid, author_id uuid, business_name text, account_kind text, photo_path text, kind text,
               title text, body text, image_path text, created_at timestamptz, updated_at timestamptz,
               likes_count integer, comments_count integer, comments_disabled boolean,
               liked boolean, saved boolean, following boolean, mine boolean, status text,
               governorate_id smallint, delegation_id integer)
language sql stable security definer set search_path = public as $$
  select c.id, c.author_id, p.business_name, p.account_kind, p.photo_path, c.kind, c.title, c.body, c.image_path,
         c.created_at, c.updated_at, c.likes_count, c.comments_count, c.comments_disabled,
         exists (select 1 from post_likes l where l.post_id = c.id and l.user_id = auth.uid()),
         exists (select 1 from client_saves s where s.user_id = auth.uid() and s.kind = 'post' and s.ref_id = c.id),
         exists (select 1 from favorites f where f.user_id = auth.uid() and f.professional_id = c.author_id),
         c.author_id = auth.uid(), c.status, c.governorate_id, c.delegation_id
    from community_posts c
    join professional_profiles p on p.user_id = c.author_id
   where c.id = p_id and auth.uid() is not null and (c.status = 'approved' or c.author_id = auth.uid())
$$;

-- ===== 4. J'aime / commentaires =====
create or replace function public.live_toggle_like(p_post uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); liked boolean; n integer;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if not exists (select 1 from community_posts where id = p_post and status = 'approved') then
    raise exception 'Publication introuvable.';
  end if;
  if exists (select 1 from post_likes where post_id = p_post and user_id = uid) then
    delete from post_likes where post_id = p_post and user_id = uid; liked := false;
  else
    insert into post_likes (post_id, user_id) values (p_post, uid); liked := true;
  end if;
  update community_posts set likes_count = (select count(*) from post_likes where post_id = p_post)
   where id = p_post returning likes_count into n;
  return jsonb_build_object('liked', liked, 'count', n);
end $$;

create or replace function public.live_comments(p_post uuid)
returns table (id uuid, user_id uuid, author_name text, body text, created_at timestamptz, mine boolean, can_delete boolean)
language sql stable security definer set search_path = public as $$
  select m.id, m.user_id,
         coalesce(pp.business_name, nullif(btrim(coalesce(pr.first_name, '') || ' ' || left(coalesce(pr.last_name, ''), 1)), ''), 'Client'),
         m.body, m.created_at, m.user_id = auth.uid(),
         m.user_id = auth.uid() or c.author_id = auth.uid()
    from post_comments m
    join community_posts c on c.id = m.post_id
    join profiles pr on pr.id = m.user_id
    left join professional_profiles pp on pp.user_id = m.user_id
   where m.post_id = p_post and m.status = 'visible' and c.status = 'approved' and auth.uid() is not null
   order by m.created_at
   limit 300
$$;

create or replace function public.live_comment(p_post uuid, p_body text) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); c community_posts%rowtype; cid uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  select * into c from community_posts where id = p_post and status = 'approved';
  if not found then raise exception 'Publication introuvable.'; end if;
  if c.comments_disabled then raise exception 'Les commentaires sont fermés pour cette publication.'; end if;
  if char_length(btrim(coalesce(p_body, ''))) not between 1 and 500 then
    raise exception 'Commentaire de 1 à 500 caractères.';
  end if;
  if (select count(*) from post_comments where user_id = uid and created_at > now() - interval '10 minutes') >= 10 then
    raise exception 'Trop de commentaires d''un coup. Réessayez dans quelques minutes.';
  end if;
  insert into post_comments (post_id, user_id, body) values (p_post, uid, btrim(p_body)) returning id into cid;
  update community_posts set comments_count = comments_count + 1 where id = p_post;
  if c.author_id <> uid and not exists (
       select 1 from notifications n where n.user_id = c.author_id and n.kind = 'live_comment'
          and n.data->>'post_id' = p_post::text and n.is_read = false) then
    perform public.notify(c.author_id, 'live_comment',
      jsonb_build_object('post_id', p_post, 'title', c.title, 'preview', left(btrim(p_body), 80)));
  end if;
  return cid;
end $$;

create or replace function public.live_delete_comment(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare pid uuid;
begin
  delete from post_comments m using community_posts c
   where m.id = p_id and c.id = m.post_id and (m.user_id = auth.uid() or c.author_id = auth.uid())
  returning m.post_id into pid;
  if pid is null then raise exception 'Commentaire introuvable.'; end if;
  update community_posts set comments_count = greatest(comments_count - 1, 0) where id = pid;
end $$;

-- ===== 5. Signaler (posts et commentaires) =====
create or replace function public.report_content(p_type text, p_target uuid, p_reason text, p_details text)
returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); ok boolean := false; pid uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if (select count(*) from reports where reporter_id = uid and created_at > now() - interval '24 hours') >= 20 then
    raise exception 'Trop de signalements aujourd''hui.';
  end if;
  if p_type = 'review' then
    ok := exists (select 1 from reviews where id = p_target and professional_id = uid);
  elsif p_type = 'conversation' then
    ok := public.conv_member(p_target);
  elsif p_type = 'professional' then
    ok := exists (select 1 from professional_profiles where user_id = p_target and user_id <> uid);
  elsif p_type = 'post' then
    ok := exists (select 1 from community_posts where id = p_target and author_id <> uid and status = 'approved');
  elsif p_type = 'comment' then
    ok := exists (select 1 from post_comments where id = p_target and user_id <> uid and status = 'visible');
  end if;
  if not ok then raise exception 'Signalement impossible.'; end if;
  if exists (select 1 from reports where reporter_id = uid and target_type = p_type and target_id = p_target) then
    raise exception 'Vous avez déjà signalé ce contenu.';
  end if;
  insert into reports (reporter_id, target_type, target_id, reason, details)
  values (uid, p_type, p_target, p_reason, nullif(trim(p_details), ''));
  -- 3 signalements différents → masqué en attendant l'administration
  if p_type = 'post' and (select count(*) from reports where target_type = 'post' and target_id = p_target and status = 'open') >= 3 then
    update community_posts set status = 'hidden' where id = p_target;
  elsif p_type = 'comment' and (select count(*) from reports where target_type = 'comment' and target_id = p_target and status = 'open') >= 3 then
    update post_comments set status = 'hidden' where id = p_target;
    select post_id into pid from post_comments where id = p_target;
    update community_posts set comments_count = greatest(comments_count - 1, 0) where id = pid;
  end if;
end $$;

-- ===== 6. Administration =====
create or replace function public.admin_list_live(p_status text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('reports', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select c.id, c.kind, c.title, c.body, c.image_path, c.status, c.created_at, c.likes_count, c.comments_count,
           c.comments_disabled, p.business_name,
           (select count(*) from reports r where r.target_type = 'post' and r.target_id = c.id and r.status = 'open') as open_reports
      from community_posts c join professional_profiles p on p.user_id = c.author_id
     where (coalesce(p_status, '') = '' or c.status = p_status)
     order by c.created_at desc limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_set_post_status(p_id uuid, p_status text, p_comments_disabled boolean default null)
returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('reports');
  if p_status not in ('approved', 'hidden') then raise exception 'Statut invalide.'; end if;
  update community_posts set status = p_status,
         comments_disabled = coalesce(p_comments_disabled, comments_disabled)
   where id = p_id;
  if not found then raise exception 'Publication introuvable.'; end if;
  update reports set status = 'reviewed' where target_type = 'post' and target_id = p_id and status = 'open';
  perform public.admin_log(a, 'post_' || p_status, 'post', p_id::text, '{}'::jsonb);
  return 'ok';
end $$;

create or replace function public.admin_set_comment_status(p_id uuid, p_status text) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; pid uuid; old text;
begin
  a := public.admin_begin('reports');
  if p_status not in ('visible', 'hidden') then raise exception 'Statut invalide.'; end if;
  select post_id, status into pid, old from post_comments where id = p_id;
  if pid is null then raise exception 'Commentaire introuvable.'; end if;
  update post_comments set status = p_status where id = p_id;
  if old <> p_status then
    update community_posts set comments_count = greatest(comments_count + case when p_status = 'visible' then 1 else -1 end, 0)
     where id = pid;
  end if;
  update reports set status = 'reviewed' where target_type = 'comment' and target_id = p_id and status = 'open';
  perform public.admin_log(a, 'comment_' || p_status, 'comment', p_id::text, '{}'::jsonb);
  return 'ok';
end $$;

-- Liste des signalements : afficher aussi le contenu des posts / commentaires
do $$
declare d text;
begin
  select pg_get_functiondef('public.admin_list_reports(text)'::regprocedure) into d;
  if position('''post'' then' in d) = 0 then
    d := replace(d, '           end as target',
      '             when ''post'' then (select jsonb_build_object(''title'', c.title, ''body'', left(c.body, 300), ''status'', c.status,
                                   ''pro'', public.admin_person(c.author_id)) from community_posts c where c.id = r.target_id)
             when ''comment'' then (select jsonb_build_object(''comment'', m.body, ''status'', m.status,
                                   ''client'', public.admin_person(m.user_id)) from post_comments m where m.id = r.target_id)
           end as target');
    execute d;
  end if;
end $$;

-- Droits : uniquement les comptes connectés
do $$
declare f text;
begin
  foreach f in array array[
    'live_publish(text,text,text,text)', 'live_update(uuid,text,text,text,text,boolean)', 'live_delete(uuid)',
    'live_feed(text,smallint,integer,text,timestamptz,integer)', 'live_post(uuid)', 'live_toggle_like(uuid)',
    'live_comments(uuid)', 'live_comment(uuid,text)', 'live_delete_comment(uuid)', 'report_content(text,uuid,text,text)',
    'admin_list_live(text)', 'admin_set_post_status(uuid,text,boolean)', 'admin_set_comment_status(uuid,text)']
  loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Enregistrer un post (favoris)
create or replace function public.toggle_save(p_kind text, p_ref uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if p_kind not in ('product', 'promotion', 'flash', 'post') then raise exception 'Type invalide.'; end if;
  if exists (select 1 from client_saves where user_id = uid and kind = p_kind and ref_id = p_ref) then
    delete from client_saves where user_id = uid and kind = p_kind and ref_id = p_ref;
    return false;
  end if;
  if (select count(*) from client_saves where user_id = uid) >= 300 then
    raise exception 'Maximum 300 favoris.';
  end if;
  if p_kind = 'product' and not exists (select 1 from commerce_products where id = p_ref and deleted_at is null) then
    raise exception 'Produit introuvable.';
  elsif p_kind = 'promotion' and not exists (select 1 from promotions where id = p_ref and status = 'approved') then
    raise exception 'Offre introuvable.';
  elsif p_kind = 'flash' and not exists (select 1 from flash_offers where id = p_ref) then
    raise exception 'Offre introuvable.';
  elsif p_kind = 'post' and not exists (select 1 from community_posts where id = p_ref and status = 'approved') then
    raise exception 'Publication introuvable.';
  end if;
  insert into client_saves (user_id, kind, ref_id) values (uid, p_kind, p_ref) on conflict do nothing;
  return true;
end $$;
revoke execute on function public.toggle_save(text, uuid) from public, anon;
grant execute on function public.toggle_save(text, uuid) to authenticated;

-- Mes favoris : les posts enregistrés aussi
create or replace function public.my_saves() returns table (
  kind text, ref_id uuid, saved_at timestamptz, title text, subtitle text, image_path text,
  owner_id uuid, business_name text, price numeric, flash_price numeric, availability text,
  ends_at timestamptz, still_active boolean)
language sql stable security definer set search_path = public as $$
  select s.kind, s.ref_id, s.created_at, cp.title, cp.description, cp.image_path,
         cp.commerce_id, p.business_name, cp.price, public.product_flash_price(cp.id), cp.availability,
         null::timestamptz, (cp.is_active and cp.deleted_at is null)
    from client_saves s
    join commerce_products cp on cp.id = s.ref_id
    join professional_profiles p on p.user_id = cp.commerce_id
   where s.user_id = auth.uid() and s.kind = 'product'
  union all
  select s.kind, s.ref_id, s.created_at, pm.title, pm.body, pm.image_path,
         pm.owner_id, p.business_name, null, null, null,
         pm.ends_at::timestamptz, (pm.status = 'approved' and pm.ends_at >= public.tn_today())
    from client_saves s
    join promotions pm on pm.id = s.ref_id
    join professional_profiles p on p.user_id = pm.owner_id
   where s.user_id = auth.uid() and s.kind = 'promotion'
  union all
  select s.kind, s.ref_id, s.created_at, f.title, f.details, cp.image_path,
         f.owner_id, p.business_name, cp.price, f.flash_price, null,
         f.ends_at, f.ends_at > now()
    from client_saves s
    join flash_offers f on f.id = s.ref_id
    join professional_profiles p on p.user_id = f.owner_id
    left join commerce_products cp on cp.id = f.product_id
   where s.user_id = auth.uid() and s.kind = 'flash'
  union all
  select s.kind, s.ref_id, s.created_at, c.title, left(c.body, 200), c.image_path,
         c.author_id, p.business_name, null, null, null, null::timestamptz, c.status = 'approved'
    from client_saves s
    join community_posts c on c.id = s.ref_id
    join professional_profiles p on p.user_id = c.author_id
   where s.user_id = auth.uid() and s.kind = 'post'
  order by 3 desc
$$;
revoke execute on function public.my_saves() from public, anon;
grant execute on function public.my_saves() to authenticated;
