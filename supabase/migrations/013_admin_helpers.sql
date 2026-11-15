-- Aides pour l'administration (à lancer depuis Supabase > SQL Editor). Non appelables depuis l'application.
-- En attendant l'interface d'administration web (M11).

create or replace function public.admin_pending_subscriptions() returns table (
  numero text, professionnel text, formule text, prix numeric, demande_le timestamptz
)
language sql security definer set search_path = public as $$
  select s.number, p.business_name, coalesce(pl.name_fr, s.plan_code), s.price, s.created_at
    from subscriptions s
    join professional_profiles p on p.user_id = s.professional_id
    left join subscription_plans pl on pl.code = s.plan_code
   where s.status = 'pending_payment'
   order by s.created_at
$$;

create or replace function public.admin_confirm_subscription(p_number text, p_method text default 'cash') returns text
language plpgsql security definer set search_path = public as $$
begin
  if p_method not in ('cash', 'transfer', 'd17') then return 'Méthode invalide (cash, transfer ou d17).'; end if;
  update subscriptions set status = 'active', payment_method = p_method
   where number = p_number and status = 'pending_payment';
  if not found then return 'Introuvable ou déjà traité : ' || p_number; end if;
  return 'Abonnement activé : ' || p_number;
end $$;

revoke execute on function public.admin_pending_subscriptions() from public, anon, authenticated;
revoke execute on function public.admin_confirm_subscription(text, text) from public, anon, authenticated;
