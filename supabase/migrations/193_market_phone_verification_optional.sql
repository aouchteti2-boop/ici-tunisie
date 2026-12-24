-- Vérification du numéro par code SMS coupée pour le moment (demande du propriétaire, 24 décembre 2026).
-- Le client doit toujours indiquer un numéro (le livreur l'appelle) ; le code SMS n'est plus exigé pour commander.
-- Pour la remettre : update mk.settings set value = value || '{"require_phone_verification": true}' where key = 'platform';
update mk.settings set value = value || '{"require_phone_verification": false}'::jsonb where key = 'platform';

do $$
declare d text; old text := 'if a.phone_verified_at is null then raise exception ''Vérifiez votre numéro de téléphone avant de commander.''; end if;';
begin
  d := pg_get_functiondef('public.mk_place_order'::regproc);
  if position(old in d) = 0 then raise exception 'mk_place_order : ligne de vérification introuvable'; end if;
  d := replace(d, old,
    'if a.phone_verified_at is null and coalesce((select (value->>''require_phone_verification'')::boolean from mk.settings where key = ''platform''), true) then raise exception ''Vérifiez votre numéro de téléphone avant de commander.''; end if;
  if coalesce(btrim(a.phone), '''') = '''' then raise exception ''Indiquez votre numéro de téléphone avant de commander.''; end if;');
  execute d;
end $$;
