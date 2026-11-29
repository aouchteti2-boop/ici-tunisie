-- 050 : chat boutique entre le client et le commerçant (le commerçant ne s'écrit plus à lui-même),
--       messages limités, rappels de réservation (la veille, 2 h avant, 30 min avant).

-- ===== 1. Chat boutique =====
-- Le commerçant qui ouvre le chat d'une commande rejoint la conversation du CLIENT de cette commande.
create or replace function public.open_commerce_conversation(p_commerce uuid, p_order uuid default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); cid uuid; client uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if uid = p_commerce then
    -- Côté commerçant : uniquement à partir d'une commande (on parle au client de la commande)
    if p_order is null then raise exception 'Ouvrez la discussion depuis une commande.'; end if;
    select client_id into client from commerce_orders where id = p_order and commerce_id = uid;
    if client is null then raise exception 'Commande introuvable.'; end if;
  else
    if p_order is not null and not exists (
      select 1 from commerce_orders where id = p_order and client_id = uid and commerce_id = p_commerce
    ) then raise exception 'Commande introuvable.'; end if;
    if not public.pro_is_public_commerce(p_commerce) and p_order is null then
      raise exception 'Boutique indisponible.';
    end if;
    client := uid;
  end if;
  if client = p_commerce then raise exception 'Conversation impossible.'; end if;
  select id into cid from commerce_conversations
   where commerce_id = p_commerce and client_id = client
     and ((p_order is null and order_id is null) or order_id = p_order)
   limit 1;
  if cid is null then
    insert into commerce_conversations (commerce_id, client_id, order_id)
    values (p_commerce, client, p_order) returning id into cid;
  end if;
  return cid;
end $$;
revoke execute on function public.open_commerce_conversation(uuid, uuid) from public, anon;
grant execute on function public.open_commerce_conversation(uuid, uuid) to authenticated;

-- Messages : 1000 caractères max, 20 messages par 10 minutes (anti-spam)
create or replace function public.send_commerce_message(p_conversation uuid, p_body text, p_attachment text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); c commerce_conversations%rowtype; mid uuid; biz text;
begin
  select * into c from commerce_conversations where id = p_conversation;
  if not found or uid is null or (c.commerce_id <> uid and c.client_id <> uid) or c.commerce_id = c.client_id then
    raise exception 'Conversation introuvable.';
  end if;
  if char_length(trim(coalesce(p_body, ''))) = 0 and nullif(trim(coalesce(p_attachment, '')), '') is null then
    raise exception 'Message vide.';
  end if;
  if char_length(coalesce(p_body, '')) > 1000 then
    raise exception 'Message trop long (1000 caractères maximum).';
  end if;
  if (select count(*) from commerce_messages
       where sender_id = uid and created_at > now() - interval '10 minutes') >= 20 then
    raise exception 'Trop de messages d''un coup. Réessayez dans quelques minutes.';
  end if;
  insert into commerce_messages (conversation_id, sender_id, body, attachment_path)
  values (p_conversation, uid, nullif(trim(p_body), ''), nullif(trim(p_attachment), ''))
  returning id into mid;
  update commerce_conversations set last_message_at = now() where id = p_conversation;
  select business_name into biz from professional_profiles where user_id = c.commerce_id;
  perform public.notify(case when uid = c.client_id then c.commerce_id else c.client_id end,
    'commerce_message', jsonb_build_object('conversation_id', p_conversation, 'order_id', c.order_id,
                                           'business', biz, 'from_shop', uid = c.commerce_id,
                                           'preview', left(coalesce(nullif(trim(p_body), ''), '📎'), 80)));
  return mid;
end $$;
revoke execute on function public.send_commerce_message(uuid, text, text) from public, anon;
grant execute on function public.send_commerce_message(uuid, text, text) to authenticated;

-- Les conversations « avec soi-même » créées par l'ancien bug sont supprimées
delete from public.commerce_messages m using public.commerce_conversations c
 where m.conversation_id = c.id and c.commerce_id = c.client_id;
delete from public.commerce_conversations where commerce_id = client_id;

-- ===== 2. Rappels de réservation =====
alter table public.commerce_bookings add column if not exists remind_24h_at timestamptz;
alter table public.commerce_bookings add column if not exists remind_2h_at timestamptz;
alter table public.commerce_bookings add column if not exists remind_30m_at timestamptz;
alter table public.bookings add column if not exists remind_2h_at timestamptz;
alter table public.bookings add column if not exists remind_30m_at timestamptz;

create or replace function public.send_booking_reminders() returns integer
language plpgsql security definer set search_path = public as $$
declare b record; sent integer := 0; step text;
begin
  -- Services (pro) : la veille, 2 h avant, 30 min avant
  for b in
    select id, client_id, professional_id, starts_at, reminder_sent_at, remind_2h_at, remind_30m_at
      from bookings
     where status in ('scheduled', 'pro_on_way')
       and starts_at > now() and starts_at < now() + interval '24 hours 15 minutes'
     for update skip locked
  loop
    step := case
      when b.starts_at <= now() + interval '35 minutes' and b.remind_30m_at is null then '30m'
      when b.starts_at <= now() + interval '2 hours 5 minutes' and b.starts_at > now() + interval '35 minutes'
           and b.remind_2h_at is null then '2h'
      when b.starts_at > now() + interval '20 hours' and b.reminder_sent_at is null then '24h'
    end;
    continue when step is null;
    perform public.notify(b.client_id, 'booking_reminder',
      jsonb_build_object('booking_id', b.id, 'starts_at', b.starts_at, 'step', step));
    perform public.notify(b.professional_id, 'booking_reminder',
      jsonb_build_object('booking_id', b.id, 'starts_at', b.starts_at, 'step', step));
    update bookings set
      reminder_sent_at = case when step = '24h' then now() else reminder_sent_at end,
      remind_2h_at = case when step = '2h' then now() else remind_2h_at end,
      remind_30m_at = case when step = '30m' then now() else remind_30m_at end
     where id = b.id;
    sent := sent + 1;
  end loop;

  -- Réservations en boutique (coiffeur, lavage…) : client prévenu la veille, 2 h et 30 min avant
  for b in
    select cb.id, cb.client_id, cb.commerce_id, cb.starts_at, cb.remind_24h_at, cb.remind_2h_at, cb.remind_30m_at,
           p.business_name, s.title as service
      from commerce_bookings cb
      join professional_profiles p on p.user_id = cb.commerce_id
      left join services s on s.id = cb.service_id
     where cb.status = 'confirmed'
       and cb.starts_at > now() and cb.starts_at < now() + interval '24 hours 15 minutes'
     for update of cb skip locked
  loop
    step := case
      when b.starts_at <= now() + interval '35 minutes' and b.remind_30m_at is null then '30m'
      when b.starts_at <= now() + interval '2 hours 5 minutes' and b.starts_at > now() + interval '35 minutes'
           and b.remind_2h_at is null then '2h'
      when b.starts_at > now() + interval '20 hours' and b.remind_24h_at is null then '24h'
    end;
    continue when step is null;
    perform public.notify(b.client_id, 'cbooking_reminder',
      jsonb_build_object('booking_id', b.id, 'starts_at', b.starts_at, 'step', step,
                         'business', b.business_name, 'service', b.service, 'role', 'client'));
    if step <> '24h' then
      perform public.notify(b.commerce_id, 'cbooking_reminder',
        jsonb_build_object('booking_id', b.id, 'starts_at', b.starts_at, 'step', step,
                           'business', b.business_name, 'service', b.service, 'role', 'commerce'));
    end if;
    update commerce_bookings set
      remind_24h_at = case when step = '24h' then now() else remind_24h_at end,
      remind_2h_at = case when step = '2h' then now() else remind_2h_at end,
      remind_30m_at = case when step = '30m' then now() else remind_30m_at end
     where id = b.id;
    sent := sent + 1;
  end loop;
  return sent;
end $$;
revoke execute on function public.send_booking_reminders() from public, anon, authenticated;

-- Toutes les 10 minutes (avant : toutes les 30 minutes)
do $$ begin
  perform cron.unschedule('houmti-booking-reminders');
exception when others then null; end $$;
select cron.schedule('houmti-booking-reminders', '*/10 * * * *', 'select public.send_booking_reminders()');

-- ===== 3. Supprimer plusieurs notifications d'un coup =====
create or replace function public.delete_notifications(p_ids uuid[]) returns integer
language sql security definer set search_path = public as $$
  with d as (delete from notifications where user_id = auth.uid() and id = any(p_ids) returning 1)
  select count(*)::int from d
$$;
revoke execute on function public.delete_notifications(uuid[]) from public, anon;
grant execute on function public.delete_notifications(uuid[]) to authenticated;
