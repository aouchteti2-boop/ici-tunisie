#!/usr/bin/env python3
"""Génère les pages statiques du site lena.tn dans le dossier public/ (appelé par GitHub Actions) :
  - public/s/<adresse>/index.html : page de chaque boutique, avec le bon aperçu WhatsApp / Facebook
  - public/s/index.html          : page générique (boutiques ajoutées après la dernière publication)
  - public/sitemap.xml et public/robots.txt (référencement Google)
La page affiche ensuite les produits et avis à jour en direct (elle les lit dans Supabase)."""
import html, json, os, sys, urllib.request
from datetime import datetime, timezone

SB = 'https://txkycgjddpucjeyluusl.supabase.co'
KEY = 'sb_publishable_GeUanxLGucX8FX1Y1lFYcw_Amv3hUh4'
SITE = 'https://lena.tn'
OUT = sys.argv[1] if len(sys.argv) > 1 else 'public'


def shops():
    req = urllib.request.Request(f'{SB}/rest/v1/rpc/public_shops_index', data=b'{}', method='POST',
                                 headers={'apikey': KEY, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except Exception as e:  # le site reste publiable même si la liste est indisponible
        print('::warning::liste des boutiques indisponible :', e)
        return []


def fill(tpl, title, desc, image, url):
    e = lambda s: html.escape(s or '', quote=True)
    return (tpl.replace('__TITLE__', e(title)).replace('__DESC__', e(desc))
               .replace('__IMAGE__', e(image)).replace('__URL__', e(url)))


# ---------------------------------------------------------------- Site vitrine en 3 langues + données structurées
LANGS = {
    'fr': {'path': '/', 'title': 'Lena — Tout ton quartier, dans une seule app',
           'desc': "Lena relie les clients aux commerces, aux professionnels et aux livreurs de leur quartier en Tunisie : commander, réserver, demander un pro, suivre la livraison et payer, au même endroit.",
           'og': 'Commerces, professionnels et livraison de ton quartier, en Tunisie.'},
    'ar': {'path': '/ar/', 'title': 'Lena — حومتك الكل في تطبيق واحد',
           'desc': 'Lena تجمع الحرفاء مع الحوانت والمهنيين والليفرورية في حومتهم في تونس: أطلب، احجز، اطلب صنايعي، تبّع التوصيل وخلّص في بلاصة وحدة.',
           'og': 'الحوانت، المهنيين والتوصيل في حومتك، في تونس.'},
    'en': {'path': '/en/', 'title': 'Lena — Your whole neighbourhood, in one app',
           'desc': 'Lena connects people in Tunisia with the shops, service pros and drivers around them: order, book, request a pro, track delivery and pay, all in one place.',
           'og': 'Neighbourhood shops, service pros and delivery in Tunisia.'},
}


def landing_translations(src):
    """Lit l'objet T (traductions) de la page d'accueil avec Node."""
    import subprocess
    a = src.index('const T = {')
    b = src.index('\n// Chaque langue', a)
    code = src[a:b].replace('const T =', 'const T=', 1) + '\nprocess.stdout.write(JSON.stringify(T));'
    out = subprocess.run(['node', '-e', code], capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def ld_for(lang, soup):
    faq = []
    for d in soup.select('details.qa'):
        q = d.find('summary').get_text(' ', strip=True)
        a = d.find('p').get_text(' ', strip=True)
        faq.append({'@type': 'Question', 'name': q, 'acceptedAnswer': {'@type': 'Answer', 'text': a}})
    url = SITE + LANGS[lang]['path']
    return [
        {'@context': 'https://schema.org', '@type': 'Organization', 'name': 'Lena', 'url': SITE + '/',
         'logo': SITE + '/assets/icon-512.png', 'areaServed': {'@type': 'Country', 'name': 'Tunisia'}},
        {'@context': 'https://schema.org', '@type': 'WebSite', 'name': 'Lena', 'url': url, 'inLanguage': lang},
        {'@context': 'https://schema.org', '@type': 'MobileApplication', 'name': 'Lena', 'operatingSystem': 'Android, iOS (web)',
         'applicationCategory': 'ShoppingApplication', 'url': url, 'downloadUrl': SITE + '/download/lena.apk',
         'offers': {'@type': 'Offer', 'price': '0', 'priceCurrency': 'TND'}, 'inLanguage': lang},
        {'@context': 'https://schema.org', '@type': 'FAQPage', 'inLanguage': lang, 'mainEntity': faq},
    ]


def build_landing(out):
    from bs4 import BeautifulSoup
    src_path = os.path.join(out, 'index.html')
    src = open(src_path, encoding='utf-8').read()
    T = landing_translations(src)
    for lang, meta in LANGS.items():
        soup = BeautifulSoup(src, 'html.parser')
        if lang != 'fr':
            for el in soup.select('[data-t]'):
                v = T.get(lang, {}).get(el['data-t'])
                if v is not None:
                    el.clear()
                    el.append(BeautifulSoup(v, 'html.parser'))
        h = soup.find('html')
        h['lang'] = lang
        h['dir'] = 'rtl' if lang == 'ar' else 'ltr'
        h['data-page'] = lang
        url = SITE + meta['path']
        soup.find('title').string = meta['title']
        soup.find('meta', attrs={'name': 'description'})['content'] = meta['desc']
        soup.find('meta', attrs={'property': 'og:title'})['content'] = meta['title']
        soup.find('meta', attrs={'property': 'og:description'})['content'] = meta['og']
        soup.find('meta', attrs={'property': 'og:url'})['content'] = url
        soup.find('link', attrs={'rel': 'canonical'})['href'] = url
        ld = soup.find('script', id='ld')
        ld.string = json.dumps(ld_for(lang, soup), ensure_ascii=False)
        html_out = str(soup)
        if lang == 'fr':
            open(src_path, 'w', encoding='utf-8').write(html_out)
        else:
            d = os.path.join(out, lang)
            os.makedirs(d, exist_ok=True)
            open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(html_out)
    print('site vitrine : fr, ar, en')


def shop_ld(slug):
    req = urllib.request.Request(f'{SB}/rest/v1/rpc/public_shop', data=json.dumps({'p_slug': slug}).encode(), method='POST',
                                 headers={'apikey': KEY, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            s = json.load(r)
    except Exception:
        return None
    if not s:
        return None
    img = s.get('cover_path') or s.get('photo_path')
    ld = {'@context': 'https://schema.org', '@type': 'LocalBusiness', 'name': s.get('name'), 'url': f'{SITE}/s/{slug}',
          'description': (s.get('description') or '')[:300] or None,
          'image': f'{SB}/storage/v1/object/public/pro-portfolio/{img}' if img else f'{SITE}/assets/og.jpg',
          'address': {'@type': 'PostalAddress', 'streetAddress': s.get('address'), 'addressRegion': s.get('governorate'), 'addressCountry': 'TN'}}
    if s.get('lat') and s.get('lng'):
        ld['geo'] = {'@type': 'GeoCoordinates', 'latitude': s['lat'], 'longitude': s['lng']}
    if (s.get('reviews_count') or 0) > 0 and s.get('rating'):
        ld['aggregateRating'] = {'@type': 'AggregateRating', 'ratingValue': s['rating'], 'reviewCount': s['reviews_count']}
    return {k: v for k, v in ld.items() if v is not None}


def gov_slug(name):
    import unicodedata, re
    n = unicodedata.normalize('NFKD', name or '').encode('ascii', 'ignore').decode().lower()
    return re.sub(r'[^a-z0-9]+', '-', n).strip('-')


def build_cities(out, lst):
    """Une page par gouvernorat avec au moins une boutique : « Commerces et livraison à Sfax »."""
    by = {}
    for s in lst:
        if s.get('governorate') and s.get('slug'):
            by.setdefault(s['governorate'], []).append(s)
    pages = []
    for gov, shops in sorted(by.items()):
        g = gov_slug(gov)
        if not g:
            continue
        e = lambda x: html.escape(x or '', quote=True)
        cards = ''.join(
            f'<a class="shop" href="/s/{e(s["slug"])}"><b>{e(s["name"])}</b><span>{e((s.get("description") or "")[:120])}</span></a>'
            for s in shops)
        title = f'Commerces et livraison à {gov} · Lena'
        desc = f'Les commerces de {gov} sur Lena : commandez en ligne, en livraison ou à retirer, et suivez votre livreur en direct.'
        ld = {'@context': 'https://schema.org', '@type': 'ItemList', 'name': title,
              'itemListElement': [{'@type': 'ListItem', 'position': i + 1, 'url': f'{SITE}/s/{s["slug"]}', 'name': s['name']}
                                  for i, s in enumerate(shops)]}
        page = f"""<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title><meta name="description" content="{e(desc)}"><link rel="canonical" href="{SITE}/ville/{g}">
<meta property="og:title" content="{e(title)}"><meta property="og:description" content="{e(desc)}"><meta property="og:image" content="{SITE}/assets/og.jpg">
<link rel="icon" href="/favicon.png"><meta name="theme-color" content="#1565D8">
<script type="application/ld+json">{json.dumps(ld, ensure_ascii=False)}</script>
<style>body{{margin:0;font-family:Inter,system-ui,sans-serif;background:#F7F7F8;color:#0F0F0F}}a{{color:inherit;text-decoration:none}}
.top{{background:#0B1F3A;color:#fff;padding:22px}}.top a{{font-weight:900;letter-spacing:.08em}}.w{{max-width:900px;margin:0 auto;padding:0 18px}}
h1{{font-size:34px;margin:34px 0 8px}}p.l{{color:#6B6B70;margin:0 0 24px}}.shop{{display:block;background:#fff;border:1px solid #E4E4E7;border-radius:18px;padding:18px;margin-bottom:12px}}
.shop b{{display:block;font-size:18px}}.shop span{{color:#6B6B70;font-size:14px}}.cta{{display:inline-block;background:#1565D8;color:#fff;font-weight:800;border-radius:14px;padding:14px 20px;margin:20px 0 50px}}</style>
</head><body><div class="top"><div class="w"><a href="/">LENA</a></div></div><main class="w">
<h1>Commerces et livraison à {e(gov)}</h1><p class="l">{e(desc)}</p>{cards}
<a class="cta" href="/#download">Télécharger Lena</a></main></body></html>"""
        d = os.path.join(out, 'ville', g)
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(page)
        pages.append(g)
    return pages


def main():
    tpl_path = os.path.join(OUT, 's', 'index.html')
    tpl = open(tpl_path, encoding='utf-8').read()
    default_img = f'{SITE}/assets/og.jpg'
    open(tpl_path, 'w', encoding='utf-8').write(
        fill(tpl, 'Boutique sur Lena', 'Commandez auprès des commerces de votre quartier sur Lena.', default_img, f'{SITE}/s/'))
    build_landing(OUT)
    lst = shops()
    for s in lst:
        slug = (s.get('slug') or '').strip()
        if not slug or '/' in slug or '..' in slug:
            continue
        name = s.get('name') or 'Boutique'
        gov = s.get('governorate')
        desc = (s.get('description') or '').strip().replace('\n', ' ')
        if not desc:
            desc = f'{name} sur Lena : commandez en ligne' + (f' à {gov}' if gov else '') + ', en livraison ou à retirer.'
        img = s.get('cover_path') or s.get('photo_path')
        img = f'{SB}/storage/v1/object/public/pro-portfolio/{img}' if img else default_img
        d = os.path.join(OUT, 's', slug)
        os.makedirs(d, exist_ok=True)
        page = fill(tpl, f'{name} · Lena', desc[:200], img, f'{SITE}/s/{slug}')
        ld = shop_ld(slug)
        if ld:
            page = page.replace('</head>', '<script type="application/ld+json">' + json.dumps(ld, ensure_ascii=False).replace('</', '<\\/') + '</script>\n</head>', 1)
        open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(page)
    today = datetime.now(timezone.utc).date().isoformat()
    cities = build_cities(OUT, lst)
    urls = [(f'{SITE}/', today, '1.0'), (f'{SITE}/ar/', today, '0.9'), (f'{SITE}/en/', today, '0.9'), (f'{SITE}/app/', today, '0.6')]
    urls += [(f'{SITE}/ville/{g}', today, '0.7') for g in cities]
    urls += [(f'{SITE}/s/{s["slug"]}', (s.get('updated_at') or today)[:10], '0.8') for s in lst if s.get('slug')]
    sm = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for u, d, p in urls:
        sm.append(f'  <url><loc>{html.escape(u)}</loc><lastmod>{d}</lastmod><priority>{p}</priority></url>')
    sm.append('</urlset>')
    open(os.path.join(OUT, 'sitemap.xml'), 'w', encoding='utf-8').write('\n'.join(sm) + '\n')
    open(os.path.join(OUT, 'robots.txt'), 'w', encoding='utf-8').write(
        'User-agent: *\nAllow: /\nDisallow: /admin/\nDisallow: /app/\nAllow: /app/$\n\nSitemap: https://lena.tn/sitemap.xml\n')
    print(f'{len(lst)} page(s) boutique, {len(cities)} page(s) ville, sitemap : {len(urls)} adresse(s)')


if __name__ == '__main__':
    main()
