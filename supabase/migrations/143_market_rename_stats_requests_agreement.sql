-- LENA (nouvelle app) : la fonction de stats 30 jours s'appelle mk_merchant_health (mk_merchant_stats existait déjà),
-- et « mes commandes depuis un lien » renvoie l'accord de vente gardé.
-- (Déjà renommée dans 140 pour une base neuve ; ce fichier sert la base où 140 a créé l'ancien nom.)
do $$ begin
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'mk_merchant_stats' and p.pronargs = 1) then
    alter function public.mk_merchant_stats(integer) rename to mk_merchant_health;
  end if;
end $$;

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_my_requests()'::regprocedure);
  if d like '%''agreement'', r.agreement%' then return; end if;
  n := replace(d, '''updated_at'', r.updated_at)', '''updated_at'', r.updated_at, ''agreement'', r.agreement)');
  if n = d then raise exception 'my_requests: motif introuvable'; end if;
  execute n;
end $$;
