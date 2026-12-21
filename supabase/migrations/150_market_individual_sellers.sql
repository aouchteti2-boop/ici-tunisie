-- 150 : vendeurs particuliers (objets d'occasion) — même protection LENA, garanties différentes :
--       pas de patente, mais téléphone vérifié + CIN + engagement signé + état de l'objet déclaré + limites.

alter table mk.merchants add column if not exists kind text not null default 'pro';
do $$ begin
  alter table mk.merchants add constraint merchants_kind_check check (kind in ('pro', 'individual'));
exception when duplicate_object then null; end $$;
alter table mk.merchants add column if not exists individual_terms_version int;

alter table mk.products add column if not exists condition text;
alter table mk.products add column if not exists defects text;
do $$ begin
  alter table mk.products add constraint products_condition_check check (condition is null or condition in ('new', 'like_new', 'good', 'fair'));
exception when duplicate_object then null; end $$;

insert into mk.settings (key, value) values
 ('individual_terms', jsonb_build_object('version', 1,
   'text', 'En vendant sur LENA comme particulier, je m''engage à : vendre uniquement des objets qui m''appartiennent ; décrire honnêtement l''état de l''objet et ses défauts ; '
     || 'publier des photos réelles de l''objet ; remettre le colis à la société de livraison LENA ; accepter la vérification du client à la livraison et le retour si l''objet ne correspond pas à l''annonce ; '
     || 'respecter la médiation de LENA en cas de litige. Ma pièce d''identité et mon numéro vérifié servent de garantie : en cas de fraude, LENA bloque le compte et peut engager des poursuites. '
     || 'Cet engagement vaut contrat entre moi et LENA.',
   'conditions', jsonb_build_array('Numéro de téléphone vérifié', 'Photo de la carte d''identité (CIN)', 'Photos réelles de chaque objet', 'État et défauts déclarés', 'Engagement accepté dans l''application'))),
 ('individual_sale', jsonb_build_object(
   'delivery', 'Livraison par une société partenaire LENA. Paiement à la livraison.',
   'returns', 'Vente entre particuliers : le client vérifie l''objet à la livraison. Retour accepté si l''objet ne correspond pas à l''annonce (état, défauts, photos). Pas de retour pour simple changement d''avis.',
   'warranty', 'Objet d''occasion vendu dans l''état déclaré, sans garantie fabricant sauf mention contraire.')),
 ('individual_limits', jsonb_build_object('max_products', 20, 'max_price', 3000))
on conflict (key) do nothing;

-- Carte boutique : type de vendeur
do $$ declare d text; begin
  d := pg_get_functiondef('mk.merchant_card(mk.merchants)'::regprocedure);
  if position('''kind'', m.kind' in d) = 0 then
    if position('''products'', (select count(*)' in d) = 0 then raise exception 'merchant_card : motif introuvable'; end if;
    execute replace(d, '''products'', (select count(*)', '''kind'', m.kind, ''products'', (select count(*)');
  end if;
  d := pg_get_functiondef('public.mk_me()'::regprocedure);
  if position('''kind'', m.kind' in d) = 0 then
    if position('''terms_version'', m.terms_version' in d) = 0 then raise exception 'mk_me : motif introuvable'; end if;
    execute replace(d, '''terms_version'', m.terms_version', '''terms_version'', m.terms_version, ''kind'', m.kind, ''individual_terms_version'', m.individual_terms_version');
  end if;
  d := pg_get_functiondef('public.mk_admin_terms_save(text, jsonb)'::regprocedure);
  if position('when ''individual'' then' in d) = 0 then
    if position('when ''company'' then ''company_terms'' end' in d) = 0 then raise exception 'mk_admin_terms_save : motif introuvable'; end if;
    execute replace(d, 'when ''company'' then ''company_terms'' end',
      'when ''company'' then ''company_terms'' when ''individual'' then ''individual_terms'' when ''individual_sale'' then ''individual_sale'' end');
  end if;
end $$;

-- Conditions de vente : particulier → règles « vente entre particuliers »
create or replace function mk.terms_for(m mk.merchants) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'delivery', coalesce(nullif(m.policies->>'delivery', ''), case when m.kind = 'individual' then i.value->>'delivery' end, d.value->>'delivery'),
    'returns', case when m.kind = 'individual' then i.value->>'returns' else coalesce(nullif(m.policies->>'returns', ''), d.value->>'returns') end,
    'warranty', coalesce(nullif(m.policies->>'warranty', ''), case when m.kind = 'individual' then i.value->>'warranty' end, d.value->>'warranty'),
    'individual', m.kind = 'individual')
  from mk.settings d left join mk.settings i on i.key = 'individual_sale' where d.key = 'agreement_terms'
$$;

create or replace function public.mk_terms() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('merchant', (select value from mk.settings where key = 'merchant_terms'),
                            'sale', (select value from mk.settings where key = 'agreement_terms'),
                            'company', (select value from mk.settings where key = 'company_terms'),
                            'individual', (select value from mk.settings where key = 'individual_terms'),
                            'individual_sale', (select value from mk.settings where key = 'individual_sale'),
                            'individual_limits', (select value from mk.settings where key = 'individual_limits'))
$$;

-- Inscription d'un particulier
create or replace function public.mk_individual_register(p_name text, p_phone text, p_governorate text, p_address text, p_description text, p_cin_path text, p_version int)
returns uuid language plpgsql security definer set search_path = mk, public as $$
declare mid uuid; a mk.accounts; v int := ((select value from mk.settings where key = 'individual_terms')->>'version')::int;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 or mk.phone8(p_phone) is null then raise exception 'Nom et téléphone obligatoires.'; end if;
  select * into a from mk.accounts where user_id = auth.uid();
  if a.phone_verified_at is null or a.phone8 is distinct from mk.phone8(p_phone) then raise exception 'Vérifiez d''abord ce numéro de téléphone.'; end if;
  if char_length(coalesce(p_cin_path, '')) < 5 then raise exception 'Ajoutez la photo de votre carte d''identité.'; end if;
  if p_version is distinct from v then raise exception 'Les conditions ont changé : relisez-les.'; end if;
  if exists (select 1 from mk.merchants where owner_id = auth.uid() and kind = 'pro') then raise exception 'Vous avez déjà une boutique.'; end if;
  insert into mk.merchants (owner_id, name, phone, address, governorate, description, legal, kind, individual_terms_version)
  values (auth.uid(), btrim(p_name), btrim(p_phone), p_address, p_governorate, p_description, jsonb_build_object('cin_path', p_cin_path), 'individual', v)
  on conflict (owner_id) do update set name = excluded.name, phone = excluded.phone, address = excluded.address, governorate = excluded.governorate,
    description = excluded.description, legal = excluded.legal, individual_terms_version = excluded.individual_terms_version,
    status = case when mk.merchants.status = 'rejected' then 'pending' else mk.merchants.status end, updated_at = now()
  returning id into mid;
  insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', mid, 'submitted', 'particulier', auth.uid());
  perform mk.notify_admins('merchant_submitted', jsonb_build_object('merchant_id', mid, 'name', btrim(p_name), 'kind', 'individual'));
  return mid;
end $$;

create or replace function public.mk_individual_accept_terms(p_version int) returns void language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); v int := ((select value from mk.settings where key = 'individual_terms')->>'version')::int;
begin
  if mid is null then raise exception 'Créez d''abord votre boutique.'; end if;
  if p_version is distinct from v then raise exception 'Les conditions ont changé : relisez-les.'; end if;
  update mk.merchants set individual_terms_version = v where id = mid and kind = 'individual';
end $$;

-- État de l'objet (occasion)
create or replace function public.mk_product_condition(p_id uuid, p_condition text, p_defects text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if p_condition is not null and p_condition not in ('new', 'like_new', 'good', 'fair') then raise exception 'Valeur invalide.'; end if;
  update mk.products set condition = p_condition, defects = left(nullif(btrim(p_defects), ''), 500), updated_at = now()
   where id = p_id and merchant_id = mk.my_merchant();
  if not found then raise exception 'Produit introuvable.'; end if;
end $$;

-- Limites des particuliers
create or replace function mk.trg_individual_limits() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare k text; l jsonb := coalesce((select value from mk.settings where key = 'individual_limits'), '{}'); n int;
begin
  select kind into k from mk.merchants where id = new.merchant_id;
  if k is distinct from 'individual' then return new; end if;
  if new.price > coalesce((l->>'max_price')::numeric, 3000) then
    raise exception 'Prix maximum pour un particulier : % DT.', coalesce((l->>'max_price')::numeric, 3000);
  end if;
  if new.active and (tg_op = 'INSERT' or not old.active) then
    select count(*) into n from mk.products where merchant_id = new.merchant_id and active and id <> new.id;
    if n >= coalesce((l->>'max_products')::int, 20) then raise exception 'Maximum % objets en vente pour un particulier.', coalesce((l->>'max_products')::int, 20); end if;
  end if;
  new.condition := coalesce(new.condition, 'good');
  return new;
end $$;
drop trigger if exists mk_products_individual on mk.products;
create trigger mk_products_individual before insert or update of price, active, condition on mk.products for each row execute function mk.trg_individual_limits();

do $$ declare f text; begin
  foreach f in array array['public.mk_individual_register(text, text, text, text, text, text, int)', 'public.mk_individual_accept_terms(int)',
    'public.mk_product_condition(uuid, text, text)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
