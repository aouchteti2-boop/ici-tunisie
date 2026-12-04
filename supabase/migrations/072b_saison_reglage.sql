-- 072b : l'admin peut activer le mode Ramadan / Aïd (réglage « season »)
do $$
declare d text;
begin
  select pg_get_functiondef('public.admin_save_setting'::regproc) into d;
  if position('''season''' in d) = 0 then
    d := replace(d, '''support_contact'', ''delivery_pricing'')', '''support_contact'', ''delivery_pricing'', ''season'')');
    if position('''season''' in d) = 0 then raise exception 'admin_save_setting : liste des clés introuvable'; end if;
    execute d;
  end if;
end $$;
