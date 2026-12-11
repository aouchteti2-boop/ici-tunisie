-- Mode client : un commerçant ou un pro peut aussi acheter, réserver et demander un devis comme un client.
create or replace function public.is_client(uid uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $$
  select exists (select 1 from profiles where id = uid and role in ('client', 'professional') and is_active)
$$;
