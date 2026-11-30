-- 057 : commande en 3 gestes pour le commerçant : Accepter → Prête → Terminée (retrait ou livraison).
do $$
declare d text;
begin
  select pg_get_functiondef('public.commerce_order_action(uuid,text,text,text,text)'::regprocedure) into d;
  d := replace(d, $q$when p_action = 'ready' and o.status = 'preparing' then 'ready'$q$,
                  $q$when p_action = 'ready' and o.status in ('accepted', 'preparing') then 'ready'$q$);
  d := replace(d, $q$when p_action = 'complete' and o.fulfillment = 'delivery' and o.status = 'on_the_way' then 'completed'$q$,
                  $q$when p_action = 'complete' and o.fulfillment = 'delivery' and o.status in ('ready', 'picked_up', 'on_the_way') then 'completed'$q$);
  execute d;
end $$;
