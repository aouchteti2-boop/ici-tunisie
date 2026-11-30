-- 058 : grand nettoyage (approuvé par le propriétaire le 2026-12-01)
-- 1) sauvegarde des anciennes tables jamais utilisées par l'app dans le schéma privé backup_20261201
-- 2) suppression de ces tables et des fonctions mortes qui ne servaient qu'à elles
-- 3) liste des photos orphelines du Storage (sauvegardée), déplacées ensuite vers le bucket privé
--    « orphans-backup-20261201 » par la fonction storage-cleanup (rien n'est perdu)
-- On GARDE : commerce_branches, commerce_drivers, commerce_pickup_slots (liées aux commandes/factures)
--            et offline_sync_queue (utilisée par l'app).

create schema if not exists backup_20261201;
revoke all on schema backup_20261201 from public, anon, authenticated;

-- 0) la tâche planifiée des réservations (fonction morte)
do $$ begin
  perform cron.unschedule(jobid) from cron.job where jobname = 'houmti-expire-product-reservations';
exception when others then null; end $$;

-- 1) sauvegarde + 2) suppression des tables
do $$
declare n text;
begin
  foreach n in array array['commerce_ambassador_uses','commerce_ambassadors','commerce_analytics_events','commerce_assistant_knowledge','commerce_assistant_queries','commerce_branch_stock','commerce_delivery_quality','commerce_driver_assignments','commerce_eco_profiles','commerce_employee_permissions','commerce_employees','commerce_fiscal_settings','commerce_inventory_movements','commerce_marketing_campaigns','commerce_qr_codes','commerce_pos_sales','commerce_pos_sessions','commerce_preferences','commerce_preorders','commerce_product_reservations','commerce_saved_lists','commerce_stories','commerce_subscription_plans','commerce_subscriptions','commerce_wishlist_items','commerce_wishlists','community_post_reports','identity_verifications','local_tour_route_stops','local_tour_routes','privacy_requests','security_account_flags','security_login_events','visual_search_requests'] loop
    if to_regclass('public.'||n) is not null then
      execute format('drop table if exists backup_20261201.%I', n);
      execute format('create table backup_20261201.%I as table public.%I', n, n);
    end if;
  end loop;
end $$;

do $$
declare r record;
begin
  for r in select p.oid::regprocedure sig from pg_proc p join pg_namespace s on s.oid = p.pronamespace
           where s.nspname = 'public' and p.proname = any(array['ask_commerce_assistant','assign_commerce_driver','close_commerce_pos','commerce_analytics_summary','commerce_demand_forecast','commerce_employee_can','complete_commerce_delivery','create_commerce_branch','create_commerce_pickup_slot','create_commerce_pos_sale','create_commerce_preorder','create_commerce_qr','create_community_post','delete_commerce_saved_list','expire_commerce_product_reservations','my_commerce_saved_lists','my_security_status','open_commerce_pos','record_commerce_analytics','record_inventory_movement','request_identity_verification','request_privacy_action','reserve_commerce_product','restore_commerce_reservation_stock','save_commerce_campaign','save_commerce_driver','save_commerce_eco_profile','save_commerce_employee','save_commerce_fiscal_settings','save_commerce_shopping_list','save_commerce_story','save_personal_preferences','scan_commerce_qr','send_smart_notification','update_commerce_delivery_location','update_commerce_product_reservation','update_driver_assignment']) loop
    execute 'drop function if exists ' || r.sig || ' cascade';
  end loop;
end $$;

do $$
declare n text;
begin
  foreach n in array array['commerce_ambassador_uses','commerce_ambassadors','commerce_analytics_events','commerce_assistant_knowledge','commerce_assistant_queries','commerce_branch_stock','commerce_delivery_quality','commerce_driver_assignments','commerce_eco_profiles','commerce_employee_permissions','commerce_employees','commerce_fiscal_settings','commerce_inventory_movements','commerce_marketing_campaigns','commerce_qr_codes','commerce_pos_sales','commerce_pos_sessions','commerce_preferences','commerce_preorders','commerce_product_reservations','commerce_saved_lists','commerce_stories','commerce_subscription_plans','commerce_subscriptions','commerce_wishlist_items','commerce_wishlists','community_post_reports','identity_verifications','local_tour_route_stops','local_tour_routes','privacy_requests','security_account_flags','security_login_events','visual_search_requests'] loop
    execute format('drop table if exists public.%I cascade', n);
  end loop;
end $$;

-- 3) photos orphelines : aucune colonne de l'app ne pointe dessus, et plus vieilles que 2 jours
create table if not exists backup_20261201.storage_orphans (
  bucket_id text not null, name text not null, size bigint, created_at timestamptz,
  moved_at timestamptz, primary key (bucket_id, name));

insert into backup_20261201.storage_orphans (bucket_id, name, size, created_at)
with refs(path) as (
  select image_path from public.categories
  union all select attachment_path from public.commerce_messages
  union all select delivery_proof_path from public.commerce_orders
  union all select image_path from public.commerce_products
  union all select photo_path from public.commerce_reviews
  union all select image_path from public.community_posts
  union all select image_path from public.flash_offers
  union all select attachment_path from public.messages
  union all select storage_path from public.portfolio_items
  union all select storage_path from public.professional_documents
  union all select cover_path from public.professional_profiles
  union all select photo_path from public.professional_profiles
  union all select avatar_path from public.profiles
  union all select image_path from public.promotions
  union all select storage_path from public.request_attachments
  union all select photo_path from public.reviews
)
select o.bucket_id, o.name, (o.metadata->>'size')::bigint, o.created_at
from storage.objects o
where o.bucket_id in ('pro-portfolio','pro-documents','request-files','chat-files','category-images')
  and o.created_at < now() - interval '2 days'
  and not exists (select 1 from refs r where r.path is not null and (r.path = o.name or r.path like '%' || o.name))
on conflict do nothing;

-- bucket privé de sauvegarde (aucune policy : seule la clé serveur y accède)
insert into storage.buckets (id, name, public) values ('orphans-backup-20261201', 'orphans-backup-20261201', false)
on conflict (id) do nothing;
