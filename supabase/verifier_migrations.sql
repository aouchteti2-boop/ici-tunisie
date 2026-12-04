-- Houmti : quelles migrations sont déjà appliquées ? (lecture seule, ne modifie rien)
select m.migration,
       case when m.ok then '✅ appliquée' else '❌ À EXÉCUTER' end as etat
from (values
  ('020_houmti_commerces',               to_regprocedure('public.admin_set_category_kind(uuid,text)') is not null or exists (select 1 from pg_proc where proname='admin_set_category_kind')),
  ('021_commerce_bookings',              to_regclass('public.commerce_bookings') is not null),
  ('022_security_m12',                   exists (select 1 from pg_proc where proname='admin_role_any')),
  ('023_push_auth',                      exists (select 1 from pg_proc where proname='trg_send_push')),
  ('024_houmti_v3',                      to_regclass('public.promotions') is not null),
  ('025_commerce_products_invoices',     to_regclass('public.commerce_invoices') is not null),
  ('026_commerce_orders_delivery_loyalty', to_regclass('public.commerce_coupons') is not null),
  ('027_commerce_advanced_features',     to_regclass('public.commerce_product_variants') is not null),
  ('028_admin_commerce_dashboard',       exists (select 1 from pg_proc where proname='admin_commerce_overview')),
  ('029_commerce_revenue',               exists (select 1 from pg_proc where proname='my_revenue' and prosrc ilike '%commerce_invoices%')),
  ('029_customer_and_merchant_experience', to_regclass('public.booking_reschedule_history') is not null),
  ('030_loyalty_delivery_reports',       to_regclass('public.commerce_referrals') is not null),
  ('031_extended_houmti_platform',       to_regclass('public.commerce_conversations') is not null),
  ('032_operations_language_security', true),  -- tables retirées par 058 (jamais utilisées)
  ('033_hard_delete_user_accounts', true),  -- tables retirées par 058 (jamais utilisées)
  ('034_community_ai_reservations_analytics', true),  -- tables retirées par 058 (jamais utilisées)
  ('035_fix_rls_missing', true),  -- tables retirées par 058 (jamais utilisées)
  ('036_category_modules', exists (select 1 from pg_proc where proname='commerce_capabilities')),
  ('037_fix_loyalty_checkout', exists (select 1 from pg_proc where proname='my_commerce_loyalty_profile' and provolatile='v')),
  ('038_payments_wallet_invoices_messages', exists (select 1 from pg_proc where proname='my_wallet')),
  ('039_online_payment_konnect', to_regclass('public.online_payments') is not null),
  ('040_fix_function_search_path', exists (select 1 from pg_proc where proname='haversine_km' and proconfig is not null)),
  ('041_now_flash_trusted_find', to_regclass('public.flash_offers') is not null),
  ('042_available_24h', exists (select 1 from pg_proc where proname='set_available_now' and prosrc ilike '%least(p_hours, 24)%')),
  ('043_tawa_reminders', to_regclass('public.care_reminders') is not null),
  ('044_more_categories', exists (select 1 from categories where slug = 'opticiens')),
  ('045_history_delete_budget', to_regclass('public.client_budgets') is not null),
  ('046_zone_offers_notify', to_regclass('public.client_zones') is not null),
  ('047_revoke_anon', not exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prosecdef and has_function_privilege('anon', p.oid, 'EXECUTE'))),
  ('048_soft_delete_account', exists (select 1 from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='deleted_at')),
  ('049_flash_product_delivery_simple', exists (select 1 from pg_proc where proname='delete_commerce_product')),
  ('050_chat_fix_booking_reminders', exists (select 1 from pg_proc where proname='delete_notifications')),
  ('051_zone_from_addresses', exists (select 1 from pg_trigger where tgname='address_zone')),
  ('052_phase1_saves_expiry', to_regclass('public.client_saves') is not null),
  ('053_houmti_live', to_regclass('public.post_comments') is not null),
  ('054_phases_3_4_5_7', to_regclass('public.stock_alerts') is not null and to_regclass('public.admin_campaigns') is not null),
  ('055_finitions', to_regclass('public.commerce_rewards') is not null and to_regclass('public.product_asks') is not null),
  ('056_stock_a_confirmer', position('unknown' in pg_get_functiondef('public.set_product_availability(uuid,text)'::regprocedure)) > 0),
  ('057_commande_simple', position('ready' in pg_get_functiondef('public.commerce_order_action'::regproc)) > 0),
  ('058_nettoyage', to_regclass('public.commerce_wishlists') is null and to_regclass('backup_20261201.storage_orphans') is not null),
  ('059_messages_lus', position('commerce_message' in pg_get_functiondef('public.mark_conversation_read(uuid)'::regprocedure)) > 0),
  ('060_zone_partout', to_regprocedure('public.pro_in_zone(uuid,smallint,integer)') is not null),
  ('061_cible_et_historique', to_regclass('public.product_ask_targets') is not null and to_regclass('public.category_keywords') is not null),
  ('062_prelancement', (select count(*) from pg_indexes where schemaname = 'public' and indexname like 'idx_%') >= 60),
  ('063_nettoyage_auto', exists (select 1 from pg_proc where proname = 'houmti_cleanup'))
) as m(migration, ok);
-- 064 / 065 livreurs
select 'driver' = any(enum_range(null::user_role)::text[]) as m064,
       to_regclass('public.delivery_jobs') is not null as m065;
select '070' m, to_regclass('public.recurring_orders') is not null and to_regclass('public.group_orders') is not null ok;
select '071' m, to_regprocedure('public.delivery_sync_order(uuid,text)') is not null ok;
select '072' m, to_regclass('public.credit_accounts') is not null and to_regclass('public.shopping_lists') is not null ok;
select '074' m, to_regclass('public.delivery_track') is not null ok;
select '075' m, to_regprocedure('public.delivery_share_get(text)') is not null ok;
