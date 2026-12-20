-- LENA (nouvelle app) : plus de limite par gouvernorat. Toute société de livraison approuvée voit et peut prendre
-- tous les colis, partout en Tunisie (les boutiques de test restent avec la société de test).
create or replace function mk.company_eligible(c mk.companies, o mk.orders) returns boolean language sql stable security definer set search_path = mk, public as $$
  select c.status = 'approved'
     and c.is_demo = coalesce((select m.is_demo from mk.merchants m where m.id = o.merchant_id), false)
$$;

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('mk.covered(text)'::regprocedure);
  n := replace(d, 'and (cardinality(c.governorates) = 0 or p_gov = any(c.governorates))', '');
  if n = d then raise exception 'covered: motif introuvable'; end if;
  execute n;

  d := pg_get_functiondef('public.mk_companies_for(uuid)'::regprocedure);
  n := replace(d, 'and (cardinality(c.governorates) = 0 or o.governorate = any(c.governorates))', '');
  if n = d then raise exception 'companies_for: motif introuvable'; end if;
  execute n;

  d := pg_get_functiondef('public.mk_assign_company(uuid, uuid)'::regprocedure);
  n := replace(d, 'if cardinality(c.governorates) > 0 and not (o.governorate = any(c.governorates)) then', 'if false then');
  if n = d then raise exception 'assign_company: motif introuvable'; end if;
  execute n;
end $$;
