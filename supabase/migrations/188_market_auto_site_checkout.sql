-- 1) Chaque boutique a automatiquement son site LENA (/b/<nom>) : une adresse est créée à partir de son nom
--    si elle n'en a pas (le modèle « Classique » s'applique tant que le commerçant n'a rien choisi).
-- 2) Commande depuis le site : estimation des frais de livraison avant de confirmer (même calcul que mk_place_order).
create or replace function mk.slug_free(p_name text, p_id uuid)
returns text language plpgsql stable security definer set search_path = mk, public as $$
declare b text; s text; n int := 0;
begin
  b := lower(translate(coalesce(p_name, ''), 'ÀÁÂÃÄÅàáâãäåÈÉÊËèéêëÌÍÎÏìíîïÒÓÔÕÖòóôõöÙÚÛÜùúûüÇçÑñ', 'AAAAAAaaaaaaEEEEeeeeIIIIiiiiOOOOOoooooUUUUuuuuCcNn'));
  b := btrim(regexp_replace(b, '[^a-z0-9]+', '-', 'g'), '-');
  b := btrim(left(b, 34), '-');
  if char_length(b) < 3 then b := 'boutique-' || substr(replace(p_id::text, '-', ''), 1, 6); end if;
  s := b;
  loop
    begin
      perform mk.slug_check(s, p_id);
      return s;
    exception when others then
      n := n + 1;
      s := left(b, 33) || '-' || substr(md5(p_id::text || n::text), 1, 5);
      if n > 6 then return 'boutique-' || substr(replace(p_id::text, '-', ''), 1, 10); end if;
    end;
  end loop;
end $$;

create or replace function mk.merchants_auto_slug() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.slug is null then new.slug := mk.slug_free(new.name, new.id); end if;
  return new;
end $$;
drop trigger if exists mk_merchants_auto_slug on mk.merchants;
create trigger mk_merchants_auto_slug before insert or update on mk.merchants for each row execute function mk.merchants_auto_slug();

update mk.merchants set slug = mk.slug_free(name, id) where slug is null;

-- La page boutique de l'app renvoie toujours l'adresse du site
create or replace function public.mk_store(p_id uuid)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $$
  select mk.merchant_card(m) || jsonb_build_object('terms', mk.terms_for(m),
    'site_slug', m.slug,
    'products_total', (select count(*) from mk.products p where p.merchant_id = m.id and p.active),
    'products', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.created_at desc, p.id), '[]')
                   from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active order by q.created_at desc, q.id limit 60)))
    from mk.merchants m where m.id = p_id and (mk.merchant_public(m) or m.owner_id = auth.uid() or mk.is_admin())
$$;

create or replace function public.mk_delivery_quote(p_merchant uuid, p_governorate text)
returns numeric language sql stable security definer set search_path = mk, public as $$
  select coalesce((select coalesce((c.prices->>p_governorate)::numeric, (c.prices->>'default')::numeric) from mk.companies c
                    where c.id = m.preferred_company and c.status = 'approved'),
                  ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric, 7)
    from mk.merchants m where m.id = p_merchant and (mk.merchant_public(m) or m.is_demo)
$$;
revoke all on function public.mk_delivery_quote(uuid, text) from public;
grant execute on function public.mk_delivery_quote(uuid, text) to anon, authenticated;
revoke all on function mk.slug_free(text, uuid) from public, anon, authenticated;
