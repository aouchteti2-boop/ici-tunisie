-- 111 : comptes invités (connexion anonyme Supabase), protégés dans la base.
-- Un invité a le rôle « authenticated » comme un membre : on le reconnaît à is_anonymous
-- (dans le jeton : auth.jwt()->>'is_anonymous', et auth.users.is_anonymous).

-- 1) Repères « invité »
alter table public.profiles add column if not exists is_guest boolean not null default false;
alter table public.commerce_orders add column if not exists client_is_guest boolean not null default false;
alter table public.delivery_jobs add column if not exists requester_is_guest boolean not null default false;

create or replace function public.is_guest_session() returns boolean
language sql stable as $$
  select coalesce((auth.jwt()->>'is_anonymous')::boolean, false)
$$;

-- Fonctions réservées aux vrais comptes
create or replace function public.require_account() returns void
language plpgsql stable as $$
begin
  if public.is_guest_session() then
    raise exception 'Créez un compte Lena pour utiliser cette fonction.' using errcode = 'P0001', hint = 'ACCOUNT_REQUIRED';
  end if;
end $$;

-- 2) Nouvel utilisateur : un invité est TOUJOURS client, quoi que l'app envoie
do $$
declare d text;
begin
  d := pg_get_functiondef('public.handle_new_user'::regproc);
  if position('if new.raw_user_meta_data->>''role'' = ''professional'' then' in d) = 0 then
    raise exception 'handle_new_user : motif rôle introuvable';
  end if;
  d := replace(d, 'if new.raw_user_meta_data->>''role'' = ''professional'' then',
    'if coalesce(new.is_anonymous, false) then
    r := ''client'';
  elsif new.raw_user_meta_data->>''role'' = ''professional'' then');
  d := replace(d, '(id, role, first_name, last_name, phone, language, terms_accepted_at, terms_version)',
                  '(id, role, first_name, last_name, phone, language, terms_accepted_at, terms_version, is_guest)');
  if position('accepted_version end
  );' in d) = 0 then raise exception 'handle_new_user : motif values introuvable'; end if;
  d := replace(d, 'accepted_version end
  );', 'accepted_version end,
    coalesce(new.is_anonymous, false)
  );');
  execute d;
end $$;

-- Invité qui devient membre (même identifiant) : on enlève les étiquettes « invité »
create or replace function public.trg_guest_converted() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(old.is_anonymous, false) and not coalesce(new.is_anonymous, false) then
    update profiles set is_guest = false where id = new.id;
    update commerce_orders set client_is_guest = false where client_id = new.id and client_is_guest;
    update delivery_jobs set requester_is_guest = false where requester_id = new.id and requester_is_guest;
  end if;
  return new;
end $$;
drop trigger if exists on_auth_user_converted on auth.users;
create trigger on_auth_user_converted after update of is_anonymous on auth.users
  for each row execute function public.trg_guest_converted();

-- Étiquette « Client invité » posée à la création de la commande / de la course
create or replace function public.trg_order_guest_flag() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.client_is_guest := coalesce((select is_guest from profiles where id = new.client_id), false);
  return new;
end $$;
drop trigger if exists order_guest_flag on public.commerce_orders;
create trigger order_guest_flag before insert on public.commerce_orders
  for each row execute function public.trg_order_guest_flag();

create or replace function public.trg_job_guest_flag() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.requester_is_guest := coalesce((select is_guest from profiles where id = new.requester_id), false);
  return new;
end $$;
drop trigger if exists job_guest_flag on public.delivery_jobs;
create trigger job_guest_flag before insert on public.delivery_jobs
  for each row execute function public.trg_job_guest_flag();

-- 3) Limites des invités (réglage guest_mode) : commandes en cours et par jour,
--    comptées par invité ET par numéro de téléphone. Pas de points pour un invité.
create or replace function public.guest_order_guard(p_phone text, p_points integer default 0) returns void
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  s jsonb := public.guest_mode_settings();
  max_open int := coalesce((s->>'max_open')::int, 3);
  max_day int := coalesce((s->>'max_per_day')::int, 5);
  ph text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 8);
  n_open int; n_day int;
begin
  if not public.is_guest_session() then return; end if;
  -- Ouvert au public (enabled) ou seulement pour les tests de l'aperçu (test_orders)
  if not (coalesce((s->>'enabled')::boolean, false) or coalesce((s->>'test_orders')::boolean, false)) then
    raise exception 'Les commandes sans compte ne sont pas encore ouvertes. Créez un compte Lena.';
  end if;
  if coalesce(p_points, 0) > 0 then
    raise exception 'Les points fidélité demandent un compte Lena.';
  end if;
  select count(*) into n_open from (
    select o.id from commerce_orders o
     where o.status in ('pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way')
       and (o.client_id = me or (length(ph) = 8 and o.client_is_guest
            and right(regexp_replace(coalesce(o.customer_phone, ''), '\D', '', 'g'), 8) = ph))
    union all
    select j.id from delivery_jobs j
     where j.status in ('pending', 'accepted', 'picked_up') and j.commerce_order_id is null
       and (j.requester_id = me or (length(ph) = 8 and j.requester_is_guest
            and right(regexp_replace(coalesce(j.contact_phone, ''), '\D', '', 'g'), 8) = ph))
  ) x;
  if n_open >= max_open then
    raise exception 'Sans compte, vous pouvez avoir % commandes en cours. Créez un compte Lena pour en passer plus.', max_open;
  end if;
  select count(*) into n_day from (
    select o.id from commerce_orders o
     where o.created_at > now() - interval '24 hours'
       and (o.client_id = me or (length(ph) = 8 and o.client_is_guest
            and right(regexp_replace(coalesce(o.customer_phone, ''), '\D', '', 'g'), 8) = ph))
    union all
    select j.id from delivery_jobs j
     where j.created_at > now() - interval '24 hours' and j.commerce_order_id is null
       and (j.requester_id = me or (length(ph) = 8 and j.requester_is_guest
            and right(regexp_replace(coalesce(j.contact_phone, ''), '\D', '', 'g'), 8) = ph))
  ) x;
  if n_day >= max_day then
    raise exception 'Sans compte, vous pouvez passer % commandes par jour. Créez un compte Lena pour en passer plus.', max_day;
  end if;
end $$;
revoke all on function public.guest_order_guard(text, integer) from public, anon;

-- 4) On branche les contrôles au début des fonctions (motif « begin » vérifié)
do $$
declare f text; d text; nd text;
begin
  -- a) réservées aux comptes
  foreach f in array array[
    'apply_commerce_referral', 'redeem_reward', 'live_comment', 'live_toggle_like', 'toggle_save',
    'group_order_create', 'group_order_join', 'group_order_attach', 'group_order_set_items',
    'recurring_order_from_order', 'recurring_order_update',
    'shopping_list_create', 'shopping_list_join', 'shopping_list_edit', 'shopping_list_send',
    'create_booking', 'create_commerce_booking', 'book_fixed_service', 'create_quote_request',
    'create_sos_request', 'create_product_ask', 'open_conversation', 'open_commerce_conversation',
    'send_message', 'send_commerce_message', 'submit_review', 'submit_commerce_review', 'set_request_budget'
  ] loop
    d := pg_get_functiondef(('public.' || f)::regproc);
    if position('perform public.require_account();' in d) > 0 then continue; end if;
    nd := regexp_replace(d, '(\$function\$.*?\mbegin\M)', '\1
  perform public.require_account();');
    if nd = d then raise exception 'require_account : début introuvable dans %', f; end if;
    execute nd;
  end loop;

  -- b) limites invités : commande boutique
  d := pg_get_functiondef('public.create_commerce_order'::regproc);
  if position('guest_order_guard' in d) = 0 then
    nd := regexp_replace(d, '(\$function\$.*?\mbegin\M)', '\1
  perform public.guest_order_guard(p_customer_phone, coalesce(p_points_to_redeem, 0));');
    if nd = d then raise exception 'create_commerce_order : début introuvable'; end if;
    execute nd;
  end if;

  -- c) limites invités : course / livraison
  d := pg_get_functiondef('public.delivery_create'::regproc);
  if position('guest_order_guard' in d) = 0 then
    nd := regexp_replace(d, '(\$function\$.*?\mbegin\M)', '\1
  perform public.guest_order_guard(p_phone, 0);');
    if nd = d then raise exception 'delivery_create : début introuvable'; end if;
    execute nd;
  end if;

  -- d) la boutique voit « Client invité »
  d := pg_get_functiondef('public.my_commerce_orders'::regproc);
  if position('client_is_guest' in d) = 0 then
    nd := replace(d, 'o.created_at, o.updated_at,', 'o.created_at, o.updated_at, o.client_is_guest,');
    if nd = d then raise exception 'my_commerce_orders : motif introuvable'; end if;
    execute nd;
  end if;
end $$;

-- 5) Budgets, dépenses, rappels, favoris : réservés aux comptes (règle « restrictive »)
create policy "comptes seulement" on public.client_budgets as restrictive for all to authenticated
  using (not public.is_guest_session()) with check (not public.is_guest_session());
create policy "comptes seulement" on public.client_expenses as restrictive for all to authenticated
  using (not public.is_guest_session()) with check (not public.is_guest_session());
create policy "comptes seulement" on public.care_reminders as restrictive for all to authenticated
  using (not public.is_guest_session()) with check (not public.is_guest_session());
create policy "comptes seulement (ajout)" on public.favorites as restrictive for insert to authenticated
  with check (not public.is_guest_session());

-- 6) Retrouver ses commandes invité dans un compte existant.
--    Preuve : un secret à usage unique créé PENDANT la session invité (seul ce téléphone l'a),
--    rendu dans les 30 minutes par le compte connecté. Jamais par numéro de téléphone.
create table if not exists public.guest_claims (
  token_hash text primary key,
  guest_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  used_at timestamptz,
  used_by uuid
);
alter table public.guest_claims enable row level security; -- aucune règle : accès par fonctions seulement

create or replace function public.guest_claim_start() returns text
language plpgsql security definer set search_path = public, extensions as $$
declare me uuid := auth.uid(); tok text;
begin
  if me is null or not public.is_guest_session() then raise exception 'Réservé à une session invité.'; end if;
  delete from guest_claims where guest_id = me and used_at is null;
  tok := encode(extensions.gen_random_bytes(24), 'hex');
  insert into guest_claims (token_hash, guest_id) values (encode(extensions.digest(tok, 'sha256'), 'hex'), me);
  return tok;
end $$;

create or replace function public.guest_claim_finish(p_token text) returns integer
language plpgsql security definer set search_path = public, extensions as $$
declare me uuid := auth.uid(); c guest_claims; n int := 0; k int;
begin
  if me is null or public.is_guest_session() then raise exception 'Connectez-vous d''abord à votre compte.'; end if;
  select * into c from guest_claims
   where token_hash = encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex') for update;
  if c.guest_id is null or c.used_at is not null or c.created_at < now() - interval '30 minutes' then
    raise exception 'Lien expiré : vos commandes invité n''ont pas été déplacées.';
  end if;
  if not exists (select 1 from auth.users u where u.id = c.guest_id and u.is_anonymous) then
    raise exception 'Session invité introuvable.';
  end if;
  update commerce_orders set client_id = me, client_is_guest = false where client_id = c.guest_id;
  get diagnostics k = row_count; n := n + k;
  update delivery_jobs set requester_id = me, requester_is_guest = false where requester_id = c.guest_id;
  get diagnostics k = row_count; n := n + k;
  update notifications set user_id = me where user_id = c.guest_id;
  update addresses set user_id = me where user_id = c.guest_id;
  delete from device_tokens where user_id = c.guest_id;
  update guest_claims set used_at = now(), used_by = me where token_hash = c.token_hash;
  return n;
end $$;
revoke all on function public.guest_claim_start(), public.guest_claim_finish(text) from public, anon;
grant execute on function public.guest_claim_start(), public.guest_claim_finish(text) to authenticated;
grant execute on function public.is_guest_session(), public.require_account() to authenticated;
