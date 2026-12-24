"""Pages des sites commerçants lisibles par Google et par les aperçus de partage.
Pour chaque site public : /b/<nom>/index.html et /b/<nom>/p/<id>/index.html avec titre, description, photo,
données structurées (schema.org) et la liste des produits en HTML ; le script du site remplace ensuite ce contenu.
Écrit aussi /b/sitemap.xml. Usage : site_pages.py <dossier build/web>"""
import html, json, os, sys, urllib.request

out = sys.argv[1]
url, key = os.environ.get('SUPABASE_URL', '').rstrip('/'), os.environ.get('SUPABASE_ANON_KEY', '')
SITE = os.environ.get('SITE_URL', 'https://houmti-d71f3--market-dwb4h8g2.web.app').rstrip('/')
# Adresse publique des boutiques : nom.lena.tn quand SHOP_DOMAIN=lena.tn, sinon <SITE>/b/nom
SHOP_DOMAIN = os.environ.get('SHOP_DOMAIN', '').strip().lower()
if not url or not key:
    sys.exit('pas de clés Supabase : pages des sites non générées')
req = urllib.request.Request(f'{url}/rest/v1/rpc/mk_sites_index', data=b'{}', method='POST',
                             headers={'apikey': key, 'Authorization': f'Bearer {key}', 'Content-Type': 'application/json'})
try:
    sites = json.load(urllib.request.urlopen(req, timeout=30)) or []
except Exception as e:  # pas bloquant : le site marche aussi sans ces pages
    print('pages des sites ignorées :', e)
    sys.exit(0)

template = open(os.path.join(out, 'b', 'index.html'), encoding='utf-8').read()
e = lambda s: html.escape(str(s or ''), quote=True)


def img(path):
    return f'{url}/storage/v1/object/public/mk-public/{path}' if path else f'{SITE}/icons/Icon-512.png'


def money(v):
    return f"{float(v or 0):g}".replace('.', ',') + ' DT'


def page(title, desc, image, canonical, body, ld):
    ld_json = json.dumps(ld, ensure_ascii=False).replace('<', '\\u003c')
    head = (f'<title>{e(title)}</title>\n<meta name="description" content="{e(desc)}">\n'
            f'<link rel="canonical" href="{e(canonical)}">\n'
            f'<meta property="og:type" content="website"><meta property="og:site_name" content="LENA">'
            f'<meta property="og:title" content="{e(title)}"><meta property="og:description" content="{e(desc)}">'
            f'<meta property="og:image" content="{e(image)}"><meta property="og:url" content="{e(canonical)}">'
            f'<meta name="twitter:card" content="summary_large_image">\n'
            f'<script type="application/ld+json">{ld_json}</script>\n')
    h = template.replace('<title>Boutique sur LENA</title>', '')
    h = h.replace('<meta name="description" content="Boutique vérifiée sur LENA : paiement à la livraison et achat protégé.">', head)
    return h.replace('<div id="app"><div class="boot"><div class="spin"></div></div></div>', f'<div id="app">{body}</div>')


urls = []
for s in sites:
    slug = s.get('slug')
    if not slug:
        continue
    base = f'https://{slug}.{SHOP_DOMAIN}' if SHOP_DOMAIN else f'{SITE}/b/{slug}'
    prods = s.get('products') or []
    name, desc = s.get('name') or slug, (s.get('description') or f"Boutique {s.get('name')} sur LENA : paiement à la livraison et achat protégé.")
    items = ''.join(f'<li><a href="/b/{e(slug)}/p/{e(p["id"])}">{e(p.get("name"))}</a> — {e(money(p.get("price")))}</li>' for p in prods)
    body = (f'<main style="font-family:sans-serif;max-width:900px;margin:0 auto;padding:16px"><h1>{e(name)}</h1><p>{e(desc)}</p>'
            f'<h2>Produits</h2><ul>{items}</ul><p>Paiement à la livraison · vendeur vérifié par LENA</p></main>')
    ld = {'@context': 'https://schema.org', '@type': 'Store', 'name': name, 'description': desc, 'url': base, 'image': img(s.get('cover') or s.get('logo')),
          'address': {'@type': 'PostalAddress', 'addressRegion': s.get('governorate') or '', 'addressCountry': 'TN'},
          'makesOffer': [{'@type': 'Offer', 'price': p.get('price'), 'priceCurrency': 'TND',
                          'itemOffered': {'@type': 'Product', 'name': p.get('name'), 'url': f'{base}/p/{p["id"]}'}} for p in prods[:20]]}
    os.makedirs(os.path.join(out, 'b', slug), exist_ok=True)
    open(os.path.join(out, 'b', slug, 'index.html'), 'w', encoding='utf-8').write(
        page(f'{name} · LENA', desc, img(s.get('cover') or s.get('logo')), base, body, ld))
    urls.append(base)
    for p in prods:
        pu = f'{base}/p/{p["id"]}'
        pdesc = (p.get('description') or f'{p.get("name")} — {money(p.get("price"))}, paiement à la livraison.')[:200]
        pbody = (f'<main style="font-family:sans-serif;max-width:900px;margin:0 auto;padding:16px"><p><a href="/b/{e(slug)}">{e(name)}</a></p>'
                 f'<h1>{e(p.get("name"))}</h1><p><b>{e(money(p.get("price")))}</b></p><p>{e(pdesc)}</p></main>')
        pld = {'@context': 'https://schema.org', '@type': 'Product', 'name': p.get('name'), 'description': pdesc, 'image': img(p.get('image')), 'url': pu,
               'brand': {'@type': 'Brand', 'name': name},
               'offers': {'@type': 'Offer', 'price': p.get('price'), 'priceCurrency': 'TND', 'availability': 'https://schema.org/InStock', 'url': pu}}
        d = os.path.join(out, 'b', slug, 'p', p['id'])
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(page(f'{p.get("name")} · {name}', pdesc, img(p.get('image')), pu, pbody, pld))
        urls.append(pu)

open(os.path.join(out, 'b', 'sitemap.xml'), 'w', encoding='utf-8').write(
    '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
    + ''.join(f'  <url><loc>{e(u)}</loc></url>\n' for u in urls) + '</urlset>\n')
print(f'pages des sites : {len(sites)} sites, {len(urls)} pages')
