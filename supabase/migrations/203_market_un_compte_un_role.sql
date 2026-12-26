-- 203 : LENA nouvelle app — un compte = un rôle. Un compte commerçant ne passe pas de commande.
-- (Les commandes de l'autotest, numérotées ST-, gardent leurs propres données.)
do $m$
declare d text;
begin
  d := pg_get_functiondef('mk.orders_before_insert'::regproc);
  if position('Un compte commerçant ne peut pas' in d) > 0 then return; end if;
  d := replace(d, 'begin
  select count(*) into n from mk.refusals r', 'begin
  -- Un compte = un rôle : un compte commerçant ne passe pas de commande (l''autotest ST- crée ses propres données).
  if new.client_id is not null and coalesce(new.number, '''') not like ''ST-%''
     and exists (select 1 from mk.merchants mm where mm.owner_id = new.client_id) then
    raise exception ''Un compte commerçant ne peut pas passer de commande. Utilisez un compte client.'';
  end if;
  select count(*) into n from mk.refusals r');
  if position('Un compte commerçant ne peut pas' in d) = 0 then raise exception 'mk.orders_before_insert : motif introuvable'; end if;
  execute d;
end $m$;
