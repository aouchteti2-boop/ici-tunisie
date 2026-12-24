-- Boutiques à l'adresse nom.lena.tn : noms réservés en plus (sous-domaines de LENA)
create or replace function mk.slug_check(s text, p_merchant uuid) returns void language plpgsql stable security definer set search_path = mk, public as $$
begin
  if s !~ '^[a-z0-9]([a-z0-9-]{1,38})[a-z0-9]$' then
    raise exception 'Nom du site invalide : 3 à 40 caractères, lettres sans accents, chiffres et tirets.';
  end if;
  if s = any (array['admin', 'api', 'lena', 'app', 'www', 'b', 'p', 's', 'o', 'shop', 'store', 'help', 'aide', 'support', 'login', 'test', 'exemple', 'thumbs', 'demo', 'sitemap', 'preview', 'studio', 'editeur', 'editor',
                    'site', 'sites', 'mail', 'email', 'smtp', 'ftp', 'cdn', 'static', 'assets', 'img', 'decouvrir', 'blog', 'dev', 'staging', 'status', 'docs', 'pay', 'paiement', 'livraison']) then
    raise exception 'Ce nom est réservé, choisissez-en un autre.';
  end if;
  if exists (select 1 from mk.merchants x where lower(x.slug) = s and x.id <> p_merchant) then
    raise exception 'Ce nom est déjà pris, choisissez-en un autre.';
  end if;
end $$;
