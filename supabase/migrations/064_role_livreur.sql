-- 064 — Nouveau rôle « livreur » (driver). Seul dans sa migration : une nouvelle valeur d'enum
-- ne peut pas être utilisée dans la même transaction que celle qui la crée.
alter type public.user_role add value if not exists 'driver';
