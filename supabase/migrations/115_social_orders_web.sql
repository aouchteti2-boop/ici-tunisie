-- 115 : « Acheter depuis un post » accepte aussi les pages produit des sites web (réseau « web »).
alter table public.social_orders drop constraint if exists social_orders_network_check;
alter table public.social_orders add constraint social_orders_network_check check (network in ('instagram', 'facebook', 'tiktok', 'web'));

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'social_order_create';
  if d is null or position('Seuls Instagram, Facebook et TikTok' in d) = 0 then raise exception 'social_order_create : motif introuvable'; end if;
  d := replace(d, $q$if p_network not in ('instagram', 'facebook', 'tiktok') then raise exception 'Seuls Instagram, Facebook et TikTok sont acceptés.'; end if;$q$,
                  $q$if p_network not in ('instagram', 'facebook', 'tiktok', 'web') then raise exception 'Lien non accepté.'; end if;$q$);
  d := replace(d, $q$if p_post_url !~* '^https://([a-z0-9-]+\.)*(instagram\.com|facebook\.com|fb\.watch|fb\.me|tiktok\.com)/' then$q$,
                  $q$if p_post_url !~* '^https://[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}(/|$)' or (p_network <> 'web' and p_post_url !~* '^https://([a-z0-9-]+\.)*(instagram\.com|facebook\.com|fb\.watch|fb\.me|tiktok\.com)/') then$q$);
  if position($q$'tiktok', 'web')$q$ in d) = 0 or position('(p_network <> ''web''' in d) = 0 then raise exception 'social_order_create : remplacement incomplet'; end if;
  execute d;
end $$;
