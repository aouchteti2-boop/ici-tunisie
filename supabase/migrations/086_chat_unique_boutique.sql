-- 086 : Une seule discussion par client et par boutique (avant : une nouvelle à chaque commande).
--  • Les discussions en double sont FUSIONNÉES : tous les messages vont dans la plus ancienne,
--    les autres sont marquées « merged_into » (rien n'est supprimé : les anciens liens et
--    pièces jointes restent valides et redirigent vers la discussion unique).
--  • La discussion garde la dernière commande comme contexte (affichée sous le nom).

alter table public.commerce_conversations add column if not exists merged_into uuid references public.commerce_conversations(id);
-- L'ancienne unicité (boutique, client, commande) gênerait la fusion : on la retire d'abord
alter table public.commerce_conversations drop constraint if exists commerce_conversations_commerce_id_client_id_order_id_key;

-- 1) Fusion des doublons existants
do $$
declare g record; keep uuid;
begin
  for g in select commerce_id, client_id from commerce_conversations where merged_into is null
            group by 1, 2 having count(*) > 1 loop
    select id into keep from commerce_conversations
     where commerce_id = g.commerce_id and client_id = g.client_id and merged_into is null
     order by created_at, id limit 1;
    update commerce_messages m set conversation_id = keep
      from commerce_conversations c
     where m.conversation_id = c.id and c.commerce_id = g.commerce_id and c.client_id = g.client_id and c.id <> keep;
    update commerce_conversations set
      last_message_at = (select max(m.created_at) from commerce_messages m where m.conversation_id = keep),
      order_id = coalesce((select c.order_id from commerce_conversations c
                            where c.commerce_id = g.commerce_id and c.client_id = g.client_id and c.order_id is not null
                            order by c.created_at desc limit 1), order_id)
     where id = keep;
    update commerce_conversations set merged_into = keep
     where commerce_id = g.commerce_id and client_id = g.client_id and id <> keep;
  end loop;
end $$;

-- 2) Unicité : une discussion active par (boutique, client)
create unique index if not exists commerce_conversations_one_per_pair
  on public.commerce_conversations(commerce_id, client_id) where merged_into is null;

-- 3) Ouvrir : toujours la même discussion ; la commande devient le contexte
create or replace function public.open_commerce_conversation(p_commerce uuid, p_order uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); cid uuid; client uuid;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if uid = p_commerce then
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
   where commerce_id = p_commerce and client_id = client and merged_into is null
   limit 1;
  if cid is null then
    insert into commerce_conversations (commerce_id, client_id, order_id)
    values (p_commerce, client, p_order)
    on conflict (commerce_id, client_id) where merged_into is null do nothing
    returning id into cid;
    if cid is null then
      select id into cid from commerce_conversations
       where commerce_id = p_commerce and client_id = client and merged_into is null limit 1;
    end if;
  elsif p_order is not null then
    update commerce_conversations set order_id = p_order where id = cid and order_id is distinct from p_order;
  end if;
  return cid;
end $$;

-- 4) Une ancienne discussion fusionnée (lien de notification, vieux écran) mène à la discussion unique
create or replace function public.commerce_conversation_target(p_conversation uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select coalesce((select merged_into from commerce_conversations where id = p_conversation), p_conversation)
$$;
revoke all on function public.commerce_conversation_target(uuid) from public, anon;
grant execute on function public.commerce_conversation_target(uuid) to authenticated;

do $$
declare d text;
begin
  d := pg_get_functiondef('public.my_commerce_messages(uuid)'::regprocedure);
  if position('commerce_conversation_target' in d) = 0 then
    d := regexp_replace(d, 'begin(\s+)if uid is null or not public\.commerce_conversation_member\(p_conversation\)',
      'begin\1p_conversation := public.commerce_conversation_target(p_conversation);\1if uid is null or not public.commerce_conversation_member(p_conversation)');
    if position('commerce_conversation_target' in d) = 0 then raise exception 'my_commerce_messages : motif introuvable'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('public.send_commerce_message(uuid, text, text)'::regprocedure);
  if position('commerce_conversation_target' in d) = 0 then
    d := replace(d, $r$begin
  select * into c from commerce_conversations where id = p_conversation;$r$, $r$begin
  if p_attachment is null or p_attachment = '' then p_conversation := public.commerce_conversation_target(p_conversation); end if;
  select * into c from commerce_conversations where id = p_conversation;$r$);
    if position('commerce_conversation_target' in d) = 0 then raise exception 'send_commerce_message : motif introuvable'; end if;
    execute d;
  end if;
  -- La liste des discussions ne montre plus les anciennes fusionnées
  d := pg_get_functiondef('public.my_all_conversations()'::regprocedure);
  if position('merged_into' in d) = 0 then
    d := replace(d, $r$where (c.client_id = auth.uid() or c.commerce_id = auth.uid()) and c.client_id <> c.commerce_id$r$,
                    $r$where (c.client_id = auth.uid() or c.commerce_id = auth.uid()) and c.client_id <> c.commerce_id and c.merged_into is null$r$);
    if position('merged_into' in d) = 0 then raise exception 'my_all_conversations : motif introuvable'; end if;
    execute d;
  end if;
end $$;
