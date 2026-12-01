-- 061 :
-- 1) « Qui a ce produit ? » va seulement aux commerces concernés : ceux qui ont le produit dans leur catalogue,
--    ou dont le métier correspond (café → épiceries, supérettes…). Plus jamais chez le coiffeur.
-- 2) Le commerçant et le pro peuvent aussi effacer de LEUR historique ce qui est terminé
--    (commandes, réservations, rendez-vous, demandes de devis refusées / fermées). Rien n'est supprimé chez l'autre.

-- ===================================================================== 1. Cibler les bonnes boutiques
-- Texte sans majuscules ni accents (pour comparer les mots)
create or replace function public.norm_txt(t text) returns text
language sql immutable set search_path = public as $$
  select lower(translate(coalesce(t, ''), 'ÀÂÄÉÈÊËÎÏÔÖÙÛÜÇàâäéèêëîïôöùûüç', 'aaaeeeeiioouuucaaaeeeeiioouuuc'))
$$;

-- Mots qui disent ce que vend chaque type de commerce (français, derja, arabe), écrits sans accents
create table if not exists public.category_keywords (
  category_slug text not null,
  word text not null,
  primary key (category_slug, word)
);
alter table public.category_keywords enable row level security;
drop policy if exists "mots des catégories: lecture" on public.category_keywords;
create policy "mots des catégories: lecture" on public.category_keywords for select to authenticated using (true);

insert into public.category_keywords (category_slug, word)
select s, unnest(w) from (values
  ('epiceries', array['cafe','the','sucre','huile','lait','farine','pate','pates','riz','sel','conserve','tomate','harissa','couscous','oeuf','oeufs','eau','savon','shampoing','javel','biscuit','biscuits','chocolat','beurre','fromage','yaourt','semoule','epice','epices','thon','sardine','qahwa','9ahwa','kahwa','gahwa','sokkor','zit','7lib','hlib','makrouna','m9arna','قهوة','سكر','زيت','حليب','فارينة','مقرونة','ملح','شاي','ماء','طماطم','عظم','عضم']),
  ('supermarches', array['cafe','the','sucre','huile','lait','farine','pate','pates','riz','sel','conserve','tomate','harissa','couscous','oeuf','oeufs','eau','savon','shampoing','javel','lessive','detergent','couche','couches','biscuit','biscuits','chocolat','beurre','fromage','yaourt','semoule','thon','qahwa','9ahwa','kahwa','gahwa','sokkor','zit','7lib','hlib','قهوة','سكر','زيت','حليب','فارينة','مقرونة','ملح','شاي','ماء']),
  ('boulangeries', array['pain','baguette','khobz','tabouna','croissant','خبز']),
  ('patisseries', array['gateau','gateaux','baklawa','makroudh','tarte','cake','7lou','hlou','حلويات','حلو']),
  ('boucheries', array['viande','agneau','boeuf','veau','poulet','merguez','kebda','lham','l7am','لحم','دجاج','علوش']),
  ('poissonneries', array['poisson','crevette','crevettes','calamar','hout','7out','حوت','سمك']),
  ('fruits-legumes', array['fruit','fruits','legume','legumes','pomme','banane','orange','batata','khodra','5odhra','ghalla','خضرة','غلة','بطاطا']),
  ('quincaillerie', array['vis','clou','clous','ciment','peinture','robinet','tuyau','outil','outils','perceuse','cable','ampoule','prise']),
  ('electronique', array['tele','television','frigo','refrigerateur','machine','climatiseur','four','micro','aspirateur','ordinateur','ventilateur','تلفزة','ثلاجة']),
  ('telephonie', array['telephone','portable','chargeur','ecouteur','ecouteurs','smartphone','puce','recharge','pochette','تلفون']),
  ('librairies', array['cahier','cahiers','stylo','stylos','livre','livres','cartable','papier','crayon','كراس','كتاب']),
  ('vetements', array['pantalon','chemise','robe','chaussure','chaussures','basket','baskets','veste','pull','jean','tricot','حذاء','سروال']),
  ('parfumerie', array['parfum','creme','maquillage','deodorant','shampoing','vernis','عطر']),
  ('jouets', array['jouet','jouets','poupee','ballon','lego','peluche']),
  ('fleuristes', array['fleur','fleurs','bouquet','rose','roses','ورد']),
  ('animaleries', array['chat','chien','croquette','croquettes','oiseau','litiere']),
  ('opticiens', array['lunette','lunettes','lentille','lentilles','نظارات']),
  ('bijouteries', array['bague','collier','bracelet','boucle','montre','ذهب']),
  ('meubles-deco', array['chaise','table','lit','canape','armoire','rideau','tapis','matelas']),
  ('pieces-auto', array['pneu','pneus','batterie','filtre','frein','plaquette','bougie','essuie']),
  ('restaurants', array['pizza','sandwich','plat','libanais','makloub','chapati','burger','kafteji','lablebi','ojja']),
  ('cafes', array['express','capucin','cappuccino','jus','citronnade','chicha']),
  ('pressing', array['pressing','repassage','nettoyage','laverie'])
) v(s, w)
on conflict do nothing;

-- À qui une question a été envoyée
create table if not exists public.product_ask_targets (
  ask_id uuid not null references public.product_asks(id) on delete cascade,
  commerce_id uuid not null references public.profiles(id) on delete cascade,
  primary key (ask_id, commerce_id)
);
alter table public.product_ask_targets enable row level security;
drop policy if exists "cibles: le commerce" on public.product_ask_targets;
create policy "cibles: le commerce" on public.product_ask_targets for select to authenticated using (commerce_id = auth.uid());

-- Les commerces concernés par une question, dans la zone (seulement ceux qui vendent : pas coiffeur, lavage…)
create or replace function public.product_ask_candidates(p_body text, p_governorate smallint, p_delegation integer, p_except uuid)
returns table (commerce_id uuid)
language sql stable security definer set search_path = public as $$
  with words as (
    select distinct w from regexp_split_to_table(public.norm_txt(p_body), '[^a-z0-9؀-ۿ]+') w
     where char_length(w) >= 3
       and w not in ('kilo','kilos','kg','gramme','grammes','litre','litres','une','des','les','pour','avec','svp','qui',
                     'est','que','pas','sur','dans','chkoun','3andou','andou','fama','famma','nheb','n7eb','bghit','عندو','شكون','فما','كيلو')
  ), shops as (
    select p.user_id from professional_profiles p
     where p.account_kind = 'commerce' and p.user_id <> p_except and public.pro_is_public(p.user_id)
       and p.governorate_id = p_governorate and (p_delegation is null or p.delegation_id is null or p.delegation_id = p_delegation)
       and exists (select 1 from professional_categories pc join categories c on c.id = pc.category_id
                    where pc.user_id = p.user_id and c.allow_orders)
  ), by_product as (
    select distinct s.user_id from shops s
      join commerce_products cp on cp.commerce_id = s.user_id and cp.is_active
      join words on public.norm_txt(cp.title) like '%' || words.w || '%'
  ), by_trade as (
    select distinct s.user_id from shops s
      join professional_categories pc on pc.user_id = s.user_id
      join categories c on c.id = pc.category_id
      join words on true
     where exists (select 1 from category_keywords k
                    where k.category_slug = c.slug
                      and (k.word = words.w or (char_length(words.w) >= 4 and (k.word like words.w || '%' or words.w like k.word || '%'))))
        or public.norm_txt(c.name_fr) like '%' || words.w || '%'
        or c.name_ar like '%' || words.w || '%'
  ), matched as (
    select user_id from by_product union select user_id from by_trade
  ), general as (
    -- Rien de précis : les épiceries / supérettes / autres commerces de la zone
    select s.user_id from shops s
     where not exists (select 1 from matched)
       and exists (select 1 from professional_categories pc join categories c on c.id = pc.category_id
                    where pc.user_id = s.user_id and c.slug in ('epiceries', 'supermarches', 'autres-commerces'))
  )
  select user_id from matched
  union select user_id from general
  limit 60
$$;
revoke execute on function public.product_ask_candidates(text, smallint, integer, uuid) from public, anon, authenticated;

create or replace function public.create_product_ask(p_body text, p_governorate smallint, p_delegation integer) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); aid uuid; n integer := 0; s record;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_body, ''))) not between 3 and 200 then raise exception 'Écrivez le produit (3 à 200 caractères).'; end if;
  if p_governorate is null then raise exception 'Choisissez votre zone.'; end if;
  if (select count(*) from product_asks where client_id = uid and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'Maximum 5 questions par jour.';
  end if;
  insert into product_asks (client_id, body, governorate_id, delegation_id)
  values (uid, btrim(p_body), p_governorate, p_delegation) returning id into aid;
  for s in select commerce_id from public.product_ask_candidates(p_body, p_governorate, p_delegation, uid) loop
    insert into product_ask_targets (ask_id, commerce_id) values (aid, s.commerce_id) on conflict do nothing;
    perform public.notify(s.commerce_id, 'product_ask', jsonb_build_object('ask_id', aid, 'body', left(btrim(p_body), 80)));
    n := n + 1;
  end loop;
  return jsonb_build_object('id', aid, 'sent_to', n);
end $$;
revoke execute on function public.create_product_ask(text, smallint, integer) from public, anon;
grant execute on function public.create_product_ask(text, smallint, integer) to authenticated;

-- Le commerçant ne voit que les questions qui lui ont été envoyées (les anciennes sans cible restent visibles)
create or replace function public.shop_product_asks() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) from (
    select a.id, a.body, a.created_at, a.expires_at,
           (select jsonb_build_object('available', r.available, 'price', r.price, 'note', r.note)
              from product_ask_replies r where r.ask_id = a.id and r.commerce_id = auth.uid()) as my_reply
      from product_asks a
      join professional_profiles p on p.user_id = auth.uid() and p.account_kind = 'commerce'
     where a.expires_at > now() and a.client_id <> auth.uid()
       and (exists (select 1 from product_ask_targets t where t.ask_id = a.id and t.commerce_id = auth.uid())
            or (not exists (select 1 from product_ask_targets t where t.ask_id = a.id)
                and a.governorate_id = p.governorate_id and (a.delegation_id is null or a.delegation_id = p.delegation_id)))
     order by a.created_at desc limit 50) x
$$;

-- ===================================================================== 2. Historique du commerçant / du pro
do $$
declare c record;
begin
  for c in select conname from pg_constraint
            where conrelid = 'public.client_hidden_items'::regclass and contype = 'c'
              and pg_get_constraintdef(oid) ilike '%kind%' loop
    execute format('alter table public.client_hidden_items drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.client_hidden_items add constraint client_hidden_items_kind_check
  check (kind in ('order', 'cbooking', 'booking', 'request', 'wallet', 'assignment'));

-- Terminé (ou annulé) ET à moi : en tant que client, commerçant ou pro
create or replace function public.client_item_finished(p_kind text, p_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select case p_kind
    when 'order' then exists (select 1 from commerce_orders where id = p_id and auth.uid() in (client_id, commerce_id)
                               and status in ('completed', 'cancelled', 'rejected'))
    when 'cbooking' then exists (select 1 from commerce_bookings where id = p_id and auth.uid() in (client_id, commerce_id)
                               and status in ('done', 'cancelled', 'declined', 'no_show'))
    when 'booking' then exists (select 1 from bookings where id = p_id and auth.uid() in (client_id, professional_id)
                               and status in ('completed', 'paid', 'cancelled', 'refunded'))
    when 'request' then exists (select 1 from requests where id = p_id and client_id = auth.uid()
                               and status in ('accepted', 'declined', 'cancelled', 'expired'))
    when 'assignment' then exists (select 1 from request_assignments ra join requests r on r.id = ra.request_id
                                   where ra.id = p_id and ra.professional_id = auth.uid()
                                     and (ra.status in ('declined', 'closed') or r.status in ('cancelled', 'expired', 'completed')))
    when 'wallet' then exists (select 1 from commerce_orders where id = p_id and client_id = auth.uid()
                               and (payment_status in ('paid', 'refunded') or status in ('cancelled', 'rejected')))
                     or exists (select 1 from payments where id = p_id and payer_id = auth.uid() and status <> 'pending')
    else false end
$$;

create or replace function public.clear_history(p_kind text) returns integer
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); n integer;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  insert into client_hidden_items (user_id, kind, item_id)
  select uid, p_kind, x.id from (
    select id from commerce_orders where p_kind = 'order' and uid in (client_id, commerce_id) and status in ('completed', 'cancelled', 'rejected')
    union all
    select id from commerce_bookings where p_kind = 'cbooking' and uid in (client_id, commerce_id) and status in ('done', 'cancelled', 'declined', 'no_show')
    union all
    select id from bookings where p_kind = 'booking' and uid in (client_id, professional_id) and status in ('completed', 'paid', 'cancelled', 'refunded')
    union all
    select id from requests where p_kind = 'request' and client_id = uid and status in ('accepted', 'declined', 'cancelled', 'expired')
    union all
    select ra.id from request_assignments ra join requests r on r.id = ra.request_id
     where p_kind = 'assignment' and ra.professional_id = uid
       and (ra.status in ('declined', 'closed') or r.status in ('cancelled', 'expired', 'completed'))
    union all
    select id from commerce_orders where p_kind = 'wallet' and client_id = uid
       and (payment_status in ('paid', 'refunded') or status in ('cancelled', 'rejected'))
    union all
    select id from payments where p_kind = 'wallet' and payer_id = uid and status <> 'pending'
  ) x
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.clear_history(text) from public, anon;
grant execute on function public.clear_history(text) to authenticated;
