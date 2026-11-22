-- 035 — Sécurité : activer la RLS sur les 17 tables créées par 031 et 032 qui n'en avaient pas.
-- Sans RLS, n'importe qui ayant la clé anon (présente dans l'app) peut lire / modifier ces tables.
-- Aucune politique n'est ajoutée (sauf lecture des formules actives) : l'accès client est refusé,
-- les fonctions SECURITY DEFINER existantes continuent de fonctionner normalement.
-- Peut être relancé sans risque.
do $$
declare t text;
begin
  foreach t in array array[
    'commerce_branch_stock','commerce_branches','commerce_driver_assignments','commerce_drivers',
    'commerce_employee_permissions','commerce_employees','commerce_fiscal_settings',
    'commerce_inventory_movements','commerce_marketing_campaigns','commerce_pickup_slots',
    'commerce_pos_sales','commerce_pos_sessions','commerce_qr_codes',
    'commerce_subscription_plans','commerce_subscriptions',
    'security_account_flags','security_login_events']
  loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('revoke all on public.%I from anon', t);
    end if;
  end loop;
end $$;

-- Les formules Starter / Pro / Premium actives restent visibles (affichage des prix).
drop policy if exists "formules: lecture" on public.commerce_subscription_plans;
create policy "formules: lecture" on public.commerce_subscription_plans
  for select to authenticated using (is_active);
grant select on public.commerce_subscription_plans to authenticated;
