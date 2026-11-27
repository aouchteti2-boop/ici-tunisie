-- 040 — Sécurité : chemin de recherche fixe pour 9 fonctions (alerte « Function Search Path Mutable » de Supabase)
-- Peut être relancé sans risque.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.proname in ('tn_today','trg_commerce_order_first_response','protect_profile_columns','single_default_address',
                         'requests_before_update','admin_audit_immutable','doc_guard','bookings_before_update','haversine_km')
       and (p.proconfig is null or not exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%'))
  loop
    execute format('alter function %s set search_path = public', f.sig);
  end loop;
end $$;
