-- Autotest : les questions sur le site (mk_shop_ask, mk_shop_thread) sont ouvertes aux visiteurs sans compte, c'est voulu
-- (jeton secret de 32 à 80 caractères gardé dans le navigateur ; limites par boutique et par fil).
do $$
declare d text;
begin
  d := pg_get_functiondef('mk.selftest_body()'::regprocedure);
  if position('mk_shop_ask' in d) = 0 then
    d := replace(d, '''mk_delivery_quote'', ''mk_store'',', '''mk_delivery_quote'', ''mk_shop_ask'', ''mk_shop_thread'', ''mk_store'',');
    execute d;
  end if;
end $$;
