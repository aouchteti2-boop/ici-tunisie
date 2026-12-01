-- 062 : préparation du lancement (sécurité + vitesse), sans changer le fonctionnement de l'app.
-- 1) Fonctions internes que l'app n'appelle jamais : plus appelables depuis l'API.
-- 2) Règles de sécurité (RLS) : auth.uid() calculé une seule fois par requête au lieu d'une fois par ligne.
-- 3) Index sur toutes les clés étrangères qui n'en avaient pas (listes et suppressions plus rapides).

-- 1) ------------------------------------------------------------------
do $$
declare r record;
begin
  for r in select p.oid::regprocedure sig from pg_proc p
            where p.pronamespace = 'public'::regnamespace
              and p.proname in ('apply_commerce_referral', 'client_cancel_pending_commerce_order',
                                'my_offers_nearby', 'set_offers_nearby') loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
  end loop;
end $$;

-- 2) ------------------------------------------------------------------
do $$
declare
  p record;
  q text;
  c text;
  fix_q text;
  fix_c text;
  stmt text;
begin
  for p in select schemaname, tablename, policyname, qual, with_check from pg_policies where schemaname = 'public' loop
    q := p.qual; c := p.with_check;
    fix_q := q; fix_c := c;
    if q is not null then
      fix_q := replace(q, '( SELECT auth.uid() AS uid)', '#UID#');
      fix_q := replace(fix_q, 'auth.uid()', '( SELECT auth.uid() AS uid)');
      fix_q := replace(fix_q, '#UID#', '( SELECT auth.uid() AS uid)');
      fix_q := replace(fix_q, '( SELECT auth.role() AS role)', '#ROLE#');
      fix_q := replace(fix_q, 'auth.role()', '( SELECT auth.role() AS role)');
      fix_q := replace(fix_q, '#ROLE#', '( SELECT auth.role() AS role)');
    end if;
    if c is not null then
      fix_c := replace(c, '( SELECT auth.uid() AS uid)', '#UID#');
      fix_c := replace(fix_c, 'auth.uid()', '( SELECT auth.uid() AS uid)');
      fix_c := replace(fix_c, '#UID#', '( SELECT auth.uid() AS uid)');
      fix_c := replace(fix_c, '( SELECT auth.role() AS role)', '#ROLE#');
      fix_c := replace(fix_c, 'auth.role()', '( SELECT auth.role() AS role)');
      fix_c := replace(fix_c, '#ROLE#', '( SELECT auth.role() AS role)');
    end if;
    if fix_q is distinct from q or fix_c is distinct from c then
      stmt := format('alter policy %I on %I.%I', p.policyname, p.schemaname, p.tablename);
      if fix_q is not null then stmt := stmt || ' using (' || fix_q || ')'; end if;
      if fix_c is not null then stmt := stmt || ' with check (' || fix_c || ')'; end if;
      execute stmt;
    end if;
  end loop;
end $$;

-- 3) ------------------------------------------------------------------
do $$
declare
  fk record;
  cols text;
  idx text;
begin
  for fk in
    select c.conrelid, c.conrelid::regclass::text as tbl, c.conkey, c.conname
      from pg_constraint c
      join pg_class t on t.oid = c.conrelid
     where c.contype = 'f' and t.relnamespace = 'public'::regnamespace
       and not exists (
         select 1 from pg_index i
          where i.indrelid = c.conrelid
            and (i.indkey::smallint[])[0:array_length(c.conkey, 1) - 1] @> c.conkey
            and (i.indkey::smallint[])[0:array_length(c.conkey, 1) - 1] <@ c.conkey)
  loop
    select string_agg(quote_ident(a.attname), ', ' order by k.ord)
      into cols
      from unnest(fk.conkey) with ordinality k(attnum, ord)
      join pg_attribute a on a.attrelid = fk.conrelid and a.attnum = k.attnum;
    idx := left('idx_' || replace(fk.tbl, 'public.', '') || '_' || fk.conname, 63);
    execute format('create index if not exists %I on %s (%s)', idx, fk.tbl, cols);
  end loop;
end $$;
