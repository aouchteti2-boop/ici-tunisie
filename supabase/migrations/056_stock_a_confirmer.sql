-- 056 : le commerçant peut mettre un produit « À confirmer » (état unknown).
create or replace function public.set_product_availability(p_product uuid, p_state text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_state not in ('available', 'limited', 'out', 'unknown') then raise exception 'État inconnu.'; end if;
  update commerce_products set availability = p_state, updated_at = now()
   where id = p_product and commerce_id = auth.uid();
  if not found then raise exception 'Produit introuvable.'; end if;
end $$;
