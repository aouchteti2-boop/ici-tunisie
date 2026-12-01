-- 059 : les messages des boutiques se marquent « lus » quand on ouvre la discussion
-- (avant, seules les discussions de devis l'étaient : la pastille Messages restait allumée).
create or replace function public.mark_conversation_read(p_conversation uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.conv_member(p_conversation) then
    insert into conversation_reads (conversation_id, user_id, last_read_at) values (p_conversation, auth.uid(), now())
    on conflict (conversation_id, user_id) do update set last_read_at = now();
    update notifications set is_read = true
     where user_id = auth.uid() and kind = 'message' and not is_read and data->>'conversation_id' = p_conversation::text;
  elsif public.commerce_conversation_member(p_conversation) then
    update notifications set is_read = true
     where user_id = auth.uid() and kind = 'commerce_message' and not is_read and data->>'conversation_id' = p_conversation::text;
  else
    raise exception 'Accès refusé.';
  end if;
end $$;
revoke execute on function public.mark_conversation_read(uuid) from public, anon;
grant execute on function public.mark_conversation_read(uuid) to authenticated;
