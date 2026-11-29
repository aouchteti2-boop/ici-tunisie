-- 047 — Sécurité : les fonctions « security definer » ne sont plus appelables sans connexion (rôle anon).
-- L'application ne les appelle qu'une fois connectée. Les fonctions de déclencheur ne sont appelables par personne.
-- Peut être relancé sans risque.
do $$
declare f record;
begin
  for f in
    select p.oid::regprocedure as sig, (p.prorettype = 'trigger'::regtype) as is_trigger
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prosecdef
       and has_function_privilege('anon', p.oid, 'EXECUTE')
  loop
    execute format('revoke execute on function %s from public, anon', f.sig);
    if f.is_trigger then
      execute format('revoke execute on function %s from authenticated', f.sig);
    elsif not has_function_privilege('authenticated', f.sig::regprocedure::oid, 'EXECUTE') then
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
  end loop;
end $$;
