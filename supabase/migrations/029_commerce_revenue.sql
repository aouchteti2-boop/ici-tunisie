-- Inclure les factures de vente des commerces dans les revenus professionnels.

create or replace function public.my_revenue()
returns table (total numeric, month_total numeric, paid_count integer, pending_amount numeric)
language sql stable security definer set search_path = public as $$
  with revenue as (
    select p.amount, p.paid_at as created_at
      from public.payments p
     where p.kind = 'booking' and p.status = 'paid' and p.payee_id = auth.uid()
    union all
    select i.total as amount, i.created_at
      from public.commerce_invoices i
     where i.commerce_id = auth.uid()
    union all
    select o.total as amount, o.completed_at as created_at
      from public.commerce_orders o
     where o.commerce_id = auth.uid() and o.status = 'completed'
  )
  select coalesce(sum(r.amount), 0),
         coalesce(sum(r.amount) filter (where r.created_at >= date_trunc('month', now())), 0),
         count(*)::integer,
         coalesce((select sum(b.price) from public.bookings b
                    where b.professional_id = auth.uid()
                      and b.status in ('completed', 'payment_pending')), 0)
    from revenue r
$$;

revoke execute on function public.my_revenue() from public, anon;
grant execute on function public.my_revenue() to authenticated;
