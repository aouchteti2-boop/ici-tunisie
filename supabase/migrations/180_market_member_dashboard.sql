-- Équipe : un membre ne voit plus les chiffres de la boutique (ventes, documents, historique de validation).
-- Il garde le nom de la boutique et le nombre de commandes à traiter (rôle commandes ou gérant).
create or replace function public.mk_merchant_dashboard() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant_perm('any'); owner boolean; role text; m mk.merchants;
begin
  if mid is null then
    return jsonb_build_object('merchant', null, 'documents', '[]'::jsonb, 'history', '[]'::jsonb, 'counts', null, 'products', 0);
  end if;
  select * into m from mk.merchants where id = mid;
  owner := m.owner_id = auth.uid();
  if not owner then
    role := (select mm.role from mk.merchant_members mm where mm.merchant_id = mid and mm.user_id = auth.uid() and mm.active);
    return jsonb_build_object(
      'merchant', jsonb_build_object('id', m.id, 'name', m.name, 'status', m.status, 'verification', m.verification, 'mode', 'simple'),
      'documents', '[]'::jsonb, 'history', '[]'::jsonb,
      'counts', case when role in ('manager', 'orders') then
          (select jsonb_build_object('pending', count(*) filter (where status = 'pending_merchant'),
                    'active', count(*) filter (where status in ('accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')))
             from mk.orders where merchant_id = mid)
        else '{}'::jsonb end,
      'products', case when role in ('manager', 'stock') then (select count(*) from mk.products where merchant_id = mid) else 0 end,
      'member_role', role);
  end if;
  return jsonb_build_object(
    'merchant', to_jsonb(m),
    'documents', (select coalesce(jsonb_agg(jsonb_build_object('kind', d.kind, 'at', d.created_at)), '[]') from mk.merchant_documents d where d.merchant_id = mid),
    'history', (select coalesce(jsonb_agg(jsonb_build_object('status', e.status, 'note', e.note, 'at', e.created_at) order by e.created_at desc), '[]')
                  from mk.review_events e where e.target = 'merchant' and e.target_id = mid),
    'counts', (select jsonb_build_object(
        'total', count(*), 'pending', count(*) filter (where status = 'pending_merchant'),
        'accepted', count(*) filter (where status not in ('pending_merchant', 'rejected', 'cancelled')),
        'rejected', count(*) filter (where status = 'rejected'), 'delivered', count(*) filter (where status = 'delivered'),
        'returned', count(*) filter (where status in ('refused', 'failed', 'returning', 'returned')),
        'sales', coalesce(sum(subtotal) filter (where status = 'delivered'), 0),
        'sales_30d', coalesce(sum(subtotal) filter (where status = 'delivered' and created_at > now() - interval '30 days'), 0))
        from mk.orders where merchant_id = mid),
    'products', (select count(*) from mk.products where merchant_id = mid));
end $$;
