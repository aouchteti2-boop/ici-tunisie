-- Équipe : le membre « commandes » ou « gérant » voit aussi le détail d'une commande et choisit la société de livraison.
do $do$
declare r record; d text;
begin
  select p.oid into r from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'mk_order';
  d := pg_get_functiondef(r.oid);
  if position('when auth.uid() = m.owner_id then ''merchant''' in d) > 0 then
    execute replace(d, 'when auth.uid() = m.owner_id then ''merchant''', 'when auth.uid() = m.owner_id or m.id = mk.my_merchant_perm(''orders'') then ''merchant''');
  end if;
  for r in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('mk_assign_company', 'mk_companies_for') loop
    d := pg_get_functiondef(r.oid);
    if position('mk.my_merchant()' in d) > 0 then execute replace(d, 'mk.my_merchant()', 'mk.my_merchant_perm(''orders'')'); end if;
  end loop;
end $do$;
