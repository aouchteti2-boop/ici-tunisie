-- 159 · Conseiller Supabase : fixer le search_path des fonctions mk ajoutées en 156 et 158
alter function mk.comp_label(text, numeric) set search_path = mk, public;
alter function mk.social_key(text, text) set search_path = mk, public;
alter function mk.merchant_social_keys(mk.merchants) set search_path = mk, public;
