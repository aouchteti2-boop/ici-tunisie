-- Couverture de livraison : le client est prévenu avant de commander, l'admin est alerté.
create or replace function mk.covered(p_gov text) returns boolean language sql stable security definer set search_path = mk, public as $$
  select exists (select 1 from mk.companies c where c.status = 'approved'
                 and (cardinality(c.governorates) = 0 or p_gov = any(c.governorates)))
$$;
revoke all on function mk.covered(text) from public, anon, authenticated;

create or replace function public.mk_delivery_covered(p_gov text) returns boolean language sql stable security definer set search_path = mk, public as $$
  select mk.covered(p_gov)
$$;
grant execute on function public.mk_delivery_covered(text) to anon, authenticated;

-- Gouvernorats sans aucune société (pour l'admin)
create or replace function public.mk_admin_uncovered(p_govs text[]) returns text[] language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(array_agg(g order by g), '{}') from unnest(p_govs) g where not mk.covered(g));
end $$;
grant execute on function public.mk_admin_uncovered(text[]) to authenticated;

-- Commande passée dans une zone sans société : alerte admin
create or replace function mk.trg_order_coverage() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.covered(new.governorate) then
    perform mk.notify_admins('no_coverage', jsonb_build_object('order_id', new.id, 'number', new.number, 'governorate', new.governorate));
  end if;
  return new;
exception when others then
  return new;
end $$;
drop trigger if exists mk_order_coverage on mk.orders;
create trigger mk_order_coverage after insert on mk.orders for each row execute function mk.trg_order_coverage();
