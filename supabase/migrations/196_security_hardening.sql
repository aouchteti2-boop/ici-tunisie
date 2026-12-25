-- 196 : sécurité (audit du 24/12)
-- 1) Fonctions de déclencheur : jamais appelées en RPC (les déclencheurs marchent toujours, le droit n'est pas vérifié au déclenchement).
revoke execute on function public.trg_commerce_agreement(), public.trg_commerce_order_payment(), public.trg_driver_online_session(),
  public.trg_guest_converted(), public.trg_job_guest_flag(), public.trg_lena_delivery_job(), public.trg_message_max_length(),
  public.trg_order_guest_flag(), public.trg_social_job(), public.guard_not_self_order(), public.guard_not_self_pro_booking(),
  public.skip_self_assignment(), public.social_remember_seller() from public, anon, authenticated;
-- 2) Fonctions de l'ancienne app réservées aux comptes connectés (les invités de l'ancienne app sont « authenticated », ils gardent l'accès).
revoke execute on function public.my_calls(integer), public.set_user_block(uuid,boolean), public.call_ping(uuid), public.can_call(uuid,uuid),
  public.admin_calls_stats(), public.my_return_offer_orders(text), public.my_return_offers(), public.my_returned_parcels() from public, anon;
grant execute on function public.my_calls(integer), public.set_user_block(uuid,boolean), public.call_ping(uuid), public.can_call(uuid,uuid),
  public.admin_calls_stats(), public.my_return_offer_orders(text), public.my_return_offers(), public.my_returned_parcels() to authenticated, service_role;
-- 3) search_path fixe (fonctions pures, seulement des fonctions de base)
alter function mk.rule_text(text,jsonb) set search_path = pg_catalog, pg_temp;
alter function mk.slugify(text) set search_path = pg_catalog, pg_temp;
alter function mk.jdiff(jsonb,jsonb,text[]) set search_path = pg_catalog, pg_temp;
alter function mk.webhook_url_ok(text) set search_path = pg_catalog, pg_temp;
alter function mk.working_days_add(timestamptz,integer) set search_path = pg_catalog, pg_temp;
