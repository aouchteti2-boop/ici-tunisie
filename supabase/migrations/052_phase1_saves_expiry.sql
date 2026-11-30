-- 052 (Phase 1) : demandes expirées automatiquement, favoris étendus (produits, offres), mes préférences.

-- ===== 1. Expiration des demandes / devis toutes les 15 minutes (avant : seulement quand l'app s'ouvrait) =====
do $$ begin
  perform cron.unschedule('houmti-expire-requests');
exception when others then null; end $$;
select cron.schedule('houmti-expire-requests', '*/15 * * * *', 'select public.expire_requests()');

-- ===== 2. Favoris étendus : produits, promos, ventes flash (les pros / boutiques restent dans « favorites ») =====
create table if not exists public.client_saves (
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('product', 'promotion', 'flash')),
  ref_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (user_id, kind, ref_id)
);
create index if not exists client_saves_ref_idx on public.client_saves (kind, ref_id);
alter table public.client_saves enable row level security;
drop policy if exists "saves: le propriétaire" on public.client_saves;
create policy "saves: le propriétaire" on public.client_saves for select to authenticated
  using (user_id = auth.uid());

-- Ajouter / retirer (renvoie true si c'est maintenant enregistré)
create or replace function public.toggle_save(p_kind text, p_ref uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if p_kind not in ('product', 'promotion', 'flash') then raise exception 'Type invalide.'; end if;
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
  end if;
  insert into client_saves (user_id, kind, ref_id) values (uid, p_kind, p_ref) on conflict do nothing;
  return true;
end $$;
revoke execute on function public.toggle_save(text, uuid) from public, anon;
grant execute on function public.toggle_save(text, uuid) to authenticated;

-- Mes favoris avec les infos à jour (prix actuel, prix flash, offre terminée ou pas)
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
  order by 3 desc
$$;
revoke execute on function public.my_saves() from public, anon;
grant execute on function public.my_saves() to authenticated;

-- Mes préférences (pour l'écran « Mes notifications »)
create or replace function public.my_notification_preferences() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select to_jsonb(n) - 'user_id' from notification_preferences n where n.user_id = auth.uid()),
                  jsonb_build_object('promotions_nearby', true, 'community_updates', true, 'loyalty_reminders', true,
                                     'abandoned_cart', true, 'max_per_day', 5))
$$;
revoke execute on function public.my_notification_preferences() from public, anon;
grant execute on function public.my_notification_preferences() to authenticated;
