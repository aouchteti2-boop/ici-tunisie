-- Questions des clients sur le site de la boutique (/b/<nom>) + réponses automatiques LENA IA (Gemini).
-- Le client écrit sans compte (jeton gardé dans son navigateur, seul son empreinte est stockée) ou avec son compte LENA.
-- Le commerçant répond depuis l'app. LENA IA répond selon le réglage du commerçant : jamais, après N minutes sans
-- réponse, tout de suite, ou la nuit seulement. Elle ne répond qu'avec les infos de la boutique, ne confirme ni commande,
-- ni promo, ni date de livraison, et passe la main au commerçant sinon.

alter table mk.merchants add column if not exists ai_chat jsonb not null default '{"mode":"off","delay":10}';

create table if not exists mk.shop_threads (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  token_hash text not null unique,
  client_id uuid,
  name text,
  product_id uuid,
  created_at timestamptz not null default now(),
  last_client_at timestamptz,
  last_reply_at timestamptz,
  merchant_seen_at timestamptz,
  ai_due_at timestamptz,
  ai_sent_at timestamptz
);
create index if not exists mk_shop_threads_merchant on mk.shop_threads (merchant_id, last_client_at desc);
create index if not exists mk_shop_threads_due on mk.shop_threads (ai_due_at) where ai_due_at is not null;
create table if not exists mk.shop_messages (
  id bigserial primary key,
  thread_id uuid not null references mk.shop_threads(id) on delete cascade,
  role text not null check (role in ('client', 'merchant', 'ai')),
  body text not null,
  handoff boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists mk_shop_messages_thread on mk.shop_messages (thread_id, id);
alter table mk.shop_threads enable row level security;
alter table mk.shop_messages enable row level security;
revoke all on mk.shop_threads, mk.shop_messages from anon, authenticated;

-- Quand LENA IA doit répondre, selon le réglage (heure de Tunis pour la nuit : 22 h – 8 h)
create or replace function mk.ai_chat_due_at(m mk.merchants, at timestamptz) returns timestamptz language sql stable set search_path = mk, public as $$
  select case coalesce(m.ai_chat->>'mode', 'off')
    when 'always' then at
    when 'delay' then at + make_interval(mins => greatest(1, least(coalesce((m.ai_chat->>'delay')::int, 10), 120)))
    when 'night' then case when extract(hour from at at time zone 'Africa/Tunis') >= 22 or extract(hour from at at time zone 'Africa/Tunis') < 8 then at end
    else null end
$$;

create or replace function mk.shop_thread_json(t mk.shop_threads, p_viewer text) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', t.id, 'name', t.name, 'product_id', t.product_id,
    'product', (select jsonb_build_object('id', p.id, 'name', p.name, 'image', p.images[1], 'price', p.price) from mk.products p where p.id = t.product_id),
    'messages', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'role', x.role, 'body', x.body, 'at', x.created_at, 'handoff', x.handoff) order by x.id)
      from (select * from mk.shop_messages where thread_id = t.id order by id desc limit 100) x), '[]'),
    'ai_on', (select coalesce(m.ai_chat->>'mode', 'off') <> 'off' from mk.merchants m where m.id = t.merchant_id))
$$;

-- Client : poser une question (sans compte : jeton aléatoire de 32 à 80 caractères gardé dans le navigateur)
create or replace function public.mk_shop_ask(p_slug text, p_token text, p_body text, p_name text default null, p_product uuid default null)
returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; t mk.shop_threads; h text; b text := left(btrim(coalesce(p_body, '')), 1000); n int;
begin
  if char_length(coalesce(p_token, '')) not between 32 and 80 or p_token !~ '^[A-Za-z0-9_-]+$' then raise exception 'Session invalide.'; end if;
  if char_length(b) < 2 then raise exception 'Écrivez votre question.'; end if;
  select x.* into m from mk.merchants x where lower(x.slug) = lower(btrim(p_slug)) and mk.site_visible(x);
  if m.id is null then raise exception 'Boutique introuvable.'; end if;
  if m.owner_id = auth.uid() then raise exception 'C''est votre boutique : répondez depuis l''app LENA.'; end if;
  h := encode(extensions.digest(p_token, 'sha256'), 'hex');
  select * into t from mk.shop_threads where token_hash = h;
  if t.id is not null and t.merchant_id <> m.id then raise exception 'Session invalide.'; end if;
  if t.id is null then
    select count(*) into n from mk.shop_threads where merchant_id = m.id and created_at > now() - interval '1 day';
    if n >= 300 then raise exception 'Trop de questions aujourd''hui pour cette boutique, réessayez demain.'; end if;
    insert into mk.shop_threads (merchant_id, token_hash, client_id, name, product_id)
    values (m.id, h, auth.uid(), nullif(left(btrim(coalesce(p_name, '')), 60), ''),
            (select id from mk.products where id = p_product and merchant_id = m.id and active))
    returning * into t;
  end if;
  select count(*) into n from mk.shop_messages where thread_id = t.id and role = 'client' and created_at > now() - interval '10 minutes';
  if n >= 10 then raise exception 'Trop de messages, attendez un peu.'; end if;
  insert into mk.shop_messages (thread_id, role, body) values (t.id, 'client', b);
  update mk.shop_threads set last_client_at = now(), client_id = coalesce(client_id, auth.uid()),
    name = coalesce(name, nullif(left(btrim(coalesce(p_name, '')), 60), '')),
    product_id = coalesce((select id from mk.products where id = p_product and merchant_id = m.id and active), product_id),
    ai_due_at = mk.ai_chat_due_at(m, now())
   where id = t.id returning * into t;
  -- Le commerçant est prévenu (une notification par fil toutes les 10 minutes au plus)
  if not exists (select 1 from public.notifications where user_id = m.owner_id and kind = 'mk_shop_question' and data->>'thread' = t.id::text
                   and created_at > now() - interval '10 minutes') then
    perform mk.notify(m.owner_id, 'shop_question', jsonb_build_object('thread', t.id, 'name', coalesce(t.name, ''), 'preview', left(b, 80)));
  end if;
  if t.ai_due_at is not null and t.ai_due_at <= now() then perform mk.ai_chat_kick(t.id); end if;
  return mk.shop_thread_json(t, 'client');
end $$;

create or replace function public.mk_shop_thread(p_slug text, p_token text) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare t mk.shop_threads;
begin
  if char_length(coalesce(p_token, '')) not between 32 and 80 then return null; end if;
  select t2.* into t from mk.shop_threads t2 join mk.merchants m on m.id = t2.merchant_id
   where t2.token_hash = encode(extensions.digest(p_token, 'sha256'), 'hex') and lower(m.slug) = lower(btrim(p_slug));
  if t.id is null then return null; end if;
  return mk.shop_thread_json(t, 'client');
end $$;

-- Commerçant (propriétaire ou équipe « commandes ») : fils, lecture, réponse, réglage
create or replace function public.mk_merchant_threads() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant_perm('orders');
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  return jsonb_build_object(
    'settings', (select ai_chat from mk.merchants where id = mid),
    'threads', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'last_client_at', t.last_client_at, 'last_reply_at', t.last_reply_at,
        'unread', t.last_client_at is not null and (t.merchant_seen_at is null or t.merchant_seen_at < t.last_client_at),
        'waiting', t.last_client_at is not null and (t.last_reply_at is null or t.last_reply_at < t.last_client_at),
        'last', (select jsonb_build_object('role', x.role, 'body', left(x.body, 120), 'at', x.created_at) from mk.shop_messages x where x.thread_id = t.id order by x.id desc limit 1),
        'product', (select p.name from mk.products p where p.id = t.product_id))
      order by coalesce(t.last_client_at, t.created_at) desc)
      from (select * from mk.shop_threads where merchant_id = mid order by coalesce(last_client_at, created_at) desc limit 200) t), '[]'),
    'ai_today', (select count(*) from mk.shop_messages x join mk.shop_threads t on t.id = x.thread_id
                  where t.merchant_id = mid and x.role = 'ai' and x.created_at > date_trunc('day', now() at time zone 'Africa/Tunis') at time zone 'Africa/Tunis'));
end $$;

create or replace function public.mk_merchant_thread(p_id uuid) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant_perm('orders'); t mk.shop_threads;
begin
  select * into t from mk.shop_threads where id = p_id and merchant_id = mid;
  if t.id is null then raise exception 'Conversation introuvable.'; end if;
  update mk.shop_threads set merchant_seen_at = now() where id = t.id;
  return mk.shop_thread_json(t, 'merchant');
end $$;

create or replace function public.mk_merchant_reply(p_id uuid, p_body text) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant_perm('orders'); t mk.shop_threads; b text := left(btrim(coalesce(p_body, '')), 2000);
begin
  select * into t from mk.shop_threads where id = p_id and merchant_id = mid for update;
  if t.id is null then raise exception 'Conversation introuvable.'; end if;
  if char_length(b) < 1 then raise exception 'Écrivez votre réponse.'; end if;
  insert into mk.shop_messages (thread_id, role, body) values (t.id, 'merchant', b);
  update mk.shop_threads set last_reply_at = now(), merchant_seen_at = now(), ai_due_at = null where id = t.id returning * into t;
  if t.client_id is not null then perform mk.notify(t.client_id, 'shop_answer', jsonb_build_object('thread', t.id, 'preview', left(b, 80))); end if;
  return mk.shop_thread_json(t, 'merchant');
end $$;

create or replace function public.mk_merchant_ai_chat_set(p_mode text, p_delay int default 10) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); v jsonb;
begin
  if mid is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  if p_mode not in ('off', 'delay', 'always', 'night') then raise exception 'Réglage inconnu.'; end if;
  v := jsonb_build_object('mode', p_mode, 'delay', greatest(1, least(coalesce(p_delay, 10), 120)));
  update mk.merchants set ai_chat = v, updated_at = now() where id = mid;
  if p_mode = 'off' then update mk.shop_threads set ai_due_at = null where merchant_id = mid and ai_due_at is not null; end if;
  return v;
end $$;

-- LENA IA : appel de la fonction serveur mk-ai-chat (même mécanisme que les notifications push)
create or replace function mk.ai_chat_kick(p_thread uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare c record;
begin
  select * into c from public.push_config where id = 1;
  if c.function_url is null or c.secret is null then return; end if;
  update mk.shop_threads set ai_due_at = null, ai_sent_at = now() where id = p_thread;
  perform net.http_post(
    url := replace(c.function_url, '/functions/v1/push', '/functions/v1/mk-ai-chat'),
    body := jsonb_build_object('thread', p_thread),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret)
      || case when c.auth_key like 'eyJ%' then jsonb_build_object('Authorization', 'Bearer ' || c.auth_key, 'apikey', c.auth_key) else '{}'::jsonb end,
    timeout_milliseconds := 30000);
end $$;

create or replace function mk.ai_chat_tick() returns int language plpgsql security definer set search_path = mk, public as $$
declare t record; n int := 0;
begin
  for t in select st.id from mk.shop_threads st join mk.merchants m on m.id = st.merchant_id
            where st.ai_due_at is not null and st.ai_due_at <= now() and coalesce(m.ai_chat->>'mode', 'off') <> 'off'
              and (st.last_reply_at is null or st.last_reply_at < st.last_client_at)
            order by st.ai_due_at limit 20 loop
    perform mk.ai_chat_kick(t.id); n := n + 1;
  end loop;
  update mk.shop_threads set ai_due_at = null where ai_due_at is not null and ai_due_at < now() - interval '1 hour';
  return n;
end $$;

-- Pour la fonction serveur seulement (clé de service) : ce que LENA IA sait de la boutique, et l'enregistrement de sa réponse
create or replace function public.mk_ai_chat_context(p_thread uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare t mk.shop_threads; m mk.merchants; today int;
begin
  select * into t from mk.shop_threads where id = p_thread;
  if t.id is null then return null; end if;
  select * into m from mk.merchants where id = t.merchant_id;
  select count(*) into today from mk.shop_messages x join mk.shop_threads t2 on t2.id = x.thread_id
   where t2.merchant_id = m.id and x.role = 'ai' and x.created_at > now() - interval '1 day';
  return jsonb_build_object(
    'mode', coalesce(m.ai_chat->>'mode', 'off'), 'ai_today', today,
    'replied', t.last_reply_at is not null and t.last_reply_at >= t.last_client_at,
    'shop', jsonb_build_object('name', m.name, 'description', left(coalesce(m.description, ''), 600), 'governorate', m.governorate,
      'policies', m.policies, 'delivery_fee', coalesce(public.mk_delivery_quote(m.id, m.governorate), 10), 'payment', 'paiement à la livraison',
      'site', '/b/' || m.slug),
    'product', (select jsonb_build_object('name', p.name, 'price', p.price, 'old_price', p.old_price, 'stock', p.stock, 'variants', p.variants,
        'description', left(coalesce(p.description, ''), 800), 'specs', p.specs, 'size_guide', left(coalesce(p.size_guide, ''), 500))
      from mk.products p where p.id = t.product_id),
    'products', coalesce((select jsonb_agg(jsonb_build_object('name', p.name, 'price', p.price, 'old_price', p.old_price, 'stock', p.stock,
        'variants', p.variants, 'description', left(coalesce(p.description, ''), 160)) order by p.sold desc nulls last, p.created_at desc)
      from (select * from mk.products where merchant_id = m.id and active and not coalesce(admin_hidden, false) order by sold desc nulls last, created_at desc limit 60) p), '[]'),
    'messages', coalesce((select jsonb_agg(jsonb_build_object('role', x.role, 'body', x.body) order by x.id)
      from (select * from mk.shop_messages where thread_id = t.id order by id desc limit 12) x), '[]'));
end $$;

create or replace function public.mk_ai_chat_save(p_thread uuid, p_body text, p_handoff boolean) returns void language plpgsql security definer set search_path = mk, public as $$
declare t mk.shop_threads; m mk.merchants;
begin
  select * into t from mk.shop_threads where id = p_thread for update;
  if t.id is null then return; end if;
  if t.last_reply_at is not null and t.last_reply_at >= t.last_client_at then return; end if;  -- le commerçant a répondu entre-temps
  insert into mk.shop_messages (thread_id, role, body, handoff) values (t.id, 'ai', left(btrim(p_body), 1500), coalesce(p_handoff, false));
  update mk.shop_threads set last_reply_at = now() where id = t.id;
  if coalesce(p_handoff, false) then
    select * into m from mk.merchants where id = t.merchant_id;
    perform mk.notify(m.owner_id, 'shop_handoff', jsonb_build_object('thread', t.id, 'name', coalesce(t.name, '')));
  end if;
end $$;

revoke all on function mk.ai_chat_due_at(mk.merchants, timestamptz), mk.shop_thread_json(mk.shop_threads, text), mk.ai_chat_kick(uuid), mk.ai_chat_tick() from public, anon, authenticated;
revoke all on function public.mk_ai_chat_context(uuid), public.mk_ai_chat_save(uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.mk_ai_chat_context(uuid), public.mk_ai_chat_save(uuid, text, boolean) to service_role;
revoke all on function public.mk_shop_ask(text, text, text, text, uuid), public.mk_shop_thread(text, text) from public;
grant execute on function public.mk_shop_ask(text, text, text, text, uuid), public.mk_shop_thread(text, text) to anon, authenticated;
revoke all on function public.mk_merchant_threads(), public.mk_merchant_thread(uuid), public.mk_merchant_reply(uuid, text), public.mk_merchant_ai_chat_set(text, int) from public, anon;
grant execute on function public.mk_merchant_threads(), public.mk_merchant_thread(uuid), public.mk_merchant_reply(uuid, text), public.mk_merchant_ai_chat_set(text, int) to authenticated;

select cron.unschedule('lena-mk-ai-chat') where exists (select 1 from cron.job where jobname = 'lena-mk-ai-chat');
select cron.schedule('lena-mk-ai-chat', '* * * * *', 'select mk.ai_chat_tick()');
