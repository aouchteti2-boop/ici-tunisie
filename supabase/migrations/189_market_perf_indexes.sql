-- Performance : listes de produits d'une boutique (site, app, Studio) triées par date, seulement les produits en ligne.
create index if not exists mk_products_merchant_active on mk.products (merchant_id, created_at desc) where active;
