-- Correctif : relation directe adresses -> gouvernorats (nécessaire pour afficher le nom du gouvernorat).
-- Peut être exécuté plusieurs fois sans erreur.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'addresses_governorate_id_fkey') then
    alter table public.addresses
      add constraint addresses_governorate_id_fkey
      foreign key (governorate_id) references public.governorates(id);
  end if;
end $$;

notify pgrst, 'reload schema';
