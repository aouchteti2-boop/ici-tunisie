-- Nouvelle app LENA — finitions : notifications séparées de Lena, lecture, ventes flash rendues si commande annulée.

-- Les notifications mk_… restent dans la nouvelle app (pas de push vers l'app Lena)
create or replace function public.trg_send_push() returns trigger
language plpgsql security definer set search_path = public as $$
declare c push_config%rowtype; h jsonb;
begin
  if new.kind like 'mk\_%' then return new; end if;
  select * into c from push_config where id = 1;
  if c.function_url is null or c.secret is null then return new; end if;
  if not exists (select 1 from device_tokens where user_id = new.user_id) then return new; end if;
  h := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret);
  if c.auth_key is not null and c.auth_key like 'eyJ%' then
    h := h || jsonb_build_object('Authorization', 'Bearer ' || c.auth_key, 'apikey', c.auth_key);
  end if;
  perform net.http_post(
    url := c.function_url,
    body := jsonb_build_object('notification_id', new.id),
    headers := h,
    timeout_milliseconds := 5000
  );
  return new;
exception when others then
  return new;
end $$;

create or replace function public.mk_notifications_read() returns void language sql security definer set search_path = public as $$
  update public.notifications set is_read = true where user_id = auth.uid() and kind like 'mk\_%' and not is_read
$$;
grant execute on function public.mk_notifications_read() to authenticated;

-- Commande refusée ou annulée avant l'envoi : les pièces flash redeviennent disponibles
create or replace function mk.orders_release_flash() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare it jsonb; f uuid;
begin
  if new.status in ('rejected', 'cancelled') and old.status in ('pending_merchant', 'accepted', 'awaiting_assignment') then
    for it in select * from jsonb_array_elements(new.items) loop
      select fo.id into f from mk.flash_offers fo join mk.products p on p.id = fo.product_id
       where fo.product_id = (it->>'product_id')::uuid and fo.flash_price = (it->>'unit_price')::numeric and fo.created_at <= new.created_at
       order by fo.created_at desc limit 1;
      if f is not null then update mk.flash_offers set sold = greatest(0, sold - (it->>'qty')::int) where id = f; end if;
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_release_flash on mk.orders;
create trigger mk_orders_release_flash after update of status on mk.orders for each row execute function mk.orders_release_flash();
