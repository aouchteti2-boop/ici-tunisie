-- 200 : la liste des commandes du commerçant indique « sans compte » et « WhatsApp »
do $p$ declare d text; begin
  d := pg_get_functiondef('public.mk_merchant_orders(text)'::regprocedure);
  if position('''guest'', o.guest' in d) = 0 then
    d := replace(d, '''first'', o.items->0->>''name'',', '''first'', o.items->0->>''name'', ''guest'', o.guest, ''channel'', o.channel,');
    if position('''guest'', o.guest' in d) = 0 then raise exception 'patch mk_merchant_orders impossible'; end if;
    execute d;
  end if;
end $p$;
