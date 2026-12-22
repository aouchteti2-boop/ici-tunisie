-- API et webhooks pour les commerçants (développeurs, logiciels de caisse, Google Sheets…).
-- Clés d'API : affichées une seule fois, gardées sous forme d'empreinte SHA-256, droits limités.
-- L'API passe par la fonction edge « mk-api » qui appelle public.mk_api (réservée au rôle service).
-- Webhooks : POST signé (HMAC-SHA256) vers une adresse https quand une commande est créée ou change d'état.

create table if not exists mk.api_keys (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  name text not null,
  prefix text not null,
  key_hash text not null unique,
  scopes text[] not null default '{orders:read}',
  created_by uuid,
  created_at timestamptz not null default now(),
  last_used_at timestamptz,
  revoked_at timestamptz
);
create index if not exists mk_api_keys_m on mk.api_keys (merchant_id);
create table if not exists mk.api_usage (
  key_id uuid not null references mk.api_keys(id) on delete cascade,
  minute timestamptz not null,
  calls int not null default 0,
  primary key (key_id, minute)
);
create table if not exists mk.webhooks (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  url text not null,
  events text[] not null default '{order.created,order.status_changed}',
  secret text not null,
  active boolean not null default true,
  fails int not null default 0,
  last_status int,
  last_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists mk.webhook_deliveries (
  id bigserial primary key,
  webhook_id uuid not null references mk.webhooks(id) on delete cascade,
  merchant_id uuid not null,
  event text not null,
  payload jsonb not null,
  request_id bigint,
  status int,
  sent_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists mk_webhook_deliveries_todo on mk.webhook_deliveries (id) where sent_at is null;
create index if not exists mk_webhook_deliveries_check on mk.webhook_deliveries (id) where sent_at is not null and status is null;
alter table mk.api_keys enable row level security;
alter table mk.api_usage enable row level security;
alter table mk.webhooks enable row level security;
alter table mk.webhook_deliveries enable row level security;
revoke all on mk.api_keys, mk.api_usage, mk.webhooks, mk.webhook_deliveries from anon, authenticated;

-- Commande telle que vue par l'API / les webhooks
create or replace function mk.api_order(o mk.orders) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'created_at', o.created_at,
    'subtotal', o.subtotal, 'delivery_fee', o.delivery_fee, 'total', o.total,
    'customer', jsonb_build_object('name', o.customer_name, 'phone', o.phone, 'address', o.address, 'city', o.city, 'governorate', o.governorate),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('product_id', it->>'product_id', 'name', it->>'name', 'qty', (it->>'qty')::int,
                'unit_price', (it->>'unit_price')::numeric, 'total', (it->>'total')::numeric, 'variant', it->>'variant')), '[]') from jsonb_array_elements(o.items) it))
$$;

-- ---------------------------------------------------------------- Clés d'API (propriétaire)
create or replace function public.mk_merchant_api_keys() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  return jsonb_build_object(
    'keys', (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'name', k.name, 'prefix', k.prefix, 'scopes', k.scopes, 'created_at', k.created_at,
               'last_used_at', k.last_used_at, 'revoked', k.revoked_at is not null) order by k.created_at desc), '[]') from mk.api_keys k where k.merchant_id = m),
    'webhooks', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'url', w.url, 'events', w.events, 'active', w.active, 'fails', w.fails,
               'last_status', w.last_status, 'last_at', w.last_at) order by w.created_at), '[]') from mk.webhooks w where w.merchant_id = m));
end $$;

create or replace function public.mk_merchant_api_key_create(p_name text, p_scopes text[]) returns jsonb language plpgsql security definer set search_path = mk, public, extensions as $$
declare m uuid := mk.my_merchant(); raw text; sc text[];
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  if coalesce(btrim(p_name), '') = '' then raise exception 'Donnez un nom à la clé.'; end if;
  sc := array(select distinct x from unnest(coalesce(p_scopes, '{}')) x where x in ('orders:read', 'products:read', 'products:write'));
  if cardinality(sc) = 0 then raise exception 'Choisissez au moins un droit.'; end if;
  if (select count(*) from mk.api_keys where merchant_id = m and revoked_at is null) >= 5 then raise exception 'Maximum 5 clés actives.'; end if;
  raw := 'lena_' || encode(gen_random_bytes(24), 'hex');
  insert into mk.api_keys (merchant_id, name, prefix, key_hash, scopes, created_by)
    values (m, left(btrim(p_name), 60), left(raw, 12), encode(digest(raw, 'sha256'), 'hex'), sc, auth.uid());
  -- La clé complète n'est renvoyée qu'ici, une seule fois
  return jsonb_build_object('key', raw, 'prefix', left(raw, 12), 'scopes', sc);
end $$;

create or replace function public.mk_merchant_api_key_revoke(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  update mk.api_keys set revoked_at = now() where id = p_id and merchant_id = m and revoked_at is null;
  if not found then raise exception 'Clé introuvable.'; end if;
end $$;

-- ---------------------------------------------------------------- Webhooks (propriétaire)
create or replace function mk.webhook_url_ok(u text) returns boolean language sql immutable as $$
  select u ~ '^https://[A-Za-z0-9.-]+\.[A-Za-z]{2,}(:[0-9]{2,5})?(/[^\s]*)?$'
     and lower(substring(u from '^https://([^/:]+)')) !~ '(^localhost$|\.local$|\.internal$|\.localhost$|^[0-9.]+$|supabase\.co$|supabase\.in$)'
     and length(u) <= 400
$$;

create or replace function public.mk_merchant_webhook_save(p_id uuid, p_url text, p_events text[], p_active boolean) returns jsonb language plpgsql security definer set search_path = mk, public, extensions as $$
declare m uuid := mk.my_merchant(); ev text[]; sec text; wid uuid;
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  if not mk.webhook_url_ok(btrim(coalesce(p_url, ''))) then raise exception 'Adresse invalide : utilisez une adresse https publique.'; end if;
  ev := array(select distinct x from unnest(coalesce(p_events, '{}')) x where x in ('order.created', 'order.status_changed'));
  if cardinality(ev) = 0 then raise exception 'Choisissez au moins un événement.'; end if;
  if p_id is null then
    if (select count(*) from mk.webhooks where merchant_id = m) >= 3 then raise exception 'Maximum 3 webhooks.'; end if;
    sec := 'whsec_' || encode(gen_random_bytes(24), 'hex');
    insert into mk.webhooks (merchant_id, url, events, secret, active) values (m, btrim(p_url), ev, sec, coalesce(p_active, true)) returning id into wid;
    return jsonb_build_object('id', wid, 'secret', sec);
  end if;
  update mk.webhooks set url = btrim(p_url), events = ev, active = coalesce(p_active, active), fails = case when p_active then 0 else fails end
   where id = p_id and merchant_id = m returning id into wid;
  if wid is null then raise exception 'Webhook introuvable.'; end if;
  return jsonb_build_object('id', wid);
end $$;

create or replace function public.mk_merchant_webhook_delete(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  delete from mk.webhooks where id = p_id and merchant_id = m;
  if not found then raise exception 'Webhook introuvable.'; end if;
end $$;

-- Envoi d'un événement de test
create or replace function public.mk_merchant_webhook_test(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  if not exists (select 1 from mk.webhooks where id = p_id and merchant_id = m) then raise exception 'Webhook introuvable.'; end if;
  insert into mk.webhook_deliveries (webhook_id, merchant_id, event, payload)
    values (p_id, m, 'test', jsonb_build_object('event', 'test', 'sent_at', now(), 'message', 'Test LENA'));
end $$;

revoke all on function public.mk_merchant_api_keys(), public.mk_merchant_api_key_create(text, text[]), public.mk_merchant_api_key_revoke(uuid),
  public.mk_merchant_webhook_save(uuid, text, text[], boolean), public.mk_merchant_webhook_delete(uuid), public.mk_merchant_webhook_test(uuid) from public, anon;
grant execute on function public.mk_merchant_api_keys(), public.mk_merchant_api_key_create(text, text[]), public.mk_merchant_api_key_revoke(uuid),
  public.mk_merchant_webhook_save(uuid, text, text[], boolean), public.mk_merchant_webhook_delete(uuid), public.mk_merchant_webhook_test(uuid) to authenticated;

-- ---------------------------------------------------------------- File des webhooks
create or replace function mk.trg_webhooks_orders() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare ev text;
begin
  ev := case when tg_op = 'INSERT' then 'order.created' when new.status is distinct from old.status then 'order.status_changed' end;
  if ev is null then return null; end if;
  insert into mk.webhook_deliveries (webhook_id, merchant_id, event, payload)
    select w.id, new.merchant_id, ev, jsonb_build_object('event', ev, 'sent_at', now(), 'previous_status', case when tg_op = 'UPDATE' then old.status end, 'order', mk.api_order(new))
      from mk.webhooks w where w.merchant_id = new.merchant_id and w.active and ev = any (w.events);
  return null;
end $$;
drop trigger if exists mk_webhooks_orders on mk.orders;
create trigger mk_webhooks_orders after insert or update of status on mk.orders for each row execute function mk.trg_webhooks_orders();

-- Envoi (pg_net) puis lecture des réponses ; 10 échecs de suite désactivent le webhook
create or replace function mk.webhooks_tick() returns int language plpgsql security definer set search_path = mk, public, extensions as $$
declare d record; body text; sig text; ts text; rid bigint; n int := 0; r record;
begin
  -- Réponses reçues
  for r in select x.id, x.webhook_id, resp.status_code from mk.webhook_deliveries x join net._http_response resp on resp.id = x.request_id
            where x.sent_at is not null and x.status is null limit 500 loop
    update mk.webhook_deliveries set status = coalesce(r.status_code, 0) where id = r.id;
    update mk.webhooks set last_status = coalesce(r.status_code, 0), last_at = now(),
      fails = case when coalesce(r.status_code, 0) between 200 and 299 then 0 else fails + 1 end,
      active = case when coalesce(r.status_code, 0) not between 200 and 299 and fails + 1 >= 10 then false else active end
     where id = r.webhook_id;
  end loop;
  -- Pas de réponse après 10 minutes = échec
  update mk.webhook_deliveries set status = 0 where sent_at < now() - interval '10 minutes' and status is null;
  -- Nouveaux envois
  for d in select x.*, w.url, w.secret from mk.webhook_deliveries x join mk.webhooks w on w.id = x.webhook_id
            where x.sent_at is null and (w.active or x.event = 'test') order by x.id limit 100 loop
    body := d.payload::text;
    ts := extract(epoch from now())::bigint::text;
    sig := encode(hmac(ts || '.' || body, d.secret, 'sha256'), 'hex');
    select net.http_post(url := d.url, body := d.payload,
      headers := jsonb_build_object('Content-Type', 'application/json', 'User-Agent', 'LENA-Webhooks/1',
        'X-Lena-Event', d.event, 'X-Lena-Timestamp', ts, 'X-Lena-Signature', 'sha256=' || sig, 'X-Lena-Delivery', d.id::text),
      timeout_milliseconds := 8000) into rid;
    update mk.webhook_deliveries set request_id = rid, sent_at = now() where id = d.id;
    n := n + 1;
  end loop;
  -- Envois en attente d'un webhook désactivé : abandonnés
  update mk.webhook_deliveries x set sent_at = now(), status = -1 from mk.webhooks w
   where w.id = x.webhook_id and x.sent_at is null and not w.active and x.event <> 'test';
  delete from mk.webhook_deliveries where created_at < now() - interval '30 days';
  delete from mk.api_usage where minute < now() - interval '1 day';
  return n;
end $$;
revoke all on function mk.webhooks_tick() from public, anon, authenticated;

-- ---------------------------------------------------------------- L'API (appelée par la fonction edge mk-api)
create or replace function public.mk_api(p_key text, p_method text, p_path text, p_query jsonb, p_body jsonb) returns jsonb language plpgsql security definer set search_path = mk, public, extensions as $$
declare k mk.api_keys; calls int; seg text[]; o mk.orders; p mk.products; lim int; res jsonb;
begin
  select * into k from mk.api_keys where key_hash = encode(digest(coalesce(p_key, ''), 'sha256'), 'hex') and revoked_at is null;
  if k.id is null then return jsonb_build_object('status', 401, 'body', jsonb_build_object('error', 'invalid_key')); end if;
  insert into mk.api_usage (key_id, minute, calls) values (k.id, date_trunc('minute', now()), 1)
    on conflict (key_id, minute) do update set calls = mk.api_usage.calls + 1 returning mk.api_usage.calls into calls;
  if calls > 60 then return jsonb_build_object('status', 429, 'body', jsonb_build_object('error', 'rate_limited', 'limit_per_minute', 60)); end if;
  update mk.api_keys set last_used_at = now() where id = k.id and (last_used_at is null or last_used_at < now() - interval '1 minute');
  seg := array_remove(string_to_array(trim(both '/' from coalesce(p_path, '')), '/'), '');
  if seg[1] = 'v1' then seg := seg[2:]; end if;
  lim := least(greatest(coalesce((p_query->>'limit')::int, 50), 1), 200);

  if p_method = 'GET' and seg = array['me'] then
    return jsonb_build_object('status', 200, 'body', (select jsonb_build_object('shop', m.name, 'slug', m.slug, 'scopes', k.scopes) from mk.merchants m where m.id = k.merchant_id));
  end if;

  if seg[1] = 'orders' then
    if not 'orders:read' = any (k.scopes) then return jsonb_build_object('status', 403, 'body', jsonb_build_object('error', 'missing_scope', 'scope', 'orders:read')); end if;
    if p_method = 'GET' and cardinality(seg) = 1 then
      select coalesce(jsonb_agg(mk.api_order(x) order by x.created_at desc), '[]') into res from (
        select * from mk.orders where merchant_id = k.merchant_id
          and (p_query->>'status' is null or status = p_query->>'status')
          and (p_query->>'since' is null or created_at >= (p_query->>'since')::timestamptz)
        order by created_at desc limit lim) x;
      return jsonb_build_object('status', 200, 'body', jsonb_build_object('data', res));
    elsif p_method = 'GET' and cardinality(seg) = 2 then
      begin select * into o from mk.orders where id = seg[2]::uuid and merchant_id = k.merchant_id; exception when others then o := null; end;
      if o.id is null then return jsonb_build_object('status', 404, 'body', jsonb_build_object('error', 'not_found')); end if;
      return jsonb_build_object('status', 200, 'body', mk.api_order(o));
    end if;
  end if;

  if seg[1] = 'products' then
    if p_method = 'GET' then
      if not ('products:read' = any (k.scopes) or 'products:write' = any (k.scopes)) then
        return jsonb_build_object('status', 403, 'body', jsonb_build_object('error', 'missing_scope', 'scope', 'products:read'));
      end if;
      select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'price', x.price, 'old_price', x.old_price, 'stock', x.stock,
               'active', x.active, 'sold', x.sold, 'images', to_jsonb(coalesce(x.images, '{}')), 'updated_at', x.updated_at) order by x.created_at desc), '[]') into res
        from (select * from mk.products where merchant_id = k.merchant_id order by created_at desc limit lim) x;
      return jsonb_build_object('status', 200, 'body', jsonb_build_object('data', res));
    elsif p_method = 'PATCH' and cardinality(seg) = 2 then
      if not 'products:write' = any (k.scopes) then return jsonb_build_object('status', 403, 'body', jsonb_build_object('error', 'missing_scope', 'scope', 'products:write')); end if;
      begin select * into p from mk.products where id = seg[2]::uuid and merchant_id = k.merchant_id for update; exception when others then p := null; end;
      if p.id is null then return jsonb_build_object('status', 404, 'body', jsonb_build_object('error', 'not_found')); end if;
      if (p_body ? 'price' and not (jsonb_typeof(p_body->'price') = 'number' and (p_body->>'price')::numeric > 0))
         or (p_body ? 'stock' and not (jsonb_typeof(p_body->'stock') = 'number' and (p_body->>'stock')::numeric between 0 and 100000))
         or (p_body ? 'active' and jsonb_typeof(p_body->'active') <> 'boolean') then
        return jsonb_build_object('status', 422, 'body', jsonb_build_object('error', 'invalid_fields', 'allowed', jsonb_build_array('price', 'stock', 'active')));
      end if;
      perform set_config('lena.source', 'api', true);
      update mk.products set price = coalesce((p_body->>'price')::numeric, price), stock = coalesce((p_body->>'stock')::numeric::int, stock),
        active = coalesce((p_body->>'active')::boolean, active), updated_at = now() where id = p.id
        returning * into p;
      return jsonb_build_object('status', 200, 'body', jsonb_build_object('id', p.id, 'price', p.price, 'stock', p.stock, 'active', p.active));
    end if;
  end if;
  return jsonb_build_object('status', 404, 'body', jsonb_build_object('error', 'unknown_route',
    'routes', jsonb_build_array('GET /v1/me', 'GET /v1/orders', 'GET /v1/orders/{id}', 'GET /v1/products', 'PATCH /v1/products/{id}')));
end $$;
revoke all on function public.mk_api(text, text, text, jsonb, jsonb) from public, anon, authenticated;
grant execute on function public.mk_api(text, text, text, jsonb, jsonb) to service_role;

select cron.schedule('lena-mk-webhooks', '* * * * *', 'select mk.webhooks_tick()');
