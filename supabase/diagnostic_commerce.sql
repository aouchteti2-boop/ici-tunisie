-- Houmti : pourquoi une commande ou une réservation ne passe pas chez un commerce ?
-- Lecture seule. Remplacer les noms entre % % si besoin, puis Run.
with c as (
  select p.user_id, p.business_name, p.status, p.account_kind, p.accepts_bookings,
         pr.is_active as compte_actif
    from professional_profiles p
    join profiles pr on pr.id = p.user_id
   where p.business_name ilike any (array['%fratello%', '%ftou%'])
)
select
  c.business_name                                                   as commerce,
  c.account_kind                                                    as type,
  c.status                                                          as dossier,
  c.compte_actif,
  exists (select 1 from subscriptions s where s.professional_id = c.user_id and s.status = 'active'
            and s.starts_at <= now() and s.ends_at > now())          as abonnement_actif,
  public.pro_is_public(c.user_id)                                   as visible_clients,
  (select string_agg(cat.slug, ', ') from professional_categories pc join categories cat on cat.id = pc.category_id
    where pc.user_id = c.user_id)                                   as categories,
  public.commerce_capabilities(c.user_id)                           as modules,
  c.accepts_bookings                                                as reservations_activees,
  (select count(*) from availability_rules r where r.user_id = c.user_id)                       as horaires,
  (select count(*) from commerce_products cp where cp.commerce_id = c.user_id and cp.is_active)  as produits_actifs,
  (select count(*) from commerce_products cp where cp.commerce_id = c.user_id and cp.is_active and cp.stock > 0) as produits_en_stock,
  (select count(*) from commerce_orders o where o.commerce_id = c.user_id)                       as commandes_recues,
  (select count(*) from commerce_bookings b where b.commerce_id = c.user_id)                     as reservations_recues
from c;
