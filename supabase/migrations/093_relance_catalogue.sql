-- 093 : relancer les boutiques pour qu'elles ajoutent leurs produits (tableau de bord admin → app)

-- Boutiques validées et nombre de produits en ligne (les moins remplies d'abord)
create or replace function public.admin_shop_catalogs()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  return coalesce((select jsonb_agg(x order by x.products, x.business_name) from (
    select pp.user_id as id, pp.business_name, pp.manager_name, coalesce(pp.phone, p.phone) as phone, u.email, pp.slug,
           (select count(*) from commerce_products c where c.commerce_id = pp.user_id and coalesce(c.is_active, true)) as products,
           (select max(n.created_at) from notifications n
             where n.user_id = pp.user_id and n.kind = 'campaign' and n.data->>'action' = 'add_products') as last_nudge,
           u.last_sign_in_at
      from professional_profiles pp
      join profiles p on p.id = pp.user_id
      join auth.users u on u.id = pp.user_id
     where pp.account_kind = 'commerce' and pp.status = 'approved') x), '[]'::jsonb);
end $$;

-- Envoie une notification (push + dans l'app) « Ajoute tes produits » ; une seule par boutique et par 24 h
create or replace function public.admin_nudge_products(p_shops uuid[], p_message text default null)
returns integer language plpgsql security definer set search_path = public as $$
declare a uuid; s record; n integer := 0; msg text := nullif(btrim(coalesce(p_message, '')), '');
begin
  a := public.admin_begin('commerce', true);
  if msg is not null and length(msg) > 300 then raise exception 'Message trop long (300 caractères maximum).'; end if;
  for s in select pp.user_id, pp.business_name from professional_profiles pp
            where pp.user_id = any(coalesce(p_shops, '{}')) and pp.account_kind = 'commerce' and pp.status = 'approved' loop
    if exists (select 1 from notifications x where x.user_id = s.user_id and x.kind = 'campaign'
                and x.data->>'action' = 'add_products' and x.created_at > now() - interval '24 hours') then
      continue;
    end if;
    perform public.notify(s.user_id, 'campaign', jsonb_build_object(
      'action', 'add_products',
      'title', 'Ajoute tes produits',
      'body', coalesce(msg, 'Tes clients te cherchent sur Lena : ajoute tes produits et leurs prix pour recevoir des commandes.')));
    n := n + 1;
  end loop;
  perform public.admin_log(a, 'nudge_products', 'commerce', null, jsonb_build_object('sent', n, 'asked', coalesce(array_length(p_shops, 1), 0)));
  return n;
end $$;

revoke all on function public.admin_shop_catalogs() from public, anon;
revoke all on function public.admin_nudge_products(uuid[], text) from public, anon;
grant execute on function public.admin_shop_catalogs() to authenticated;
grant execute on function public.admin_nudge_products(uuid[], text) to authenticated;
