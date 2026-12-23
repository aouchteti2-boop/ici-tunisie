"""Enregistre les démonstrations réelles de LENA Studio (mode exemple, serveur local) avec Playwright."""
import sys, time, shutil, pathlib
from playwright.sync_api import sync_playwright

BASE = 'http://127.0.0.1:8078'
OUT = pathlib.Path('/home/claude/vid/rec'); OUT.mkdir(parents=True, exist_ok=True)
CURSOR = open('/home/claude/vid/cursor.js').read()


def center(loc):
    b = loc.bounding_box()
    return b['x'] + b['width'] / 2, b['y'] + b['height'] / 2


class R:
    def __init__(self, p, name, w=1280, h=800, scale=1):
        self.name = name
        self.ctx = p.browser.new_context(viewport={'width': w, 'height': h}, device_scale_factor=scale,
                                         record_video_dir=str(OUT / ('tmp_' + name)), record_video_size={'width': w, 'height': h})
        self.ctx.add_init_script(CURSOR)
        self.page = self.ctx.new_page()
        self.x, self.y = w / 2, h / 2

    def go(self, url, wait=2.2):
        self.page.goto(BASE + url); self.page.wait_for_timeout(int(wait * 1000))
        self.page.mouse.move(self.x, self.y)

    def frame(self):
        return self.page.frame_locator('#frame')

    def move(self, loc, steps=28, pause=.25):
        x, y = center(loc)
        self.page.mouse.move(x, y, steps=steps); self.x, self.y = x, y
        self.page.wait_for_timeout(int(pause * 1000))

    def click(self, loc, pause=.9):
        self.move(loc)
        self.page.mouse.down(); self.page.wait_for_timeout(90); self.page.mouse.up()
        self.page.wait_for_timeout(int(pause * 1000))

    def type(self, loc, text, pause=.6, clear=True):
        self.click(loc, .3)
        if clear:
            self.page.keyboard.press('Control+A'); self.page.keyboard.press('Delete')
        self.page.keyboard.type(text, delay=55)
        self.page.wait_for_timeout(int(pause * 1000))

    def drag(self, src, dst, dy=0):
        self.move(src, pause=.2)
        self.page.mouse.down(); self.page.wait_for_timeout(150)
        x, y = center(dst); y += dy
        self.page.mouse.move(x, y, steps=35); self.page.wait_for_timeout(250)
        self.page.mouse.move(x + 2, y + 2, steps=3); self.page.wait_for_timeout(200)
        self.page.mouse.up(); self.page.wait_for_timeout(1100)

    def wait(self, s):
        self.page.wait_for_timeout(int(s * 1000))

    def done(self):
        vid = self.page.video
        self.ctx.close()
        src = pathlib.Path(vid.path())
        shutil.move(str(src), str(OUT / (self.name + '.webm')))
        shutil.rmtree(OUT / ('tmp_' + self.name), ignore_errors=True)
        print('ok', self.name)


def r_slug(p):
    r = R(p, 'studio_slug')
    r.go('/b/studio/?demo&step=slug', 1.5)
    r.type(r.page.locator('#slug'), 'maison-yasmine', .8)
    r.click(r.page.locator('#go'), 2.6)
    r.wait(1.5)
    r.done()


def r_style(p):
    r = R(p, 'studio_style')
    r.go('/b/studio/?demo&tab=style', 2.5)
    for tid in ['luxe', 'mode', 'beaute', 'classique']:
        loc = r.page.locator('.tpl[data-id="%s"]' % tid)
        if loc.count():
            r.click(loc, 1.6)
    r.move(r.page.locator('#c-color'))
    r.page.evaluate("""() => { const i = document.querySelector('#c-color'); i.dispatchEvent(new Event('focus')); i.value = '#7A2E8E'; i.dispatchEvent(new Event('input')); i.dispatchEvent(new Event('change')); }""")
    r.wait(1.4)
    fonts = r.page.locator('.font')
    if fonts.count() > 2:
        r.click(fonts.nth(2), 1.5)
    r.wait(1.0)
    r.done()


def r_add(p):
    r = R(p, 'studio_add')
    r.go('/b/studio/?demo&tab=add', 2.5)
    # Glisser « Bannière image » dans l'aperçu, entre deux sections
    secs = r.frame().locator('.ed-sec')
    r.drag(r.page.locator('.pal[data-k="banner"]'), secs.nth(2), dy=-10)
    r.wait(.8)
    title = r.page.locator('[data-p="d.title"]')
    if title.count():
        r.type(title, 'Livraison partout en Tunisie', .5)
        body = r.page.locator('[data-p="d.body"]')
        if body.count():
            r.type(body, 'Vous payez à la réception du colis.', .5)
        btn = r.page.locator('[data-p="d.button"]')
        if btn.count():
            r.type(btn, 'Commander', 1.2)
    # Ajouter une FAQ en touchant la tuile
    r.click(r.page.locator('#p-back'), .8)
    r.click(r.page.locator('.tabs button[data-t="add"]'), .8)
    r.click(r.page.locator('.pal[data-k="faq"]'), 1.2)
    q = r.page.locator('[data-p="d.items.0.q"]')
    if q.count():
        r.type(q, 'Combien coûte la livraison ?', .3)
        r.type(r.page.locator('[data-p="d.items.0.a"]'), '10 DT partout en Tunisie.', 1.5)
    r.wait(1.0)
    r.done()


def r_page(p):
    r = R(p, 'studio_page')
    r.go('/b/studio/?demo&tab=page', 2.5)
    items = r.page.locator('.list li')
    r.drag(items.nth(1), items.nth(4), dy=12)
    r.wait(.6)
    items = r.page.locator('.list li')
    r.click(items.nth(1).locator('button'), 1.2)
    r.click(items.nth(1).locator('button'), 1.2)
    # Dans l'aperçu : survol puis sélection d'une section
    sec = r.frame().locator('.ed-sec').nth(0)
    r.move(sec, pause=1.2)
    r.click(sec, 1.4)
    title = r.page.locator('[data-p="s.title"]')
    if title.count():
        r.type(title, 'Maison Yasmine', 1.5)
    r.done()


def r_publish(p):
    r = R(p, 'studio_publish')
    r.go('/b/studio/?demo&tab=page', 2.5)
    for d in ['phone', 'tablet', 'desktop']:
        r.click(r.page.locator('#devices button[data-d="%s"]' % d), 1.8)
    r.click(r.page.locator('#b-undo'), 1.0) if r.page.locator('#b-undo:not([disabled])').count() else None
    r.click(r.page.locator('#b-publish'), 2.8)
    r.done()


def r_mobile(p):
    r = R(p, 'studio_mobile', 390, 844, 2)
    r.go('/b/studio/?demo&tab=add', 2.5)
    r.click(r.page.locator('.pal[data-k="countdown"]'), 1.2)
    r.click(r.page.locator('#mnav button[data-v="preview"]'), 2.2)
    r.page.mouse.move(195, 600)
    r.page.mouse.wheel(0, 500); r.wait(1.4)
    r.click(r.page.locator('#mnav button[data-v="edit"]'), 1.6)
    r.done()


def r_site(p):
    r = R(p, 'site_live', 390, 844, 2)
    r.go('/b/exemple?demo&studio&nobadge', 3.0)
    for _ in range(4):
        r.page.mouse.move(195, 600); r.page.mouse.wheel(0, 520); r.wait(1.1)
    cards = r.page.locator('.card')
    if cards.count():
        r.click(cards.first, 2.4)
    r.done()


SCENES = {'slug': r_slug, 'style': r_style, 'add': r_add, 'page': r_page, 'publish': r_publish, 'mobile': r_mobile, 'site': r_site}

if __name__ == '__main__':
    with sync_playwright() as pw:
        class P: pass
        p = P(); p.browser = pw.chromium.launch()
        for k in (sys.argv[1:] or SCENES):
            try:
                SCENES[k](p)
            except Exception as e:
                print('FAIL', k, e)
        p.browser.close()
