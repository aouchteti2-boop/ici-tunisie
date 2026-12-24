"""Pages de partage /p/<id>/ et /s/<id>/ : WhatsApp et Facebook lisent le titre, la photo et le prix,
puis la page ouvre l'application sur le produit ou la boutique. Usage : share_pages.py <dossier build/web>"""
import html, json, os, sys, urllib.request

out = sys.argv[1]
url, key = os.environ.get('SUPABASE_URL', '').rstrip('/'), os.environ.get('SUPABASE_ANON_KEY', '')
if not url or not key:
    sys.exit('pas de clés Supabase : pages de partage non générées')
req = urllib.request.Request(f'{url}/rest/v1/rpc/mk_share_index', data=b'{}', method='POST',
                             headers={'apikey': key, 'Authorization': f'Bearer {key}', 'Content-Type': 'application/json'})
try:
    data = json.load(urllib.request.urlopen(req, timeout=30))
except Exception as e:  # la base n'a pas encore la fonction : on continue sans pages
    print('pages de partage ignorées :', e)
    sys.exit(0)

def img(path):
    return f'{url}/storage/v1/object/public/mk-public/{path}' if path else ''

SITE = os.environ.get('SITE_URL', 'https://houmti-d71f3--market-dwb4h8g2.web.app').rstrip('/')

def page(kind, id_, title, desc, image, price=None, cta='Commander sur LENA', slug=None):
    """Aperçu riche pour WhatsApp / Facebook / Instagram : grande photo, prix, bouton, puis ouverture de l'app."""
    image = image or f'{SITE}/icons/Icon-512.png'
    t, d, i = html.escape(title), html.escape(desc), html.escape(image)
    # Avec un site : le produit s'ouvre directement sur le site de la boutique, prêt à commander (?buy)
    from urllib.parse import quote
    target = (f'/b/{quote(slug)}/p/{id_}?buy' if kind == 'p' else f'/b/{quote(slug)}') if slug else f'/?{kind}={id_}'
    own = f'{SITE}/{kind}/{id_}/'
    price_meta = (f'<meta property="product:price:amount" content="{price}"><meta property="product:price:currency" content="TND">'
                  f'<meta property="og:price:amount" content="{price}"><meta property="og:price:currency" content="TND">') if price is not None else ''
    return f'''<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>{t}</title>
<meta property="og:type" content="{'product' if kind == 'p' else 'website'}"><meta property="og:site_name" content="LENA">
<meta property="og:url" content="{own}"><meta property="og:title" content="{t}"><meta property="og:description" content="{d}">
<meta property="og:image" content="{i}"><meta property="og:image:secure_url" content="{i}"><meta property="og:image:alt" content="{t}">
<meta property="og:image:width" content="1080"><meta property="og:image:height" content="1080">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="{t}"><meta name="twitter:description" content="{d}"><meta name="twitter:image" content="{i}">
{price_meta}<meta name="description" content="{d}"><meta name="theme-color" content="#0B1F3A"><link rel="icon" href="/favicon.png">
<script>setTimeout(function(){{location.replace({json.dumps(target)})}},350)</script>
<style>body{{margin:0;font-family:system-ui,-apple-system,sans-serif;background:#F1F4F9;color:#0B1F3A}}
.c{{max-width:420px;margin:24px auto;background:#fff;border-radius:28px;overflow:hidden;box-shadow:0 10px 30px #0b1f3a22}}
.c img{{width:100%;aspect-ratio:1;object-fit:cover;background:#0B1F3A}}.b{{padding:18px}}h1{{font-size:20px;margin:0 0 6px}}
.p{{color:#F2551D;font-weight:900;font-size:22px}}.d{{color:#5b6475;margin:8px 0 16px}}
a.btn{{display:block;text-align:center;background:#F2551D;color:#fff;text-decoration:none;font-weight:800;padding:14px;border-radius:16px}}</style>
</head><body><div class="c"><img src="{i}" alt=""><div class="b"><h1>{t}</h1>{f'<div class="p">{html.escape(str(price))} DT</div>' if price is not None else ''}
<div class="d">{d}</div><a class="btn" href="{target}">{html.escape(cta)}</a></div></div></body></html>'''

n = 0
for p in data.get('products', []):
    desc = (f"{'✓ ' if p.get('verified') else ''}{p['store']} · Paiement à la livraison · Contrat d'achat LENA"
            + (f" — {p['description'][:120]}" if p.get('description') else ''))
    d = os.path.join(out, 'p', p['id']); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, 'index.html'), 'w').write(page('p', p['id'], f"{p['name']} · {p['price']} DT", desc, img(p.get('image')), p.get('price'), slug=p.get('slug'))); n += 1
for s in data.get('stores', []):
    desc = ('✓ LENA VERIFIED · ' if s.get('verified') else '') + (s.get('description') or 'Boutique sur LENA') + ' · Paiement à la livraison'
    d = os.path.join(out, 's', s['id']); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, 'index.html'), 'w').write(page('s', s['id'], s['name'], desc, img(s.get('image')), None, 'Voir la boutique sur LENA', slug=s.get('slug'))); n += 1
print(f'{n} pages de partage')

# Produits ajoutés après cette publication : /p/<id> passe par cette page, qui cherche la boutique et ouvre le produit
fallback = f'''<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>LENA</title><meta name="theme-color" content="#0B1F3A"><link rel="icon" href="/favicon.png">
<style>body{{margin:0;min-height:100vh;display:grid;place-items:center;font-family:system-ui,sans-serif;background:#F1F4F9;color:#0B1F3A}}</style></head>
<body><p>LENA…</p><script>
(function(){{var id=(location.pathname.split('/p/')[1]||'').split('/')[0];
if(!/^[0-9a-f-]{{36}}$/i.test(id)){{location.replace('/');return;}}
fetch({json.dumps(url)}+'/rest/v1/rpc/mk_product_link',{{method:'POST',headers:{{apikey:{json.dumps(key)},Authorization:'Bearer '+{json.dumps(key)},'Content-Type':'application/json'}},body:JSON.stringify({{p_id:id}})}})
.then(function(r){{return r.json();}}).then(function(d){{location.replace(d&&d.slug?'/b/'+encodeURIComponent(d.slug)+'/p/'+id+'?buy':'/?p='+id);}})
.catch(function(){{location.replace('/?p='+id);}});}})();
</script></body></html>'''
os.makedirs(os.path.join(out, 'p'), exist_ok=True)
open(os.path.join(out, 'p', 'index.html'), 'w').write(fallback)
