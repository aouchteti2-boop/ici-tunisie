-- Équipe du commerçant : le propriétaire ajoute des personnes (compte LENA avec numéro vérifié) avec un rôle.
--   manager  : commandes, produits, promotions, statistiques
--   orders   : commandes seulement (accepter, préparer, retours, avis)
--   stock    : produits et stock seulement
-- Argent, conditions, documents, site, équipe et paramètres restent réservés au propriétaire
-- (ces fonctions utilisent toujours mk.my_merchant() ou owner_id = auth.uid()).

create table if not exists mk.merchant_members (
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('manager', 'orders', 'stock')),
  active boolean not null default true,
  added_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (merchant_id, user_id)
);
create index if not exists mk_merchant_members_user on mk.merchant_members (user_id) where active;
alter table mk.merchant_members enable row level security;
revoke all on mk.merchant_members from anon, authenticated;

-- Boutique de la personne connectée pour une permission : la sienne, sinon celle où elle est membre avec ce droit
create or replace function mk.my_merchant_perm(p text) returns uuid language sql stable security definer set search_path = mk, public as $$
  select coalesce(
    (select id from mk.merchants where owner_id = auth.uid() limit 1),
    (select mm.merchant_id from mk.merchant_members mm join mk.merchants m on m.id = mm.merchant_id
      where mm.user_id = auth.uid() and mm.active
        and (p = 'any' or mm.role = 'manager' or (mm.role = 'orders' and p = 'orders') or (mm.role = 'stock' and p = 'products'))
      order by mm.created_at limit 1))
$$;
revoke all on function mk.my_merchant_perm(text) from public, anon;

create or replace function mk.my_member_role() returns text language sql stable security definer set search_path = mk, public as $$
  select case when exists (select 1 from mk.merchants where owner_id = auth.uid()) then 'owner'
    else (select role from mk.merchant_members where user_id = auth.uid() and active order by created_at limit 1) end
$$;

-- mk_me : un membre voit la boutique où il travaille, avec son rôle
create or replace function public.mk_me() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'account', (select to_jsonb(a) - 'phone8' from mk.accounts a where a.user_id = auth.uid()),
    'addresses', (select coalesce(jsonb_agg(to_jsonb(x) order by x.is_default desc, x.created_at), '[]') from mk.addresses x where x.user_id = auth.uid()),
    'merchant', coalesce(
      (select jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'verification', m.verification, 'review_note', m.review_note,
                   'subscribed_until', m.subscribed_until) from mk.merchants m where m.owner_id = auth.uid()),
      (select jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'verification', m.verification, 'member_role', mm.role)
         from mk.merchant_members mm join mk.merchants m on m.id = mm.merchant_id
        where mm.user_id = auth.uid() and mm.active order by mm.created_at limit 1)),
    'company', (select jsonb_build_object('id', c.id, 'name', c.name, 'status', c.status, 'review_note', c.review_note) from mk.companies c
                 where c.id = mk.my_company('manager')),
    'driver', (select jsonb_build_object('company_id', c.id, 'company', c.name) from mk.company_members cm join mk.companies c on c.id = cm.company_id
                where cm.user_id = auth.uid() and cm.role = 'driver' and cm.active and c.status = 'approved' limit 1),
    'admin', mk.is_admin(),
    'staff', public.mk_my_staff())
$$;

-- Gestion de l'équipe (propriétaire seulement)
create or replace function public.mk_merchant_team() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', mm.user_id, 'role', mm.role, 'active', mm.active, 'created_at', mm.created_at,
      'name', coalesce(a.full_name, ''), 'phone', a.phone) order by mm.active desc, mm.created_at)
    from mk.merchant_members mm left join mk.accounts a on a.user_id = mm.user_id where mm.merchant_id = m), '[]');
end $$;

create or replace function public.mk_merchant_team_add(p_phone text, p_role text) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant(); p8 text := mk.phone8(p_phone); u uuid; nm text;
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  if p_role not in ('manager', 'orders', 'stock') then raise exception 'Rôle inconnu.'; end if;
  if (select count(*) from mk.merchant_members where merchant_id = m and active) >= 10 then raise exception 'Maximum 10 personnes dans l’équipe.'; end if;
  select user_id, full_name into u, nm from mk.accounts where phone8 = p8 and phone_verified_at is not null limit 1;
  if u is null then raise exception 'Aucun compte LENA avec ce numéro vérifié. La personne doit d’abord créer son compte et confirmer son numéro.'; end if;
  if u = auth.uid() then raise exception 'C’est votre propre compte.'; end if;
  if exists (select 1 from mk.merchants where owner_id = u) then raise exception 'Cette personne a déjà sa propre boutique.'; end if;
  if exists (select 1 from mk.merchant_members where user_id = u and active and merchant_id <> m) then raise exception 'Cette personne travaille déjà pour une autre boutique.'; end if;
  insert into mk.merchant_members (merchant_id, user_id, role, active, added_by) values (m, u, p_role, true, auth.uid())
    on conflict (merchant_id, user_id) do update set role = excluded.role, active = true, updated_at = now();
  perform mk.notify(u, 'mk_team_added', jsonb_build_object('merchant_id', m, 'shop', (select name from mk.merchants where id = m), 'role', p_role));
  return jsonb_build_object('user_id', u, 'name', nm, 'role', p_role);
end $$;

create or replace function public.mk_merchant_team_update(p_user uuid, p_role text, p_active boolean) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant();
begin
  if m is null then raise exception 'Réservé au propriétaire de la boutique.'; end if;
  if p_role is not null and p_role not in ('manager', 'orders', 'stock') then raise exception 'Rôle inconnu.'; end if;
  update mk.merchant_members set role = coalesce(p_role, role), active = coalesce(p_active, active), updated_at = now()
   where merchant_id = m and user_id = p_user;
  if not found then raise exception 'Membre introuvable.'; end if;
  if p_active = false then
    perform mk.notify(p_user, 'mk_team_removed', jsonb_build_object('merchant_id', m, 'shop', (select name from mk.merchants where id = m)));
  end if;
end $$;

-- Un membre peut quitter l'équipe lui-même
create or replace function public.mk_merchant_team_leave() returns void language plpgsql security definer set search_path = mk, public as $$
begin
  update mk.merchant_members set active = false, updated_at = now() where user_id = auth.uid() and active;
end $$;

revoke all on function public.mk_merchant_team(), public.mk_merchant_team_add(text, text), public.mk_merchant_team_update(uuid, text, boolean),
  public.mk_merchant_team_leave() from public, anon;
grant execute on function public.mk_merchant_team(), public.mk_merchant_team_add(text, text), public.mk_merchant_team_update(uuid, text, boolean),
  public.mk_merchant_team_leave() to authenticated;

-- Fonctions de travail ouvertes à l'équipe selon le rôle (corps identiques, seule la boutique change de source)
do $do$
declare r record; d text;
  perms constant jsonb := '{
    "orders": ["mk_merchant_orders", "mk_merchant_decide", "mk_merchant_pack_photo", "mk_merchant_return_decide", "mk_merchant_self_deliver", "mk_merchant_request_confirm", "mk_client_reliability", "mk_merchant_invited_requests", "mk_review_reply"],
    "products": ["mk_merchant_products", "mk_product_save", "mk_product_quick", "mk_merchant_restock", "mk_product_size_guide", "mk_product_condition", "mk_product_delete"],
    "marketing": ["mk_promo_save", "mk_my_promos", "mk_flash_save", "mk_flash_cancel", "mk_merchant_flash"],
    "stats": ["mk_merchant_stats", "mk_merchant_weekly", "mk_merchant_health"],
    "any": ["mk_merchant_dashboard"]}';
begin
  for r in select p.oid, p.proname, k.key as perm from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             join jsonb_each(perms) k on k.value ? p.proname where n.nspname = 'public' loop
    d := pg_get_functiondef(r.oid);
    if position('mk.my_merchant()' in d) = 0 then continue; end if;
    execute replace(d, 'mk.my_merchant()', format('mk.my_merchant_perm(%L)', r.perm));
  end loop;
end $do$;
