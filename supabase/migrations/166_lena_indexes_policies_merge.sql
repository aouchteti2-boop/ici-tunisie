-- Lena (lena.tn) : index manquants sur 13 clés étrangères, et fusion des règles de lecture en double (même accès, une seule vérification).

-- 1. Index
create index if not exists commerce_conversations_merged_into_idx on public.commerce_conversations (merged_into);
create index if not exists commerce_referral_uses_order_id_idx on public.commerce_referral_uses (order_id);
create index if not exists commerce_referral_uses_referred_id_idx on public.commerce_referral_uses (referred_id);
create index if not exists delivery_jobs_delegation_id_idx on public.delivery_jobs (delegation_id);
create index if not exists delivery_offers_driver_id_idx on public.delivery_offers (driver_id);
create index if not exists driver_profiles_delegation_id_idx on public.driver_profiles (delegation_id);
create index if not exists guest_claims_guest_id_idx on public.guest_claims (guest_id);
create index if not exists lena_calls_caller_idx on public.lena_calls (caller);
create index if not exists lena_messages_admin_id_idx on public.lena_messages (admin_id);
create index if not exists return_offers_parcel_id_idx on public.return_offers (parcel_id);
create index if not exists social_orders_delegation_id_idx on public.social_orders (delegation_id);
create index if not exists social_orders_governorate_id_idx on public.social_orders (governorate_id);
create index if not exists sponsored_spots_governorate_id_idx on public.sponsored_spots (governorate_id);

-- 2. Lecture : une seule règle par rôle (le résultat est exactement le même : A OU B)
drop policy if exists "horaires: lecture par le propriétaire" on public.availability_rules;
drop policy if exists "horaires: lecture publique des approuvés" on public.availability_rules;
create policy "horaires: lecture" on public.availability_rules for select to authenticated
  using ((select auth.uid()) = user_id or pro_is_public(user_id));

drop policy if exists "factures commerce: lecture par le client" on public.commerce_invoices;
drop policy if exists "factures commerce: lecture par le commerçant" on public.commerce_invoices;
create policy "factures commerce: lecture" on public.commerce_invoices for select to authenticated
  using (commerce_id = (select auth.uid())
         or (order_id is not null and exists (select 1 from commerce_orders o where o.id = commerce_invoices.order_id and o.client_id = (select auth.uid()))));

drop policy if exists "variantes: lecture du propriétaire" on public.commerce_product_variants;
alter policy "variantes: lecture publique" on public.commerce_product_variants to anon;
create policy "variantes: lecture" on public.commerce_product_variants for select to authenticated
  using (exists (select 1 from commerce_products p where p.id = commerce_product_variants.product_id and p.commerce_id = (select auth.uid()))
         or (is_active and exists (select 1 from commerce_products p where p.id = commerce_product_variants.product_id and p.is_active and pro_is_public_commerce(p.commerce_id))));

drop policy if exists "produits: lecture du propriétaire" on public.commerce_products;
alter policy "produits: lecture publique du catalogue" on public.commerce_products to anon;
create policy "produits: lecture" on public.commerce_products for select to authenticated
  using (commerce_id = (select auth.uid()) or (is_active and pro_is_public_commerce(commerce_id)));

drop policy if exists "politiques commerce: lecture propriétaire" on public.commerce_shop_policies;
alter policy "politiques commerce: lecture publique" on public.commerce_shop_policies to anon;
create policy "politiques commerce: lecture" on public.commerce_shop_policies for select to authenticated
  using (commerce_id = (select auth.uid()) or pro_is_public_commerce(commerce_id));

drop policy if exists "community posts: author read" on public.community_posts;
alter policy "community posts: approved read" on public.community_posts to anon;
create policy "community posts: read" on public.community_posts for select to authenticated
  using (status = 'approved' or author_id = (select auth.uid()));

-- happy_hours : la lecture est déjà ouverte à tous ; la règle du propriétaire ne garde que l'écriture
drop policy if exists "happy_hours propriétaire" on public.happy_hours;
create policy "happy_hours propriétaire: ajout" on public.happy_hours for insert to authenticated
  with check (commerce_id = (select auth.uid()));
create policy "happy_hours propriétaire: modification" on public.happy_hours for update to authenticated
  using (commerce_id = (select auth.uid())) with check (commerce_id = (select auth.uid()));
create policy "happy_hours propriétaire: suppression" on public.happy_hours for delete to authenticated
  using (commerce_id = (select auth.uid()));

drop policy if exists "portfolio: lecture par le propriétaire" on public.portfolio_items;
drop policy if exists "portfolio: lecture publique des approuvés" on public.portfolio_items;
create policy "portfolio: lecture" on public.portfolio_items for select to authenticated
  using ((select auth.uid()) = user_id or pro_is_public(user_id));

drop policy if exists "pro zones: lecture" on public.professional_areas;
drop policy if exists "zones: lecture publique des approuvés" on public.professional_areas;
create policy "zones: lecture" on public.professional_areas for select to authenticated
  using ((select auth.uid()) = user_id or pro_is_public(user_id));

drop policy if exists "catégories pro: lecture publique des approuvés" on public.professional_categories;
drop policy if exists "pro catégories: lecture" on public.professional_categories;
create policy "catégories pro: lecture" on public.professional_categories for select to authenticated
  using ((select auth.uid()) = user_id or pro_is_public(user_id));

drop policy if exists "services: lecture par le propriétaire" on public.services;
drop policy if exists "services: lecture publique des actifs" on public.services;
create policy "services: lecture" on public.services for select to authenticated
  using ((select auth.uid()) = user_id or (is_active and pro_is_public(user_id)));
