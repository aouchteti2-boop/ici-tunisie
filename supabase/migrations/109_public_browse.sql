-- 109 : visiteurs sans compte (rôle anon) : lecture des données PUBLIQUES seulement.
-- Revue faite le 16/12/2026 : chaque fonction ci-dessous ne renvoie que des boutiques/pros
-- validés (pro_is_public), leurs produits, horaires, avis visibles et offres en cours.
-- Rien sur les clients, pas d'e-mail, pas de documents ; le seul téléphone renvoyé est
-- celui des boutiques (déjà affiché sur leur page publique).
-- Restent fermés aux visiteurs : live_feed (communauté = compte), commandes, messages, etc.

-- Fonctions de navigation (accueil, recherche, carte, page boutique)
grant execute on function
  public.pro_is_public(uuid), public.pro_is_public_commerce(uuid),
  public.pro_in_zone(uuid, smallint, integer), public.product_flash_price(uuid),
  public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric, text, boolean, text),
  public.find_products(text, double precision, double precision, integer, smallint, integer),
  public.zone_products(text, smallint, integer),
  public.commerce_public_trust(uuid),
  public.commerce_booking_info(uuid),
  public.commerce_capabilities(uuid),
  public.available_now_ids(),
  public.sponsored_ids(text, smallint),
  public.flash_offers_near(double precision, double precision, integer, smallint, integer),
  public.online_payment_is_enabled()
to anon;

-- Tables lues directement par la page boutique : nouvelles règles « visiteur »,
-- identiques aux règles publiques des comptes (on ne touche pas aux règles existantes)
create policy "visiteur: services publics" on public.services for select to anon
  using (is_active and public.pro_is_public(user_id));
create policy "visiteur: zones publiques" on public.professional_areas for select to anon
  using (public.pro_is_public(user_id));
create policy "visiteur: horaires publics" on public.availability_rules for select to anon
  using (public.pro_is_public(user_id));
create policy "visiteur: portfolio public" on public.portfolio_items for select to anon
  using (public.pro_is_public(user_id));
create policy "visiteur: catégories publiques" on public.professional_categories for select to anon
  using (public.pro_is_public(user_id));
create policy "visiteur: offres flash en cours" on public.flash_offers for select to anon
  using (ends_at > now() and public.pro_is_public(owner_id));
create policy "visiteur: avis visibles" on public.reviews for select to anon
  using (not is_hidden and public.pro_is_public(professional_id));

-- Avis : le visiteur ne voit que la note, le texte, la réponse, la date et la photo (pas l'id du client)
revoke select on public.reviews from anon;
grant select (id, professional_id, rating, comment, reply, created_at, photo_path, is_hidden) on public.reviews to anon;
