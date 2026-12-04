-- 078 : Preuve de remise (photo ou signature) : le fichier doit vraiment exister dans le stockage.
-- Avant, un nom de fichier inventé (« <course>/x.jpg ») permettait de marquer « livré » sans code.
do $$
declare d text;
begin
  d := pg_get_functiondef('public.delivery_advance(uuid, text, text, text)'::regprocedure);
  if position('storage.objects' in d) = 0 then
    d := replace(d,
      $r$if p_proof is not null and split_part(p_proof, '/', 1) <> p_job::text then raise exception 'Photo invalide.'; end if;$r$,
      $r$if p_proof is not null and (split_part(p_proof, '/', 1) <> p_job::text
       or not exists (select 1 from storage.objects so where so.bucket_id = 'delivery-proofs' and so.name = p_proof)) then
    raise exception 'Photo invalide.';
  end if;$r$);
    if position('storage.objects' in d) = 0 then raise exception 'delivery_advance : motif introuvable'; end if;
    execute d;
  end if;
end $$;
