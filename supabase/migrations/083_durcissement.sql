-- 083 : Durcissement avant la mise en production (avis de sécurité Supabase)
-- 1) Les fonctions de déclencheur ne s'appellent pas depuis l'API
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('trg_delivery_cash', 'trg_notify_staff', 'trg_referral_reward',
                                                         'trg_statement_settled', 'trg_support_events') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
  end loop;
end $$;
-- 2) Chemin de recherche fixe
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('geo_m', 'delivery_topic_job', 'point_in_polygon') loop
    execute format('alter function %s set search_path = public', f.sig);
  end loop;
end $$;
