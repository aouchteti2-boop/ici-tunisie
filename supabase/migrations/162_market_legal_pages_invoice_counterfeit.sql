-- LENA (nouvelle app) : pages légales publiques, identité légale du vendeur, facture PDF, signalement de contrefaçon.

-- 1. Pages légales (CGU, confidentialité, mentions légales) modifiables par l'admin
insert into mk.settings (key, value) values ('legal_pages', jsonb_build_object(
  'version', 1,
  'entity', jsonb_build_object('name', '', 'form', '', 'rne', '', 'tax_id', '', 'capital', '', 'address', '', 'email', '', 'phone', '', 'director', '',
                               'host', 'Supabase Inc. (base de données) et Google Firebase Hosting (site web)', 'inpdp', ''),
  'cgu', $cgu$1. Objet
LENA est une plateforme en ligne qui met en relation des clients, des commerçants (professionnels et vendeurs particuliers) et des sociétés de livraison en Tunisie. LENA n'est pas le vendeur des produits : chaque vente est conclue directement entre le client et le commerçant indiqué sur la fiche produit et sur la facture.

2. Compte
L'utilisateur fournit des informations exactes (nom, téléphone, adresse). Le numéro de téléphone est vérifié par un code. L'utilisateur garde son compte personnel et ne le prête pas.

3. Commandes
Le prix affiché, les frais de livraison et le total sont présentés avant la confirmation. La commande est confirmée par le client puis acceptée par le commerçant. Le client reçoit un récapitulatif écrit (loi n° 2000-83, art. 25 et suivants).

4. Paiement
Le paiement se fait à la livraison (espèces) sauf autre moyen proposé dans l'application. Le livreur remet le colis contre le code de livraison du client.

5. Droit de retour
Le client peut renoncer à l'achat dans un délai de 10 jours ouvrables à compter de la réception, sauf exceptions prévues par la loi (produits personnalisés, périssables, hygiène une fois descellés…). Le remboursement se fait dans les 10 jours suivant le retour du produit.

6. Garantie et litiges
Le commerçant répond des défauts du produit (Code des obligations et des contrats, vices cachés). En cas de problème, le client ouvre un litige dans l'application. LENA propose une solution ; si une partie la refuse, LENA rend une décision. La partie qui la conteste peut saisir le comité juridique de LENA dans les 72 heures, selon les frais indiqués dans l'application.

7. Produits interdits et contrefaçons
Il est interdit de vendre des produits contrefaits, dangereux ou illégaux. Tout utilisateur peut signaler un produit. LENA peut masquer un produit ou suspendre un compte en attendant la vérification.

8. Responsabilité de LENA
LENA met en œuvre les moyens raisonnables pour le bon fonctionnement du service et la vérification des commerçants, sans garantir l'absence d'interruption. LENA n'est pas responsable de l'exécution du contrat de vente, sauf faute de sa part.

9. Données personnelles
Voir la Politique de confidentialité.

10. Droit applicable
Les présentes conditions sont soumises au droit tunisien. À défaut d'accord amiable, les tribunaux tunisiens compétents sont saisis.$cgu$,
  'privacy', $pv$1. Responsable du traitement
L'exploitant de LENA (voir Mentions légales) traite vos données conformément à la loi organique n° 2004-63 du 27 juillet 2004 sur la protection des données personnelles.

2. Données collectées
Nom, numéro de téléphone, adresses de livraison, commandes, messages avec les commerçants, avis, photos envoyées (litiges, preuves de livraison) et données techniques (appareil, erreurs).

3. Pourquoi
Créer votre compte, traiter et livrer vos commandes, gérer les retours et les litiges, lutter contre la fraude, vous envoyer des notifications sur vos commandes, et, seulement si vous l'acceptez, des offres.

4. Qui reçoit vos données
Le commerçant et la société de livraison de chaque commande reçoivent uniquement ce qui est nécessaire (nom, téléphone, adresse). Vos données ne sont jamais vendues.

5. Hébergement
Les données sont hébergées par nos prestataires techniques (voir Mentions légales), qui peuvent se trouver hors de Tunisie, avec les garanties prévues par la loi.

6. Durée
Les données de compte sont conservées tant que le compte est actif. Les données de commande et de facturation sont conservées pendant la durée légale de conservation des documents commerciaux.

7. Vos droits
Vous pouvez accéder à vos données, les corriger, vous opposer à leur traitement ou demander leur suppression depuis l'écran « Confidentialité » de l'application ou en écrivant à l'adresse indiquée dans les Mentions légales. Vous pouvez aussi saisir l'Instance nationale de protection des données personnelles (INPDP).$pv$))
on conflict (key) do nothing;

create or replace function public.mk_terms() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('merchant', (select value from mk.settings where key = 'merchant_terms'),
                            'sale', (select value from mk.settings where key = 'agreement_terms'),
                            'company', (select value from mk.settings where key = 'company_terms'),
                            'individual', (select value from mk.settings where key = 'individual_terms'),
                            'individual_sale', (select value from mk.settings where key = 'individual_sale'),
                            'individual_limits', (select value from mk.settings where key = 'individual_limits'),
                            'legal', (select value from mk.settings where key = 'legal_pages'))
$$;
grant execute on function public.mk_terms() to anon, authenticated;

create or replace function public.mk_admin_terms_save(p_kind text, p_value jsonb) returns integer
language plpgsql security definer set search_path = mk, public as $$
declare k text := case p_kind when 'merchant' then 'merchant_terms' when 'sale' then 'agreement_terms' when 'company' then 'company_terms'
                              when 'individual' then 'individual_terms' when 'individual_sale' then 'individual_sale' when 'legal' then 'legal_pages' end; v int;
begin
  perform mk.alog('terms_save', 'admin', null, left(jsonb_build_object('p_kind', p_kind)::text, 480));
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if k is null or jsonb_typeof(p_value) <> 'object' then raise exception 'Réglage invalide.'; end if;
  v := coalesce(((select value from mk.settings where key = k)->>'version')::int, 0) + 1;
  insert into mk.settings (key, value) values (k, p_value || jsonb_build_object('version', v))
  on conflict (key) do update set value = excluded.value;
  return v;
end $$;

-- 2. Identité légale du vendeur (visible par les clients, loi 2000-83)
create or replace function mk.merchant_legal(m mk.merchants) returns jsonb language sql stable set search_path = mk, public as $$
  select jsonb_strip_nulls(jsonb_build_object(
    'legal_name', nullif(btrim(coalesce(m.legal->>'legal_name', '')), ''),
    'rne', nullif(btrim(coalesce(m.legal->>'rne', '')), ''),
    'tax_id', nullif(btrim(coalesce(m.legal->>'tax_id', '')), ''),
    'address', nullif(btrim(concat_ws(', ', nullif(btrim(coalesce(m.address, '')), ''), m.governorate)), ''),
    'individual', m.kind = 'individual'))
$$;

create or replace function mk.merchant_card(m mk.merchants) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', m.id, 'name', m.name, 'description', m.description, 'governorate', m.governorate,
    'logo', m.logo_path, 'cover', m.cover_path, 'verified', m.verification = 'approved', 'rating', m.rating,
    'ratings_count', m.ratings_count, 'socials', m.socials, 'policies', m.policies, 'phone', m.phone,
    'delivered', m.delivered_count, 'success', m.success_rate,
    'closed_until', case when m.closed_until >= current_date then m.closed_until end, 'closed_note', case when m.closed_until >= current_date then m.closed_note end,
    'kind', m.kind, 'products', (select count(*) from mk.products p where p.merchant_id = m.id and p.active),
    'legal', mk.merchant_legal(m))
$$;

create or replace function public.mk_merchant_legal_save(p_legal_name text, p_rne text, p_tax_id text) returns jsonb
language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m.id is null then raise exception 'Boutique introuvable.'; end if;
  if m.kind <> 'individual' and char_length(btrim(coalesce(p_legal_name, ''))) < 2 then raise exception 'Écrivez le nom légal (personne ou société).'; end if;
  if m.verification = 'approved' and coalesce(m.legal->>'rne', '') <> '' and btrim(coalesce(p_rne, '')) <> coalesce(m.legal->>'rne', '') then
    raise exception 'Le n° RNE d''une boutique vérifiée se change via le support (nouvelle vérification).';
  end if;
  update mk.merchants set legal = coalesce(legal, '{}') || jsonb_build_object('legal_name', left(btrim(coalesce(p_legal_name, '')), 120),
      'rne', left(btrim(coalesce(p_rne, '')), 40), 'tax_id', left(btrim(coalesce(p_tax_id, '')), 40)), updated_at = now()
   where id = m.id returning * into m;
  perform mk.alog('merchant_legal', 'merchant', m.name, null);
  return mk.merchant_legal(m);
end $$;
revoke all on function public.mk_merchant_legal_save(text, text, text) from public, anon;
grant execute on function public.mk_merchant_legal_save(text, text, text) to authenticated;

-- 3. Facture (commande livrée) : client, commerçant ou admin
create or replace function public.mk_order_invoice(p_id uuid) returns jsonb
language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders; m mk.merchants; e jsonb := coalesce((select value->'entity' from mk.settings where key = 'legal_pages'), '{}');
begin
  select * into o from mk.orders where id = p_id;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  select * into m from mk.merchants where id = o.merchant_id;
  if not coalesce(o.client_id = auth.uid() or m.owner_id = auth.uid() or mk.is_admin(), false) then raise exception 'Commande introuvable.'; end if;
  if o.status not in ('delivered', 'return_requested', 'returning', 'returned', 'disputed') then
    raise exception 'La facture est disponible une fois la commande livrée.';
  end if;
  return jsonb_build_object(
    'invoice_no', 'F-' || o.number, 'number', o.number, 'ordered_at', o.created_at,
    'delivered_at', coalesce(o.cod_collected_at, o.updated_at),
    'items', o.items, 'subtotal', o.subtotal, 'discount', coalesce(o.discount, 0), 'delivery_fee', o.delivery_fee, 'total', o.total,
    'payment_method', o.payment_method, 'promo_code', o.promo_code,
    'customer', jsonb_build_object('name', o.customer_name, 'phone', o.phone, 'address', concat_ws(', ', o.address, o.city, o.governorate)),
    'seller', mk.merchant_legal(m) || jsonb_build_object('name', m.name, 'phone', m.phone, 'email', m.email),
    'platform', jsonb_build_object('name', coalesce(nullif(e->>'name', ''), 'LENA'), 'rne', e->>'rne', 'tax_id', e->>'tax_id',
                                   'address', e->>'address', 'email', e->>'email'));
end $$;
revoke all on function public.mk_order_invoice(uuid) from public, anon;
grant execute on function public.mk_order_invoice(uuid) to authenticated;

-- 4. Signalement de contrefaçon
alter table mk.reports add column if not exists kind text not null default 'other';
alter table mk.reports add column if not exists auto_hidden boolean not null default false;
insert into mk.settings (key, value) values ('counterfeit', '{"hide_after": 3}') on conflict (key) do nothing;

drop function if exists public.mk_report(text, uuid, text, text);
create or replace function public.mk_report(p_type text, p_id uuid, p_reason text, p_details text, p_kind text default null) returns jsonb
language plpgsql security definer set search_path = mk, public as $$
declare k text := case when p_kind = 'counterfeit' then 'counterfeit' else 'other' end; n int; pr mk.products; hidden boolean := false;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if p_type not in ('product', 'merchant') or char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Choisissez une raison.'; end if;
  if k = 'counterfeit' and char_length(btrim(coalesce(p_details, ''))) < 10 then
    raise exception 'Expliquez en quelques mots pourquoi le produit est faux (au moins 10 caractères).';
  end if;
  if exists (select 1 from mk.reports where reporter = auth.uid() and target_id = p_id and status = 'open') then raise exception 'Déjà signalé, merci.'; end if;
  insert into mk.reports (reporter, target_type, target_id, reason, details, kind)
  values (auth.uid(), p_type, p_id, left(btrim(p_reason), 120), left(p_details, 1000), k);
  if k = 'counterfeit' and p_type = 'product' then
    select count(distinct reporter) into n from mk.reports where target_id = p_id and kind = 'counterfeit' and status = 'open';
    select * into pr from mk.products where id = p_id;
    if pr.id is not null and pr.active and not coalesce(pr.admin_hidden, false)
       and n >= coalesce(((select value from mk.settings where key = 'counterfeit')->>'hide_after')::int, 3) then
      update mk.products set admin_hidden = true, active = false, updated_at = now() where id = p_id;
      update mk.reports set auto_hidden = true where target_id = p_id and kind = 'counterfeit' and status = 'open';
      perform mk.notify((select owner_id from mk.merchants where id = pr.merchant_id), 'product_hidden',
        jsonb_build_object('product_id', pr.id, 'name', pr.name,
          'note', 'Plusieurs clients signalent une contrefaçon. Produit masqué le temps de la vérification : envoyez au support une preuve d''authenticité (facture d''achat, certificat).'));
      perform mk.alog('product_hide', 'product', pr.name, 'auto : signalements de contrefaçon');
      hidden := true;
    end if;
  end if;
  perform mk.notify_admins('report_new', jsonb_build_object('type', p_type, 'id', p_id, 'reason', btrim(p_reason), 'kind', k, 'hidden', hidden));
  return jsonb_build_object('kind', k, 'hidden', hidden);
end $$;
revoke all on function public.mk_report(text, uuid, text, text, text) from public, anon;
grant execute on function public.mk_report(text, uuid, text, text, text) to authenticated;

create or replace function public.mk_admin_report_close(p_id uuid, p_action text, p_note text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare r mk.reports; mid uuid; was_auto boolean;
begin
  perform mk.alog('report_close', 'admin', null, left(jsonb_build_object('p_id', p_id, 'p_action', p_action, 'p_note', p_note)::text, 480));
  if not mk.staff_can('moderation') then raise exception 'Réservé à l''administration.'; end if;
  select * into r from mk.reports where id = p_id;
  if r.id is null then raise exception 'Signalement introuvable.'; end if;
  select bool_or(auto_hidden) into was_auto from mk.reports where target_id = r.target_id and status = 'open';
  if p_action = 'hide_product' and r.target_type = 'product' then
    update mk.products set active = false, updated_at = now() where id = r.target_id returning merchant_id into mid;
    perform mk.notify((select owner_id from mk.merchants where id = mid), 'product_hidden',
      jsonb_build_object('name', (select name from mk.products where id = r.target_id), 'note', p_note));
  elsif p_action = 'suspend_merchant' then
    mid := case when r.target_type = 'product' then (select merchant_id from mk.products where id = r.target_id) else r.target_id end;
    update mk.merchants set status = 'suspended', review_note = coalesce(nullif(btrim(p_note), ''), 'Suspendu après signalements'), updated_at = now() where id = mid;
    insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', mid, 'suspended', p_note, auth.uid());
    perform mk.notify((select owner_id from mk.merchants where id = mid), 'merchant_review', jsonb_build_object('status', 'suspended', 'note', p_note));
  elsif coalesce(was_auto, false) and r.target_type = 'product' then
    -- Signalement rejeté : le produit masqué automatiquement revient en ligne
    update mk.products set admin_hidden = false, active = true, updated_at = now() where id = r.target_id returning merchant_id into mid;
    perform mk.notify((select owner_id from mk.merchants where id = mid), 'product_restored',
      jsonb_build_object('product_id', r.target_id, 'name', (select name from mk.products where id = r.target_id), 'note', p_note));
  end if;
  update mk.reports set status = 'closed', action = coalesce(p_action, 'none'), note = p_note, closed_at = now()
   where target_id = r.target_id and status = 'open';
  perform public.admin_log(auth.uid(), 'mk_report', 'mk_report', p_id::text, jsonb_build_object('action', p_action));
end $$;
