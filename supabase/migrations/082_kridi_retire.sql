-- 082 : Le carnet de crédit (kridi) est retiré de Houmti.
-- Les données (credit_accounts, credit_entries) sont GARDÉES (aucune suppression),
-- mais plus personne ne peut les lire ni les modifier depuis l'application.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('credit_add_customer', 'credit_add_entry', 'credit_delete_customer',
                                                         'credit_accounts_list', 'credit_entries_list') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
  end loop;
end $$;
revoke all on public.credit_accounts, public.credit_entries from anon, authenticated;
