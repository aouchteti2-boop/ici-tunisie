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
  ('032_operations_language_security',   to_regclass('public.commerce_qr_codes') is not null),
  ('033_hard_delete_user_accounts',      exists (select 1 from pg_proc where proname='delete_my_account' and prosrc ilike '%commerce_pos_sessions%')),
  ('034_community_ai_reservations_analytics', to_regclass('public.commerce_ambassadors') is not null),
  ('035_fix_rls_missing',                coalesce((select relrowsecurity from pg_class where oid = to_regclass('public.commerce_employees')), false)),
  ('036_category_modules', exists (select 1 from pg_proc where proname='commerce_capabilities')),
  ('037_fix_loyalty_checkout', exists (select 1 from pg_proc where proname='my_commerce_loyalty_profile' and provolatile='v')),
  ('038_payments_wallet_invoices_messages', exists (select 1 from pg_proc where proname='my_wallet')),
  ('039_online_payment_konnect', to_regclass('public.online_payments') is not null),
  ('040_fix_function_search_path', exists (select 1 from pg_proc where proname='haversine_km' and proconfig is not null)),
  ('041_now_flash_trusted_find', to_regclass('public.flash_offers') is not null),
  ('042_available_24h', exists (select 1 from pg_proc where proname='set_available_now' and prosrc ilike '%least(p_hours, 24)%'))
) as m(migration, ok);
