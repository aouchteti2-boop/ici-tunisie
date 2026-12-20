-- LENA (nouvelle app) : l'admin peut régler les alertes (clé « health ») depuis l'app.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_admin_settings_set(text, jsonb)'::regprocedure);
  n := replace(d, '(''fees'', ''protection'', ''agreement_terms'')', '(''fees'', ''protection'', ''agreement_terms'', ''health'')');
  if n = d then raise exception 'settings_set: motif introuvable'; end if;
  execute n;
end $$;
