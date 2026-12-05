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


def main():
    tpl_path = os.path.join(OUT, 's', 'index.html')
    tpl = open(tpl_path, encoding='utf-8').read()
    default_img = f'{SITE}/assets/og.jpg'
    open(tpl_path, 'w', encoding='utf-8').write(
        fill(tpl, 'Boutique sur Lena', 'Commandez auprès des commerces de votre quartier sur Lena.', default_img, f'{SITE}/s/'))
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
        open(os.path.join(d, 'index.html'), 'w', encoding='utf-8').write(
            fill(tpl, f'{name} · Lena', desc[:200], img, f'{SITE}/s/{slug}'))
    today = datetime.now(timezone.utc).date().isoformat()
    urls = [(f'{SITE}/', today, '1.0'), (f'{SITE}/app/', today, '0.6')]
    urls += [(f'{SITE}/s/{s["slug"]}', (s.get('updated_at') or today)[:10], '0.8') for s in lst if s.get('slug')]
    sm = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
    for u, d, p in urls:
        sm.append(f'  <url><loc>{html.escape(u)}</loc><lastmod>{d}</lastmod><priority>{p}</priority></url>')
    sm.append('</urlset>')
    open(os.path.join(OUT, 'sitemap.xml'), 'w', encoding='utf-8').write('\n'.join(sm) + '\n')
    open(os.path.join(OUT, 'robots.txt'), 'w', encoding='utf-8').write(
        'User-agent: *\nAllow: /\nDisallow: /admin/\nDisallow: /app/\nAllow: /app/$\n\nSitemap: https://lena.tn/sitemap.xml\n')
    print(f'{len(lst)} page(s) boutique générée(s), sitemap : {len(urls)} adresse(s)')


if __name__ == '__main__':
    main()
