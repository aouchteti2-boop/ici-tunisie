-- 199 : commande sans compte (invité) et commande envoyée sur WhatsApp
-- Invité = session anonyme Supabase : nom, numéro et adresse comme d'habitude, sans e-mail ni mot de passe.
-- Le commerçant voit « Sans compte : appelez le client avant d'envoyer » et confirme par téléphone.
alter table mk.orders add column if not exists guest boolean not null default false;
alter table mk.orders add column if not exists channel text not null default 'site' check (channel in ('site', 'app', 'whatsapp', 'post', 'api'));

create or replace function mk.order_guest_flag() returns trigger language plpgsql security definer set search_path = mk, public, auth as $$
begin
  new.guest := coalesce((select u.is_anonymous from auth.users u where u.id = new.client_id), false);
  return new;
end $$;
drop trigger if exists mk_order_guest_flag on mk.orders;
create trigger mk_order_guest_flag before insert on mk.orders for each row execute function mk.order_guest_flag();
revoke execute on function mk.order_guest_flag() from public, anon, authenticated;

-- Le client indique que sa commande part aussi sur WhatsApp (dans les 15 minutes, sa propre commande)
create or replace function public.mk_order_set_channel(p_id uuid, p_channel text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if p_channel not in ('whatsapp') then raise exception 'Canal invalide.'; end if;
  update mk.orders set channel = p_channel, updated_at = now()
   where id = p_id and client_id = auth.uid() and created_at > now() - interval '15 minutes';
  if not found then raise exception 'Commande introuvable.'; end if;
end $$;
revoke execute on function public.mk_order_set_channel(uuid, text) from public, anon;
grant execute on function public.mk_order_set_channel(uuid, text) to authenticated;
