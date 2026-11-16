-- Messagerie : « Vu » (quand l'autre personne a lu la conversation). Peut être relancé.
create or replace function public.conversation_other_read(p_conversation uuid) returns timestamptz
language sql stable security definer set search_path = public as $$
  select max(cr.last_read_at) from conversation_reads cr
   where cr.conversation_id = p_conversation and cr.user_id <> auth.uid() and public.conv_member(p_conversation)
$$;
revoke execute on function public.conversation_other_read(uuid) from public, anon;
grant execute on function public.conversation_other_read(uuid) to authenticated;
