-- Nouvelle app LENA — lot 4 : discussion par commande, notifications téléphone, guide des tailles,
-- photos dans les avis, bannières d'accueil, pages de partage.

-- ---------------------------------------------------------------- Discussion client ↔ commerçant (par commande)
create table if not exists mk.messages (
  id bigserial primary key,
  order_id uuid not null references mk.orders(id) on delete cascade,
  sender uuid not null references auth.users(id),
  role text not null check (role in ('client', 'merchant', 'admin')),
  body text, image text,
  created_at timestamptz not null default now(),
  check (coalesce(btrim(body), '') <> '' or image is not null)
);
create index if not exists mk_messages_order on mk.messages (order_id, id);
alter table mk.messages enable row level security;
revoke all on mk.messages from anon, authenticated;

create or replace function public.mk_messages(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare v text := (public.mk_order(p_order))->>'viewer';
begin
  if v not in ('client', 'merchant', 'admin') then raise exception 'Discussion réservée au client et au commerçant.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'role', role, 'body', body, 'image', image, 'at', created_at,
      'mine', sender = auth.uid()) order by id), '[]') from mk.messages where order_id = p_order);
end $$;
grant execute on function public.mk_messages(uuid) to authenticated;

create or replace function public.mk_message_send(p_order uuid, p_body text, p_image text default null) returns void
language plpgsql security definer set search_path = mk, public as $$
declare v text := (public.mk_order(p_order))->>'viewer'; o mk.orders; other uuid;
begin
  if v not in ('client', 'merchant', 'admin') then raise exception 'Discussion réservée au client et au commerçant.'; end if;
  if coalesce(btrim(p_body), '') = '' and p_image is null then raise exception 'Message vide.'; end if;
  if p_image is not null and p_image not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  if (select count(*) from mk.messages where sender = auth.uid() and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'Trop de messages, attendez un peu.';
  end if;
  select * into o from mk.orders where id = p_order;
  insert into mk.messages (order_id, sender, role, body, image) values (p_order, auth.uid(), v, left(btrim(coalesce(p_body, '')), 2000), p_image);
  other := case when v = 'client' then (select owner_id from mk.merchants where id = o.merchant_id) else o.client_id end;
  perform mk.notify(other, 'message', jsonb_build_object('order_id', p_order, 'number', o.number,
    'preview', left(coalesce(nullif(btrim(p_body), ''), '📷'), 80)));
end $$;
grant execute on function public.mk_message_send(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- Guide des tailles, photos dans les avis
alter table mk.products add column if not exists size_guide text;
alter table mk.reviews add column if not exists photos text[] not null default '{}';

create or replace function public.mk_product_size_guide(p_id uuid, p_guide text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  update mk.products set size_guide = nullif(left(btrim(coalesce(p_guide, '')), 3000), ''), updated_at = now() where id = p_id and merchant_id = mk.my_merchant();
  if not found then raise exception 'Produit introuvable.'; end if;
end $$;
grant execute on function public.mk_product_size_guide(uuid, text) to authenticated;

create or replace function public.mk_review_photos(p_order uuid, p_photos text[]) returns void language plpgsql security definer set search_path = mk, public as $$
declare x text;
begin
  if coalesce(array_length(p_photos, 1), 0) > 4 then raise exception '4 photos maximum.'; end if;
  foreach x in array coalesce(p_photos, '{}') loop
    if x not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  end loop;
  update mk.reviews set photos = coalesce(p_photos, '{}'), updated_at = now() where order_id = p_order and client_id = auth.uid();
  if not found then raise exception 'Donnez d''abord une note.'; end if;
end $$;
grant execute on function public.mk_review_photos(uuid, text[]) to authenticated;

create or replace function public.mk_store_reviews(p_merchant uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('rating', r.rating, 'comment', r.comment, 'reply', r.reply, 'at', r.created_at, 'photos', r.photos,
      'name', split_part(coalesce(a.full_name, ''), ' ', 1)) order by r.created_at desc), '[]')
    from (select * from mk.reviews where merchant_id = p_merchant order by created_at desc limit 50) r left join mk.accounts a on a.user_id = r.client_id
$$;
grant execute on function public.mk_store_reviews(uuid) to anon, authenticated;

-- ---------------------------------------------------------------- Bannières d'accueil (gérées par l'admin)
create table if not exists mk.banners (
  id uuid primary key default gen_random_uuid(),
  title text not null, subtitle text, image text,
  color text not null default '#1565D8',
  link_type text not null default 'none' check (link_type in ('none', 'product', 'store', 'category', 'search', 'url')),
  link_value text,
  sort int not null default 0,
  active boolean not null default true,
  starts_at timestamptz, ends_at timestamptz,
  created_at timestamptz not null default now()
);
alter table mk.banners enable row level security;
revoke all on mk.banners from anon, authenticated;

create or replace function public.mk_banners() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(to_jsonb(b) order by b.sort, b.created_at desc), '[]') from mk.banners b
   where b.active and (b.starts_at is null or b.starts_at <= now()) and (b.ends_at is null or b.ends_at > now())
$$;
grant execute on function public.mk_banners() to anon, authenticated;

create or replace function public.mk_admin_banners() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(b) order by b.sort, b.created_at desc), '[]') from mk.banners b);
end $$;
grant execute on function public.mk_admin_banners() to authenticated;

create or replace function public.mk_admin_banner_save(p_id uuid, p_title text, p_subtitle text, p_image text, p_color text,
  p_link_type text, p_link_value text, p_sort int, p_active boolean, p_days int) returns uuid language plpgsql security definer set search_path = mk, public as $$
declare rid uuid;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(btrim(coalesce(p_title, ''))) < 2 then raise exception 'Titre obligatoire.'; end if;
  if coalesce(p_color, '') !~ '^#[0-9A-Fa-f]{6}$' then p_color := '#1565D8'; end if;
  if p_id is null then
    insert into mk.banners (title, subtitle, image, color, link_type, link_value, sort, active, ends_at)
    values (btrim(p_title), p_subtitle, p_image, p_color, coalesce(p_link_type, 'none'), p_link_value, coalesce(p_sort, 0), coalesce(p_active, true),
            case when p_days > 0 then now() + make_interval(days => p_days) end)
    returning id into rid;
  else
    update mk.banners set title = btrim(p_title), subtitle = p_subtitle, image = p_image, color = p_color, link_type = coalesce(p_link_type, 'none'),
      link_value = p_link_value, sort = coalesce(p_sort, 0), active = coalesce(p_active, true),
      ends_at = case when p_days > 0 then now() + make_interval(days => p_days) when p_days = 0 then null else ends_at end
     where id = p_id returning id into rid;
  end if;
  perform public.admin_log(auth.uid(), 'mk_banner', 'mk_banner', rid::text, jsonb_build_object('title', p_title));
  return rid;
end $$;
grant execute on function public.mk_admin_banner_save(uuid, text, text, text, text, text, text, int, boolean, int) to authenticated;

create or replace function public.mk_admin_banner_delete(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  update mk.banners set active = false where id = p_id;
end $$;
grant execute on function public.mk_admin_banner_delete(uuid) to authenticated;

-- ---------------------------------------------------------------- Liste publique pour les pages de partage (aperçus WhatsApp / Facebook)
create or replace function public.mk_share_index() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'image', p.images[1],
                   'description', left(coalesce(p.description, ''), 200), 'store', m.name)), '[]')
                 from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.merchant_public(m)),
    'stores', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'image', coalesce(m.logo_path, m.cover_path),
                 'description', left(coalesce(m.description, ''), 200), 'verified', m.verification = 'approved')), '[]')
               from mk.merchants m where mk.merchant_public(m)))
$$;
grant execute on function public.mk_share_index() to anon, authenticated;

-- ---------------------------------------------------------------- Notifications téléphone de la nouvelle app
create table if not exists mk.push_tokens (
  token text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  platform text not null default 'web',
  updated_at timestamptz not null default now()
);
create index if not exists mk_push_tokens_user on mk.push_tokens (user_id);
alter table mk.push_tokens enable row level security;
revoke all on mk.push_tokens from anon, authenticated;

create or replace function public.mk_push_token_save(p_token text, p_platform text default 'web') returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if auth.uid() is null or char_length(coalesce(p_token, '')) < 20 then return; end if;
  insert into mk.push_tokens (token, user_id, platform, updated_at) values (p_token, auth.uid(), coalesce(p_platform, 'web'), now())
  on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
end $$;
grant execute on function public.mk_push_token_save(text, text) to authenticated;

create or replace function public.mk_push_token_delete(p_token text) returns void language sql security definer set search_path = mk, public as $$
  delete from mk.push_tokens where token = p_token and user_id = auth.uid()
$$;
grant execute on function public.mk_push_token_delete(text) to authenticated;

-- Chaque notification mk_… est envoyée au téléphone par la fonction mk-push (même secret que les notifications Lena)
create or replace function mk.trg_push() returns trigger language plpgsql security definer set search_path = public as $$
declare c record;
begin
  if new.kind not like 'mk\_%' then return new; end if;
  if not exists (select 1 from mk.push_tokens where user_id = new.user_id) then return new; end if;
  select * into c from public.push_config where id = 1;
  if c.function_url is null or c.secret is null then return new; end if;
  perform net.http_post(
    url := replace(c.function_url, '/functions/v1/push', '/functions/v1/mk-push'),
    body := jsonb_build_object('notification_id', new.id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret)
      || case when c.auth_key like 'eyJ%' then jsonb_build_object('Authorization', 'Bearer ' || c.auth_key, 'apikey', c.auth_key) else '{}'::jsonb end,
    timeout_milliseconds := 5000);
  return new;
exception when others then
  return new;
end $$;
drop trigger if exists mk_push_trg on public.notifications;
create trigger mk_push_trg after insert on public.notifications for each row when (new.kind like 'mk\_%') execute function mk.trg_push();

-- Lecture interne pour la fonction mk-push (clé serveur seulement)
create or replace function public.mk_push_payload(p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', n.id, 'kind', n.kind, 'data', n.data,
    'lang', coalesce((select language from mk.accounts where user_id = n.user_id), 'fr'),
    'tokens', (select coalesce(jsonb_agg(jsonb_build_object('token', token, 'platform', platform)), '[]') from mk.push_tokens where user_id = n.user_id),
    'unread', (select count(*) from public.notifications x where x.user_id = n.user_id and x.kind like 'mk\_%' and not x.is_read))
    from public.notifications n where n.id = p_id
$$;
revoke all on function public.mk_push_payload(uuid) from public, anon, authenticated;
grant execute on function public.mk_push_payload(uuid) to service_role;

create or replace function public.mk_push_forget(p_token text) returns void language sql security definer set search_path = mk, public as $$
  delete from mk.push_tokens where token = p_token
$$;
revoke all on function public.mk_push_forget(text) from public, anon, authenticated;
grant execute on function public.mk_push_forget(text) to service_role;
