-- 087 : nouveau nom « Lena » dans les textes générés par la base
-- (factures, paiements en ligne, nom de livreur par défaut, message d'erreur de l'équipe).
-- Aucune donnée existante n'est modifiée.
do $$
declare
  f text;
  def text;
begin
  foreach f in array array['trg_commerce_order_invoice', 'online_payment_prepare', 'delivery_sync_order', 'commerce_staff_add'] loop
    select pg_get_functiondef(p.oid) into def
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = f;
    if def is null then raise exception 'fonction % introuvable', f; end if;
    if position('Houmti' in def) = 0 then continue; end if;
    execute replace(def, 'Houmti', 'Lena');
  end loop;
end $$;
