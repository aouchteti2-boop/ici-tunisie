-- 094 : outils d'administration : fiche utilisateur modifiable, produits des boutiques, messagerie Lena ↔ utilisateurs.

-- ------------------------------------------------------------------ Fiche utilisateur
-- Numéro tunisien : « 22 123 456 », « 0021622123456 » ou « +216 22 123 456 » → « +21622123456 »
create or replace function public.tn_phone(p text)
returns text language plpgsql immutable as $$
declare d text := regexp_replace(coalesce(p, ''), '\D', '', 'g');
begin
  if d = '' then return null; end if;
  if d like '00216%' then d := substr(d, 6); elsif d like '216%' and length(d) = 11 then d := substr(d, 4); end if;
  if d !~ '^[2-579][0-9]{7}$' then raise exception 'Numéro de téléphone tunisien invalide (8 chiffres).'; end if;
  return '+216' || d;
end $$;

create or replace function public.admin_user_detail(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('users', false);
  return (select jsonb_build_object(
      'id', p.id, 'email', u.email, 'first_name', p.first_name, 'last_name', p.last_name, 'phone', p.phone,
      'language', p.language, 'role', p.role, 'is_active', p.is_active, 'created_at', p.created_at,
      'last_sign_in_at', u.last_sign_in_at,
      'business_name', pp.business_name, 'manager_name', pp.manager_name, 'pro_phone', pp.phone,
      'description', pp.description, 'address_text', pp.address_text, 'account_kind', pp.account_kind,
      'pro_status', pp.status, 'slug', pp.slug,
      'unread', (select count(*) from lena_messages m where m.user_id = p.id and not m.from_admin and m.read_at is null))
    from profiles p join auth.users u on u.id = p.id
    left join professional_profiles pp on pp.user_id = p.id
   where p.id = p_user);
end $$;

create or replace function public.admin_update_user(p_user uuid, p_data jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; v text;
begin
  a := public.admin_begin('users', true);
  if not exists (select 1 from profiles where id = p_user) then raise exception 'Utilisateur introuvable.'; end if;
  update profiles set
      first_name = case when p_data ? 'first_name' then nullif(btrim(p_data->>'first_name'), '') else first_name end,
      last_name  = case when p_data ? 'last_name'  then nullif(btrim(p_data->>'last_name'), '')  else last_name end,
      phone      = case when p_data ? 'phone'      then public.tn_phone(p_data->>'phone') else phone end,
      language   = case when p_data->>'language' in ('fr', 'ar', 'en') then p_data->>'language' else language end,
      updated_at = now()
   where id = p_user;
  if exists (select 1 from professional_profiles where user_id = p_user) then
    v := nullif(btrim(coalesce(p_data->>'business_name', '')), '');
    update professional_profiles set
        business_name = case when p_data ? 'business_name' and v is not null then v else business_name end,
        manager_name  = case when p_data ? 'manager_name' then nullif(btrim(p_data->>'manager_name'), '') else manager_name end,
        phone         = case when p_data ? 'pro_phone' then public.tn_phone(p_data->>'pro_phone') else phone end,
        description   = case when p_data ? 'description' then nullif(btrim(p_data->>'description'), '') else description end,
        address_text  = case when p_data ? 'address_text' then nullif(btrim(p_data->>'address_text'), '') else address_text end,
        updated_at = now()
     where user_id = p_user;
  end if;
  perform public.admin_log(a, 'user_edit', 'user', p_user::text, p_data - 'description');
  return 'ok';
end $$;

-- ------------------------------------------------------------------ Produits d'une boutique
create or replace function public.admin_shop_products(p_shop uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title, 'description', c.description, 'price', c.price,
            'stock', c.stock, 'image_path', c.image_path, 'is_active', c.is_active, 'availability', c.availability) order by c.created_at desc)
     from commerce_products c where c.commerce_id = p_shop and c.deleted_at is null), '[]'::jsonb);
end $$;

create or replace function public.admin_save_product(p_shop uuid, p_id uuid, p_data jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare a uuid; pid uuid := p_id; ttl text := btrim(coalesce(p_data->>'title', '')); pr numeric;
begin
  a := public.admin_begin('commerce', true);
  if not exists (select 1 from professional_profiles where user_id = p_shop and account_kind = 'commerce') then
    raise exception 'Boutique introuvable.';
  end if;
  if char_length(ttl) not between 1 and 120 then raise exception 'Nom du produit obligatoire (120 caractères maximum).'; end if;
  pr := nullif(p_data->>'price', '')::numeric;
  if pr is null or pr < 0 then raise exception 'Prix invalide.'; end if;
  if pid is null then
    insert into commerce_products (commerce_id, title, description, price, stock, image_path, is_active)
    values (p_shop, ttl, nullif(btrim(coalesce(p_data->>'description', '')), ''), pr,
            nullif(p_data->>'stock', '')::integer, nullif(p_data->>'image_path', ''), coalesce((p_data->>'is_active')::boolean, true))
    returning id into pid;
  else
    update commerce_products set
        title = ttl,
        description = nullif(btrim(coalesce(p_data->>'description', '')), ''),
        price = pr,
        stock = nullif(p_data->>'stock', '')::integer,
        image_path = case when p_data ? 'image_path' then nullif(p_data->>'image_path', '') else image_path end,
        is_active = coalesce((p_data->>'is_active')::boolean, is_active),
        updated_at = now()
     where id = pid and commerce_id = p_shop and deleted_at is null;
    if not found then raise exception 'Produit introuvable.'; end if;
  end if;
  perform public.admin_log(a, 'product_save', 'product', pid::text, jsonb_build_object('shop', p_shop, 'title', ttl, 'price', pr));
  return pid;
end $$;

create or replace function public.admin_delete_product(p_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('commerce', true);
  update commerce_products set deleted_at = now(), is_active = false, updated_at = now() where id = p_id and deleted_at is null;
  if not found then raise exception 'Produit introuvable.'; end if;
  perform public.admin_log(a, 'product_delete', 'product', p_id::text, '{}'::jsonb);
  return 'ok';
end $$;

-- L'équipe peut déposer la photo d'un produit dans le dossier de la boutique
drop policy if exists "admin_portfolio_upload" on storage.objects;
create policy "admin_portfolio_upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'pro-portfolio' and public.admin_can('commerce'));

-- ------------------------------------------------------------------ Messagerie Lena ↔ utilisateurs
create table if not exists public.lena_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  from_admin boolean not null,
  admin_id uuid references public.profiles(id) on delete set null,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists lena_messages_user_idx on public.lena_messages (user_id, created_at desc);
alter table public.lena_messages enable row level security;
drop policy if exists "lena_messages_own" on public.lena_messages;
create policy "lena_messages_own" on public.lena_messages for select to authenticated using (user_id = auth.uid());
revoke insert, update, delete on public.lena_messages from anon, authenticated;

-- Côté utilisateur : lire (et marquer lus) ses messages, écrire à l'équipe
create or replace function public.my_lena_messages()
returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  update lena_messages set read_at = now() where user_id = uid and from_admin and read_at is null;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'from_admin', from_admin, 'body', body, 'created_at', created_at) order by created_at)
    from (select * from lena_messages where user_id = uid order by created_at desc limit 200) x), '[]'::jsonb);
end $$;

create or replace function public.send_lena_message(p_body text)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); mid uuid; b text := btrim(coalesce(p_body, ''));
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if char_length(b) not between 1 and 2000 then raise exception 'Message vide ou trop long.'; end if;
  if (select count(*) from lena_messages where user_id = uid and not from_admin and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'Trop de messages : réessayez plus tard.';
  end if;
  insert into lena_messages (user_id, from_admin, body) values (uid, false, b) returning id into mid;
  return mid;
end $$;

create or replace function public.my_lena_unread()
returns integer language sql stable security definer set search_path = public as $$
  select count(*)::integer from lena_messages where user_id = auth.uid() and from_admin and read_at is null
$$;

-- Côté équipe : conversations, lecture, envoi (à une ou plusieurs personnes, avec notification)
create or replace function public.admin_message_threads()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('users', false);
  return coalesce((select jsonb_agg(x order by x.last_at desc) from (
    select m.user_id, max(m.created_at) as last_at,
           (array_agg(m.body order by m.created_at desc))[1] as last_body,
           (array_agg(m.from_admin order by m.created_at desc))[1] as last_from_admin,
           count(*) filter (where not m.from_admin and m.read_at is null) as unread,
           max(coalesce(nullif(btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), ''), pp.business_name, u.email)) as name,
           max(p.role::text) as role
      from lena_messages m join profiles p on p.id = m.user_id join auth.users u on u.id = m.user_id
      left join professional_profiles pp on pp.user_id = m.user_id
     group by m.user_id limit 200) x), '[]'::jsonb);
end $$;

create or replace function public.admin_message_thread(p_user uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('users', true);
  update lena_messages set read_at = now() where user_id = p_user and not from_admin and read_at is null;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'from_admin', from_admin, 'body', body, 'created_at', created_at, 'read_at', read_at) order by created_at)
    from (select * from lena_messages where user_id = p_user order by created_at desc limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_send_message(p_users uuid[], p_body text, p_title text default null)
returns integer language plpgsql security definer set search_path = public as $$
declare a uuid; u uuid; n integer := 0; b text := btrim(coalesce(p_body, '')); ttl text := nullif(btrim(coalesce(p_title, '')), '');
begin
  a := public.admin_begin('users', true);
  if char_length(b) not between 1 and 2000 then raise exception 'Message vide ou trop long.'; end if;
  if coalesce(array_length(p_users, 1), 0) > 500 then raise exception '500 destinataires maximum par envoi.'; end if;
  foreach u in array coalesce(p_users, '{}') loop
    if exists (select 1 from profiles where id = u) then
      insert into lena_messages (user_id, from_admin, admin_id, body) values (u, true, a, b);
      perform public.notify(u, 'campaign', jsonb_build_object('action', 'lena_chat', 'title', coalesce(ttl, 'Message de Lena'), 'body', left(b, 180)));
      n := n + 1;
    end if;
  end loop;
  perform public.admin_log(a, 'message_send', 'user', null, jsonb_build_object('count', n));
  return n;
end $$;

create or replace function public.admin_unread_messages()
returns integer language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('users', false);
  return (select count(*)::integer from lena_messages where not from_admin and read_at is null);
end $$;

revoke all on function public.admin_user_detail(uuid), public.admin_update_user(uuid, jsonb), public.admin_shop_products(uuid),
  public.admin_save_product(uuid, uuid, jsonb), public.admin_delete_product(uuid), public.my_lena_messages(), public.send_lena_message(text),
  public.my_lena_unread(), public.admin_message_threads(), public.admin_message_thread(uuid), public.admin_send_message(uuid[], text, text),
  public.admin_unread_messages() from public, anon;
grant execute on function public.admin_user_detail(uuid), public.admin_update_user(uuid, jsonb), public.admin_shop_products(uuid),
  public.admin_save_product(uuid, uuid, jsonb), public.admin_delete_product(uuid), public.my_lena_messages(), public.send_lena_message(text),
  public.my_lena_unread(), public.admin_message_threads(), public.admin_message_thread(uuid), public.admin_send_message(uuid[], text, text),
  public.admin_unread_messages() to authenticated;
