-- 197 : réseaux sociaux du commerçant (Instagram, Facebook, TikTok, site web)
-- Le commerçant peut écrire @nom ou coller le lien : on enregistre toujours un lien propre.
create or replace function mk.socials_clean(p jsonb) returns jsonb
language plpgsql immutable set search_path = pg_catalog, pg_temp as $$
declare out jsonb := '{}'; k text; v text; h text;
begin
  if p is null then return null; end if;
  if jsonb_typeof(p) <> 'object' then return '{}'; end if;
  foreach k in array array['instagram','facebook','tiktok','website'] loop
    v := btrim(coalesce(p->>k, ''));
    continue when v = '';
    if length(v) > 200 then raise exception 'Lien trop long (%).', k; end if;
    if k = 'website' then
      if v !~* '^https?://' then v := 'https://' || v; end if;
      if v !~* '^https?://[a-z0-9.-]+\.[a-z]{2,}(/\S*)?$' then raise exception 'Adresse du site invalide.'; end if;
      out := out || jsonb_build_object(k, v); continue;
    end if;
    -- lien complet du bon réseau, ou simple nom (@nom)
    h := null;
    if v ~* '^(https?://)?([a-z]+\.)?(instagram\.com|instagr\.am)/' and k = 'instagram' then
      h := substring(v from '(?i)(?:instagram\.com|instagr\.am)/([A-Za-z0-9._]+)');
    elsif v ~* '^(https?://)?([a-z]+\.)?(facebook\.com|fb\.com)/' and k = 'facebook' then
      if v ~* 'profile\.php\?id=[0-9]+' then
        out := out || jsonb_build_object(k, 'https://www.facebook.com/profile.php?id=' || substring(v from '(?i)id=([0-9]+)')); continue;
      end if;
      h := substring(v from '(?i)(?:facebook\.com|fb\.com)/([A-Za-z0-9._-]+)');
    elsif v ~* '^(https?://)?([a-z]+\.)?tiktok\.com/@' and k = 'tiktok' then
      h := substring(v from '(?i)tiktok\.com/@([A-Za-z0-9._]+)');
    elsif v !~ '[/:]' then
      h := ltrim(v, '@');
    end if;
    if h is null or h !~ '^[A-Za-z0-9._-]{1,60}$' then
      raise exception 'Lien % invalide : écrivez @votre_nom ou collez le lien de votre page.', initcap(k);
    end if;
    out := out || jsonb_build_object(k, case k
      when 'instagram' then 'https://www.instagram.com/' || h || '/'
      when 'facebook' then 'https://www.facebook.com/' || h
      else 'https://www.tiktok.com/@' || h end);
  end loop;
  return out;
end $$;

-- Lire (p_socials vide) ou enregistrer les réseaux de ma boutique
create or replace function public.mk_merchant_socials(p_socials jsonb default null) returns jsonb
language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); r jsonb;
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  if p_socials is not null then
    update mk.merchants set socials = mk.socials_clean(p_socials), updated_at = now() where id = mid;
  end if;
  select coalesce(socials, '{}') into r from mk.merchants where id = mid;
  return r;
end $$;
revoke execute on function public.mk_merchant_socials(jsonb) from public, anon;
grant execute on function public.mk_merchant_socials(jsonb) to authenticated;

-- L'ancien écran Réglages passe aussi par le nettoyage
do $p$ declare d text; begin
  d := pg_get_functiondef('public.mk_merchant_update(text,text,text,jsonb,jsonb,uuid)'::regprocedure);
  if position('mk.socials_clean' in d) = 0 then
    d := replace(d, 'socials = coalesce(p_socials, socials)', 'socials = coalesce(mk.socials_clean(p_socials), socials)');
    if position('mk.socials_clean' in d) = 0 then raise exception 'patch mk_merchant_update impossible'; end if;
    execute d;
  end if;
end $p$;
