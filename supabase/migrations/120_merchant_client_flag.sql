-- Commerçant : juste « fiable / attention / bloqué » pour un client qui lui a commandé (boutique ou offre flash)
create or replace function public.merchant_client_flag(p_phone text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p text := public.phone8(p_phone); uid uuid := auth.uid();
begin
  if uid is null or p is null then return null; end if;
  if not coalesce((public.protection_settings()->>'visible')::boolean, false) then return null; end if;
  if not exists (select 1 from commerce_orders where commerce_id = uid and public.phone8(customer_phone) = p)
     and not exists (select 1 from return_offer_orders where commerce_id = uid and public.phone8(customer_phone) = p) then
    return null;
  end if;
  return jsonb_build_object('refused', (select count(*) from client_refusals where phone8 = p and qualifying),
    'limit', (public.protection_settings()->>'limit')::int, 'blocked', public.phone_is_blocked(p));
end $$;
revoke all on function public.merchant_client_flag(text) from public, anon;
grant execute on function public.merchant_client_flag(text) to authenticated;
