-- L'éditeur visuel est servi sur /b/studio/ : ce nom de site devient réservé.
do $do$
declare d text;
begin
  select pg_get_functiondef('mk.slug_check(text, uuid)'::regprocedure) into d;
  if position('''studio''' in d) = 0 then
    execute replace(d, '''preview'']', '''preview'', ''studio'', ''editeur'', ''editor'']');
  end if;
end $do$;
