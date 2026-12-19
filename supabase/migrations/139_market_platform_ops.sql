-- LENA : vérification du numéro par SMS envoyé PAR le client (secours), aide en direct avec LENA,
-- catégories gérées par l'admin, modération des avis, équipe avec droits limités, sauvegarde quotidienne et alertes.

-- ================================================================ Équipe : droits limités (support, commandes, modération)
create table if not exists mk.staff (
  user_id uuid primary key references auth.users(id) on delete cascade,
  areas text[] not null default '{}',
  added_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
alter table mk.staff enable row level security;

create or replace function mk.staff_can(p_area text) returns boolean language sql stable security definer set search_path = mk, public as $$
  select mk.is_admin() or exists (select 1 from mk.staff s where s.user_id = auth.uid() and (p_area = 'any' or p_area = any(s.areas)))
$$;

create or replace function public.mk_my_staff() returns text[] language sql stable security definer set search_path = mk, public as $$
  select case when mk.is_admin() then array['admin', 'support', 'orders', 'moderation'] else coalesce((select areas from mk.staff where user_id = auth.uid()), '{}') end
$$;

create or replace function public.mk_admin_staff() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('user_id', s.user_id, 'areas', s.areas, 'email', u.email,
      'name', (select full_name from mk.accounts where user_id = s.user_id), 'at', s.created_at) order by s.created_at), '[]')
    from mk.staff s join auth.users u on u.id = s.user_id);
end $$;

create or replace function public.mk_admin_staff_set(p_email text, p_areas text[]) returns void language plpgsql security definer set search_path = mk, public as $$
declare u uuid;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select id into u from auth.users where lower(email) = lower(btrim(p_email));
  if u is null then raise exception 'Aucun compte avec cet e-mail : la personne doit d''abord créer son compte LENA.'; end if;
  if exists (select 1 from unnest(coalesce(p_areas, '{}')) a where a not in ('support', 'orders', 'moderation')) then raise exception 'Droit inconnu.'; end if;
  if coalesce(array_length(p_areas, 1), 0) = 0 then
    delete from mk.staff where user_id = u;
    perform mk.alog('staff_remove', 'staff', p_email, null);
  else
    insert into mk.staff (user_id, areas, added_by) values (u, p_areas, auth.uid())
    on conflict (user_id) do update set areas = excluded.areas, added_by = excluded.added_by;
    perform mk.alog('staff_set', 'staff', p_email, array_to_string(p_areas, ', '));
    perform mk.notify(u, 'staff_added', jsonb_build_object('areas', p_areas));
  end if;
end $$;

-- Les fonctions admin du quotidien acceptent aussi l'équipe selon ses droits
do $$
declare f text; area text; def text;
begin
  for f, area in values
    ('public.mk_admin_orders(text, text)', 'orders'), ('public.mk_admin_order_action(uuid, text, text, uuid, text)', 'orders'),
    ('public.mk_admin_requests(text)', 'orders'), ('public.mk_admin_request_status(uuid, text, numeric, text)', 'orders'),
    ('public.mk_admin_request_decide(uuid, text, uuid, text)', 'orders'), ('public.mk_admin_search(text)', 'any'),
    ('public.mk_admin_inbox()', 'any'), ('public.mk_admin_customers(text)', 'support'),
    ('public.mk_admin_disputes(text)', 'support'), ('public.mk_admin_dispute_resolve(uuid, text, text)', 'support'),
    ('public.mk_admin_reports(text)', 'moderation'), ('public.mk_admin_report_close(uuid, text, text)', 'moderation'),
    ('public.mk_admin_products(text, boolean)', 'moderation'), ('public.mk_admin_product_hide(uuid, boolean, text)', 'moderation')
  loop
    def := pg_get_functiondef(f::regprocedure);
    def := replace(def, 'if not mk.is_admin() then', format('if not mk.staff_can(%L) then', area));
    execute def;
  end loop;
end $$;

-- « Moi » : ajoute les droits d'équipe
create or replace function public.mk_me() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'account', (select to_jsonb(a) - 'phone8' from mk.accounts a where a.user_id = auth.uid()),
    'addresses', (select coalesce(jsonb_agg(to_jsonb(x) order by x.is_default desc, x.created_at), '[]') from mk.addresses x where x.user_id = auth.uid()),
    'merchant', (select jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'verification', m.verification, 'review_note', m.review_note,
                   'subscribed_until', m.subscribed_until) from mk.merchants m where m.owner_id = auth.uid()),
    'company', (select jsonb_build_object('id', c.id, 'name', c.name, 'status', c.status, 'review_note', c.review_note) from mk.companies c
                 where c.id = mk.my_company('manager')),
    'driver', (select jsonb_build_object('company_id', c.id, 'company', c.name) from mk.company_members cm join mk.companies c on c.id = cm.company_id
                where cm.user_id = auth.uid() and cm.role = 'driver' and cm.active and c.status = 'approved' limit 1),
    'admin', mk.is_admin(),
    'staff', public.mk_my_staff())
$$;

-- ================================================================ Vérification du numéro : le client envoie un SMS à LENA
create table if not exists mk.phone_claims (
  user_id uuid primary key references auth.users(id) on delete cascade,
  phone8 text not null,
  token text not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create unique index if not exists mk_phone_claims_token on mk.phone_claims (token);
alter table mk.phone_claims enable row level security;

create or replace function public.mk_phone_claim_start(p_phone text) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare p8 text := mk.phone8(p_phone); tok text; inbox text := (select value->>'sms_inbox' from mk.settings where key = 'platform');
begin
  if auth.uid() is null then raise exception 'Connectez-vous.'; end if;
  if p8 is null then raise exception 'Numéro invalide.'; end if;
  if coalesce(inbox, '') = '' then raise exception 'La vérification par SMS envoyé n''est pas encore ouverte.'; end if;
  if exists (select 1 from mk.accounts where phone8 = p8 and phone_verified_at is not null and user_id <> auth.uid()) then
    raise exception 'Ce numéro est déjà vérifié sur un autre compte.';
  end if;
  loop
    tok := lpad((floor(random() * 100000))::int::text, 5, '0');
    exit when not exists (select 1 from mk.phone_claims where token = tok and expires_at > now());
  end loop;
  delete from mk.phone_claims where token = tok;
  insert into mk.phone_claims (user_id, phone8, token, expires_at) values (auth.uid(), p8, tok, now() + interval '30 minutes')
  on conflict (user_id) do update set phone8 = excluded.phone8, token = excluded.token, expires_at = excluded.expires_at, created_at = now();
  return jsonb_build_object('text', 'LENA ' || tok, 'to', inbox);
end $$;

-- Appelée par la passerelle SMS (clé serveur) quand un SMS arrive
create or replace function public.mk_phone_claim_receive(p_from text, p_text text) returns boolean language plpgsql security definer set search_path = mk, public as $$
declare tok text := substring(coalesce(p_text, '') from '(\d{5})'); c mk.phone_claims; p8 text := mk.phone8(p_from);
begin
  if tok is null or p8 is null then return false; end if;
  select * into c from mk.phone_claims where token = tok and expires_at > now();
  if c.user_id is null or c.phone8 <> p8 then return false; end if;
  if exists (select 1 from mk.accounts where phone8 = p8 and phone_verified_at is not null and user_id <> c.user_id) then return false; end if;
  insert into mk.accounts (user_id, phone, phone8, phone_verified_at) values (c.user_id, '+216' || p8, p8, now())
  on conflict (user_id) do update set phone = excluded.phone, phone8 = excluded.phone8, phone_verified_at = now(), updated_at = now();
  delete from mk.phone_claims where user_id = c.user_id;
  perform mk.notify(c.user_id, 'phone_verified', '{}'::jsonb);
  return true;
end $$;
revoke all on function public.mk_phone_claim_receive(text, text) from public, anon, authenticated;
grant execute on function public.mk_phone_claim_receive(text, text) to service_role;

-- ================================================================ Aide en direct avec LENA
create table if not exists mk.support_threads (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'client',
  subject text,
  status text not null default 'open' check (status in ('open', 'closed')),
  last_at timestamptz not null default now(),
  unread_admin int not null default 0, unread_user int not null default 0,
  created_at timestamptz not null default now()
);
create table if not exists mk.support_messages (
  id bigserial primary key,
  thread_id uuid not null references mk.support_threads(id) on delete cascade,
  from_admin boolean not null default false,
  author uuid references auth.users(id),
  body text, image text,
  created_at timestamptz not null default now()
);
create index if not exists mk_support_messages_thread on mk.support_messages (thread_id, id);
alter table mk.support_threads enable row level security;
alter table mk.support_messages enable row level security;

create or replace function public.mk_support_my() returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare th mk.support_threads;
begin
  if auth.uid() is null then raise exception 'Connectez-vous.'; end if;
  select * into th from mk.support_threads where user_id = auth.uid() order by last_at desc limit 1;
  if th.id is not null then update mk.support_threads set unread_user = 0 where id = th.id; end if;
  return jsonb_build_object('thread', to_jsonb(th),
    'messages', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'from_admin', m.from_admin, 'body', m.body, 'image', m.image, 'at', m.created_at) order by m.id), '[]')
                   from mk.support_messages m where m.thread_id = th.id));
end $$;

create or replace function public.mk_support_send(p_body text, p_image text, p_role text) returns void language plpgsql security definer set search_path = mk, public as $$
declare th mk.support_threads; n int;
begin
  if auth.uid() is null then raise exception 'Connectez-vous.'; end if;
  if char_length(btrim(coalesce(p_body, ''))) < 1 and p_image is null then raise exception 'Message vide.'; end if;
  select count(*) into n from mk.support_messages m join mk.support_threads t on t.id = m.thread_id
   where t.user_id = auth.uid() and not m.from_admin and m.created_at > now() - interval '1 hour';
  if n >= 30 then raise exception 'Trop de messages, réessayez plus tard.'; end if;
  select * into th from mk.support_threads where user_id = auth.uid() and status = 'open' order by last_at desc limit 1;
  if th.id is null then
    insert into mk.support_threads (user_id, role, subject) values (auth.uid(), coalesce(nullif(p_role, ''), 'client'), left(btrim(coalesce(p_body, 'Photo')), 80)) returning * into th;
    perform mk.notify_admins('support_new', jsonb_build_object('thread_id', th.id, 'preview', left(btrim(coalesce(p_body, '')), 80)));
  end if;
  insert into mk.support_messages (thread_id, from_admin, author, body, image) values (th.id, false, auth.uid(), left(btrim(coalesce(p_body, '')), 2000), p_image);
  update mk.support_threads set last_at = now(), unread_admin = unread_admin + 1, status = 'open' where id = th.id;
end $$;

create or replace function public.mk_admin_support(p_status text default 'open') returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.staff_can('support') then raise exception 'Réservé à l''équipe LENA.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'role', t.role, 'subject', t.subject, 'status', t.status, 'last_at', t.last_at,
      'unread', t.unread_admin, 'name', a.full_name, 'phone', a.phone,
      'last', (select body from mk.support_messages m where m.thread_id = t.id order by id desc limit 1)) order by t.unread_admin > 0 desc, t.last_at desc), '[]')
    from mk.support_threads t left join mk.accounts a on a.user_id = t.user_id
   where p_status is null or t.status = p_status);
end $$;

create or replace function public.mk_admin_support_thread(p_id uuid) returns jsonb language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.staff_can('support') then raise exception 'Réservé à l''équipe LENA.'; end if;
  update mk.support_threads set unread_admin = 0 where id = p_id;
  return jsonb_build_object('thread', (select to_jsonb(t) || jsonb_build_object('name', a.full_name, 'phone', a.phone, 'email', (select email from auth.users where id = t.user_id))
                                        from mk.support_threads t left join mk.accounts a on a.user_id = t.user_id where t.id = p_id),
    'messages', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'from_admin', m.from_admin, 'body', m.body, 'image', m.image, 'at', m.created_at) order by m.id), '[]')
                   from mk.support_messages m where m.thread_id = p_id));
end $$;

create or replace function public.mk_admin_support_reply(p_id uuid, p_body text, p_close boolean default false) returns void language plpgsql security definer set search_path = mk, public as $$
declare th mk.support_threads;
begin
  if not mk.staff_can('support') then raise exception 'Réservé à l''équipe LENA.'; end if;
  select * into th from mk.support_threads where id = p_id;
  if th.id is null then raise exception 'Conversation introuvable.'; end if;
  if char_length(btrim(coalesce(p_body, ''))) > 0 then
    insert into mk.support_messages (thread_id, from_admin, author, body) values (p_id, true, auth.uid(), left(btrim(p_body), 2000));
    update mk.support_threads set last_at = now(), unread_user = unread_user + 1 where id = p_id;
    perform mk.notify(th.user_id, 'support_reply', jsonb_build_object('preview', left(btrim(p_body), 80)));
  end if;
  if p_close then update mk.support_threads set status = 'closed' where id = p_id; end if;
end $$;

-- ================================================================ Catégories gérées par l'admin
create or replace function public.mk_admin_category_save(p_id int, p_fr text, p_ar text, p_en text, p_icon text, p_sort int) returns int language plpgsql security definer set search_path = mk, public as $$
declare rid int; sl text;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(btrim(coalesce(p_fr, ''))) < 2 then raise exception 'Nom en français obligatoire.'; end if;
  if p_id is null then
    sl := lower(regexp_replace(translate(btrim(p_fr), 'éèêëàâäîïôöùûüç', 'eeeeaaaiioouuuc'), '[^a-zA-Z0-9]+', '-', 'g'));
    while exists (select 1 from mk.categories where slug = sl) loop sl := sl || '-' || floor(random() * 90 + 10)::int; end loop;
    insert into mk.categories (slug, name_fr, name_ar, name_en, icon, sort)
    values (sl, btrim(p_fr), coalesce(nullif(btrim(p_ar), ''), btrim(p_fr)), coalesce(nullif(btrim(p_en), ''), btrim(p_fr)), nullif(btrim(p_icon), ''),
            coalesce(p_sort, (select coalesce(max(sort), 0) + 1 from mk.categories)))
    returning id into rid;
  else
    update mk.categories set name_fr = btrim(p_fr), name_ar = coalesce(nullif(btrim(p_ar), ''), name_ar), name_en = coalesce(nullif(btrim(p_en), ''), name_en),
           icon = coalesce(nullif(btrim(p_icon), ''), icon), sort = coalesce(p_sort, sort)
     where id = p_id returning id into rid;
    if rid is null then raise exception 'Catégorie introuvable.'; end if;
  end if;
  perform mk.alog('category_save', 'category', btrim(p_fr), null);
  return rid;
end $$;

create or replace function public.mk_admin_category_move(p_id int, p_dir int) returns void language plpgsql security definer set search_path = mk, public as $$
declare me mk.categories; other mk.categories;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select * into me from mk.categories where id = p_id;
  if me.id is null then raise exception 'Catégorie introuvable.'; end if;
  if p_dir < 0 then select * into other from mk.categories where sort < me.sort or (sort = me.sort and id < me.id) order by sort desc, id desc limit 1;
  else select * into other from mk.categories where sort > me.sort or (sort = me.sort and id > me.id) order by sort, id limit 1; end if;
  if other.id is null then return; end if;
  update mk.categories set sort = other.sort where id = me.id;
  update mk.categories set sort = me.sort where id = other.id;
  if me.sort = other.sort then update mk.categories set sort = sort + case when p_dir < 0 then -1 else 1 end where id = me.id; end if;
end $$;

create or replace function public.mk_admin_category_delete(p_id int) returns void language plpgsql security definer set search_path = mk, public as $$
declare n int;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select count(*) into n from mk.products where category_id = p_id;
  if n > 0 then raise exception 'Impossible : % produit(s) utilisent cette catégorie. Changez-les d''abord.', n; end if;
  delete from mk.categories where id = p_id;
  perform mk.alog('category_delete', 'category', p_id::text, null);
end $$;

-- ================================================================ Avis : modération
alter table mk.reviews add column if not exists hidden_at timestamptz;
alter table mk.reviews add column if not exists hidden_reason text;

create or replace function mk.refresh_rating(p_merchant uuid) returns void language sql security definer set search_path = mk, public as $$
  update mk.merchants set rating = (select round(avg(rating)::numeric, 1) from mk.reviews where merchant_id = p_merchant and hidden_at is null),
    ratings_count = (select count(*) from mk.reviews where merchant_id = p_merchant and hidden_at is null) where id = p_merchant
$$;

create or replace function public.mk_store_reviews(p_merchant uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('rating', r.rating, 'comment', r.comment, 'reply', r.reply, 'at', r.created_at, 'photos', r.photos,
      'verified', true, 'name', split_part(coalesce(a.full_name, ''), ' ', 1)) order by r.created_at desc), '[]')
    from (select * from mk.reviews where merchant_id = p_merchant and hidden_at is null order by created_at desc limit 50) r left join mk.accounts a on a.user_id = r.client_id
$$;

create or replace function public.mk_admin_reviews(p_hidden boolean default false) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.staff_can('moderation') then raise exception 'Réservé à l''équipe LENA.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('order_id', r.order_id, 'rating', r.rating, 'comment', r.comment, 'photos', r.photos, 'at', r.created_at,
      'hidden', r.hidden_at is not null, 'hidden_reason', r.hidden_reason, 'merchant', m.name, 'client', a.full_name) order by r.created_at desc), '[]')
    from (select * from mk.reviews where (p_hidden and hidden_at is not null) or (not p_hidden) order by created_at desc limit 200) r
    join mk.merchants m on m.id = r.merchant_id left join mk.accounts a on a.user_id = r.client_id);
end $$;

create or replace function public.mk_admin_review_hide(p_order uuid, p_hide boolean, p_reason text) returns void language plpgsql security definer set search_path = mk, public as $$
declare r mk.reviews;
begin
  if not mk.staff_can('moderation') then raise exception 'Réservé à l''équipe LENA.'; end if;
  if p_hide and char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  update mk.reviews set hidden_at = case when p_hide then now() end, hidden_reason = case when p_hide then left(p_reason, 300) end where order_id = p_order returning * into r;
  if r.order_id is null then raise exception 'Avis introuvable.'; end if;
  perform mk.refresh_rating(r.merchant_id);
  perform mk.alog(case when p_hide then 'review_hide' else 'review_show' end, 'review', r.rating || '★', p_reason);
end $$;

-- ================================================================ Sauvegarde quotidienne (7 jours) + alertes de santé
create schema if not exists mk_backup;
revoke all on schema mk_backup from public, anon, authenticated;

create or replace function mk.daily_backup() returns int language plpgsql security definer set search_path = mk, public as $$
declare t text; d text := to_char(now(), 'dy'); n int := 0;
begin
  for t in select tablename from pg_tables where schemaname = 'mk' loop
    execute format('drop table if exists mk_backup.%I', t || '_' || d);
    execute format('create table mk_backup.%I as table mk.%I', t || '_' || d, t);
    n := n + 1;
  end loop;
  insert into mk.admin_log (admin_id, action, target, target_id, note) values (null, 'backup', 'mk', d, n || ' tables');
  return n;
end $$;

create or replace function mk.health_check() returns int language plpgsql security definer set search_path = mk, public as $$
declare problems text[] := '{}'; x int;
begin
  -- tâches planifiées en échec
  begin
    select count(*) into x from cron.job_run_details d join cron.job j on j.jobid = d.jobid
     where j.jobname like 'lena-mk-%' and d.status = 'failed' and d.start_time > now() - interval '1 hour';
    if x > 0 then problems := problems || format('%s tâche(s) planifiée(s) en échec', x); end if;
  exception when others then null;
  end;
  -- colis bloqués et litiges qui s'accumulent
  select count(*) into x from mk.orders where status = 'awaiting_assignment' and updated_at < now() - interval '48 hours';
  if x >= 5 then problems := problems || format('%s colis sans société depuis 48 h', x); end if;
  select count(*) into x from mk.orders where status = 'pending_merchant' and created_at < now() - interval '30 hours';
  if x >= 5 then problems := problems || format('%s commandes non confirmées depuis 30 h', x); end if;
  -- aucune commande depuis longtemps alors qu'il y en avait (souci de l'application ?)
  if (select count(*) from mk.orders where created_at > now() - interval '7 days') >= 20
     and not exists (select 1 from mk.orders where created_at > now() - interval '24 hours') then
    problems := problems || 'Aucune commande depuis 24 h (vérifiez l''application)'::text;
  end if;
  if array_length(problems, 1) > 0
     and not exists (select 1 from mk.admin_log where action = 'health_alert' and at > now() - interval '6 hours') then
    perform mk.notify_admins('health_alert', jsonb_build_object('text', array_to_string(problems, ' · ')));
    insert into mk.admin_log (admin_id, action, target, note) values (null, 'health_alert', 'platform', array_to_string(problems, ' · '));
  end if;
  return coalesce(array_length(problems, 1), 0);
end $$;

do $$ begin
  perform cron.unschedule('lena-mk-backup') where exists (select 1 from cron.job where jobname = 'lena-mk-backup');
  perform cron.schedule('lena-mk-backup', '13 2 * * *', 'select mk.daily_backup()');
  perform cron.unschedule('lena-mk-health') where exists (select 1 from cron.job where jobname = 'lena-mk-health');
  perform cron.schedule('lena-mk-health', '7 * * * *', 'select mk.health_check()');
end $$;

-- ================================================================ Droits
do $$ declare f text; begin
  foreach f in array array['public.mk_my_staff()', 'public.mk_admin_staff()', 'public.mk_admin_staff_set(text, text[])', 'public.mk_me()',
    'public.mk_phone_claim_start(text)', 'public.mk_support_my()', 'public.mk_support_send(text, text, text)', 'public.mk_admin_support(text)',
    'public.mk_admin_support_thread(uuid)', 'public.mk_admin_support_reply(uuid, text, boolean)', 'public.mk_admin_category_save(int, text, text, text, text, int)',
    'public.mk_admin_category_move(int, int)', 'public.mk_admin_category_delete(int)', 'public.mk_admin_reviews(boolean)', 'public.mk_admin_review_hide(uuid, boolean, text)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function mk.daily_backup() from public, anon, authenticated;
revoke all on function mk.health_check() from public, anon, authenticated;
