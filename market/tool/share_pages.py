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

def page(kind, id_, title, desc, image):
    t, d = html.escape(title), html.escape(desc)
    target = f'/?{kind}={id_}'
    return f'''<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>{t}</title>
<meta property="og:type" content="{'product' if kind == 'p' else 'website'}"><meta property="og:site_name" content="LENA">
<meta property="og:title" content="{t}"><meta property="og:description" content="{d}">
{f'<meta property="og:image" content="{html.escape(image)}"><meta name="twitter:card" content="summary_large_image">' if image else ''}
<meta name="description" content="{d}"><link rel="icon" href="/favicon.png">
<meta http-equiv="refresh" content="0; url={target}"><script>location.replace({json.dumps(target)})</script>
</head><body style="font-family:system-ui;background:#EAF1FB;text-align:center;padding:40px">
<a href="{target}" style="color:#1565D8;font-weight:700">{t}</a></body></html>'''

n = 0
for p in data.get('products', []):
    desc = f"{p['price']} DT · {p['store']} · LENA" + (f" — {p['description']}" if p.get('description') else '')
    d = os.path.join(out, 'p', p['id']); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, 'index.html'), 'w').write(page('p', p['id'], p['name'], desc, img(p.get('image')))); n += 1
for s in data.get('stores', []):
    desc = ('✓ LENA VERIFIED · ' if s.get('verified') else '') + (s.get('description') or 'Boutique sur LENA')
    d = os.path.join(out, 's', s['id']); os.makedirs(d, exist_ok=True)
    open(os.path.join(d, 'index.html'), 'w').write(page('s', s['id'], s['name'], desc, img(s.get('image')))); n += 1
print(f'{n} pages de partage')
