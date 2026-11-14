-- M07 : messagerie (temps réel) et notifications dans l'application.
-- À exécuter dans Supabase > SQL Editor (après 001 à 010). Peut être exécuté plusieurs fois.

create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.requests(id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  professional_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  last_message_at timestamptz,
  created_at timestamptz not null default now(),
  unique (request_id, professional_id)
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text check (body is null or char_length(body) <= 2000),
  attachment_path text,
  created_at timestamptz not null default now(),
  check (coalesce(trim(body), '') <> '' or attachment_path is not null)
);
create index if not exists messages_conv_idx on public.messages (conversation_id, created_at);

create table if not exists public.conversation_reads (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  last_read_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null,
  data jsonb not null default '{}'::jsonb,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists notifications_user_idx on public.notifications (user_id, created_at desc);

create or replace function public.conv_member(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from conversations where id = cid and (client_id = auth.uid() or professional_id = auth.uid()))
$$;

create or replace function public.chat_path_ok(p text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare cid uuid;
begin
  begin
    cid := ((storage.foldername(p))[1])::uuid;
  exception when others then
    return false;
  end;
  return exists (select 1 from conversations c where c.id = cid and (c.client_id = auth.uid() or c.professional_id = auth.uid()));
end $$;

alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.conversation_reads enable row level security;
alter table public.notifications enable row level security;

drop policy if exists "conversations: lecture par les participants" on public.conversations;
create policy "conversations: lecture par les participants" on public.conversations
  for select to authenticated using (client_id = auth.uid() or professional_id = auth.uid());
drop policy if exists "messages: lecture par les participants" on public.messages;
create policy "messages: lecture par les participants" on public.messages
  for select to authenticated using (public.conv_member(conversation_id));
drop policy if exists "lectures: lecture par le propriétaire" on public.conversation_reads;
create policy "lectures: lecture par le propriétaire" on public.conversation_reads
  for select to authenticated using (user_id = auth.uid());
drop policy if exists "notifications: lecture par le propriétaire" on public.notifications;
create policy "notifications: lecture par le propriétaire" on public.notifications
  for select to authenticated using (user_id = auth.uid());

-- Photos des conversations : stockage PRIVÉ (5 Mo, JPG / PNG / WEBP), accessible aux deux participants
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-files', 'chat-files', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
drop policy if exists "photos chat: envoi par un participant" on storage.objects;
create policy "photos chat: envoi par un participant" on storage.objects
  for insert to authenticated with check (bucket_id = 'chat-files' and public.chat_path_ok(name));
drop policy if exists "photos chat: lecture par un participant" on storage.objects;
create policy "photos chat: lecture par un participant" on storage.objects
  for select to authenticated using (bucket_id = 'chat-files' and public.chat_path_ok(name));

-- Notification (fonction interne)
create or replace function public.notify(p_user uuid, p_kind text, p_data jsonb) returns void
language sql security definer set search_path = public as $$
  insert into notifications (user_id, kind, data) values (p_user, p_kind, coalesce(p_data, '{}'::jsonb))
$$;
revoke execute on function public.notify(uuid, text, jsonb) from public, anon, authenticated;

-- Notifications automatiques (créées par le serveur)
create or replace function public.trg_notify_assignment() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.notify(new.professional_id, 'request_received', jsonb_build_object('request_id', new.request_id));
  return new;
end $$;
drop trigger if exists trg_notify_assignment on public.request_assignments;
create trigger trg_notify_assignment after insert on public.request_assignments
  for each row execute function public.trg_notify_assignment();

create or replace function public.trg_notify_offer() returns trigger
language plpgsql security definer set search_path = public as $$
declare cid uuid;
begin
  if tg_op = 'INSERT' then
    select client_id into cid from requests where id = new.request_id;
    perform public.notify(cid, 'offer_received', jsonb_build_object('request_id', new.request_id, 'offer_id', new.id));
  elsif new.status is distinct from old.status and new.status in ('accepted', 'declined') then
    perform public.notify(new.professional_id, 'offer_' || new.status, jsonb_build_object('request_id', new.request_id, 'offer_id', new.id));
  end if;
  return new;
end $$;
drop trigger if exists trg_notify_offer on public.offers;
create trigger trg_notify_offer after insert or update on public.offers
  for each row execute function public.trg_notify_offer();

create or replace function public.trg_notify_request() returns trigger
language plpgsql security definer set search_path = public as $$
declare a record;
begin
  if new.status = 'cancelled' and old.status is distinct from 'cancelled' then
    for a in select professional_id from request_assignments where request_id = new.id and status <> 'declined' loop
      perform public.notify(a.professional_id, 'request_cancelled', jsonb_build_object('request_id', new.id));
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists trg_notify_request on public.requests;
create trigger trg_notify_request after update on public.requests
  for each row execute function public.trg_notify_request();

create or replace function public.trg_notify_booking() returns trigger
language plpgsql security definer set search_path = public as $$
declare target uuid;
begin
  if tg_op = 'INSERT' then
    perform public.notify(new.professional_id, 'booking_created', jsonb_build_object('booking_id', new.id, 'request_id', new.request_id));
  elsif new.status is distinct from old.status then
    target := case when auth.uid() = new.client_id then new.professional_id else new.client_id end;
    perform public.notify(target, 'booking_status', jsonb_build_object('booking_id', new.id, 'status', new.status));
  end if;
  return new;
end $$;
drop trigger if exists trg_notify_booking on public.bookings;
create trigger trg_notify_booking after insert or update on public.bookings
  for each row execute function public.trg_notify_booking();

-- Ouvrir (ou retrouver) la conversation entre le client d'une demande et un professionnel destinataire
create or replace function public.open_conversation(p_request_id uuid, p_professional_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  r requests%rowtype;
  a request_assignments%rowtype;
  cid uuid;
begin
  select * into r from requests where id = p_request_id;
  if not found then raise exception 'Demande introuvable.'; end if;
  if not (r.client_id = uid or p_professional_id = uid) then raise exception 'Accès refusé.'; end if;
  select * into a from request_assignments where request_id = p_request_id and professional_id = p_professional_id;
  if not found then raise exception 'Accès refusé.'; end if;
  select id into cid from conversations where request_id = p_request_id and professional_id = p_professional_id;
  if cid is null then
    if a.status not in ('pending', 'offered', 'accepted') then raise exception 'Cette demande est clôturée.'; end if;
    insert into conversations (request_id, client_id, professional_id)
    values (p_request_id, r.client_id, p_professional_id) returning id into cid;
  end if;
  return cid;
end $$;

-- Envoyer un message (texte et/ou photo)
create or replace function public.send_message(p_conversation uuid, p_body text, p_attachment text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  c conversations%rowtype;
  st text;
  mid uuid;
  other uuid;
begin
  select * into c from conversations where id = p_conversation;
  if not found or not (c.client_id = uid or c.professional_id = uid) then raise exception 'Accès refusé.'; end if;
  select status into st from request_assignments where request_id = c.request_id and professional_id = c.professional_id;
  if st is null or st not in ('pending', 'offered', 'accepted') then raise exception 'Cette conversation est fermée.'; end if;
  if coalesce(trim(p_body), '') = '' and p_attachment is null then raise exception 'Message vide.'; end if;
  if p_attachment is not null and p_attachment not like p_conversation::text || '/%' then raise exception 'Fichier invalide.'; end if;
  if (select count(*) from messages where sender_id = uid and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'Trop de messages. Patientez un instant.';
  end if;
  insert into messages (conversation_id, sender_id, body, attachment_path)
  values (p_conversation, uid, nullif(trim(p_body), ''), p_attachment) returning id into mid;
  update conversations set last_message_at = now() where id = p_conversation;
  insert into conversation_reads (conversation_id, user_id, last_read_at) values (p_conversation, uid, now())
  on conflict (conversation_id, user_id) do update set last_read_at = now();
  other := case when uid = c.client_id then c.professional_id else c.client_id end;
  if not exists (select 1 from notifications where user_id = other and kind = 'message' and not is_read
                  and data->>'conversation_id' = p_conversation::text) then
    perform public.notify(other, 'message', jsonb_build_object('conversation_id', p_conversation));
  end if;
  return mid;
end $$;

create or replace function public.mark_conversation_read(p_conversation uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.conv_member(p_conversation) then raise exception 'Accès refusé.'; end if;
  insert into conversation_reads (conversation_id, user_id, last_read_at) values (p_conversation, auth.uid(), now())
  on conflict (conversation_id, user_id) do update set last_read_at = now();
  update notifications set is_read = true
   where user_id = auth.uid() and kind = 'message' and data->>'conversation_id' = p_conversation::text;
end $$;

create or replace function public.mark_notifications_read(p_ids uuid[] default null) returns void
language sql security definer set search_path = public as $$
  update notifications set is_read = true where user_id = auth.uid() and (p_ids is null or id = any(p_ids))
$$;

create or replace function public.my_conversations() returns table (
  id uuid, request_id uuid, request_number text, other_name text,
  last_body text, last_photo boolean, last_at timestamptz, unread integer, closed boolean
)
language sql stable security definer set search_path = public as $$
  select c.id, c.request_id, r.number,
         case when c.client_id = auth.uid() then coalesce(p.business_name, '') else coalesce(cp.first_name, '') end,
         coalesce((select m.body from messages m where m.conversation_id = c.id order by m.created_at desc limit 1), ''),
         coalesce((select m.attachment_path is not null from messages m where m.conversation_id = c.id order by m.created_at desc limit 1), false),
         coalesce(c.last_message_at, c.created_at),
         (select count(*)::integer from messages m
           where m.conversation_id = c.id and m.sender_id <> auth.uid()
             and m.created_at > coalesce((select cr.last_read_at from conversation_reads cr
                                           where cr.conversation_id = c.id and cr.user_id = auth.uid()), 'epoch'::timestamptz)),
         coalesce((select a.status not in ('pending', 'offered', 'accepted') from request_assignments a
                    where a.request_id = c.request_id and a.professional_id = c.professional_id), true)
    from conversations c
    join requests r on r.id = c.request_id
    join professional_profiles p on p.user_id = c.professional_id
    join profiles cp on cp.id = c.client_id
   where c.client_id = auth.uid() or c.professional_id = auth.uid()
   order by coalesce(c.last_message_at, c.created_at) desc
$$;

-- Temps réel
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
end $$;

revoke execute on function public.open_conversation(uuid, uuid) from public, anon;
revoke execute on function public.send_message(uuid, text, text) from public, anon;
revoke execute on function public.mark_conversation_read(uuid) from public, anon;
revoke execute on function public.mark_notifications_read(uuid[]) from public, anon;
revoke execute on function public.my_conversations() from public, anon;
grant execute on function public.open_conversation(uuid, uuid) to authenticated;
grant execute on function public.send_message(uuid, text, text) to authenticated;
grant execute on function public.mark_conversation_read(uuid) to authenticated;
grant execute on function public.mark_notifications_read(uuid[]) to authenticated;
grant execute on function public.my_conversations() to authenticated;
