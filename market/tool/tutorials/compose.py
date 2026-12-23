"""Vidéos tutoriels LENA : « Créer sa boutique sur LENA », une vidéo par étape + la vidéo complète.
Textes rendus par Chrome (arabe correctement façonné), images assemblées avec OpenCV, encodage ffmpeg."""
import json, os, subprocess, sys, pathlib, math
import numpy as np, cv2
from playwright.sync_api import sync_playwright

W, H, FPS = 1280, 720, 30
ROOT = pathlib.Path('/home/claude/vid')
SHOTS, REC, TMP, OUT = ROOT / 'shots', ROOT / 'rec', ROOT / 'tmp', ROOT / 'out'
for d in (TMP, OUT): d.mkdir(exist_ok=True)
ENC = ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', '20', '-pix_fmt', 'yuv420p', '-r', str(FPS), '-g', '60']

# ---------------------------------------------------------------- Rendu HTML (Chrome)
CSS = """
*{margin:0;box-sizing:border-box}html,body{background:transparent;font-family:'DejaVu Sans',sans-serif}
.bg{width:1280px;height:720px;position:relative;overflow:hidden;background:radial-gradient(circle at 85% 15%,#F26B2140 0,transparent 38%),radial-gradient(circle at 10% 90%,#1565D855 0,transparent 45%),linear-gradient(135deg,#0B1F3A,#102C55 60%,#0B1F3A)}
.brand{position:absolute;top:22px;inset-inline-end:28px;display:flex;align-items:center;gap:10px;color:#fff;font-weight:700;font-size:20px;direction:ltr}
.logo{width:38px;height:38px;border-radius:11px;background:#F26B21;display:grid;place-items:center;font-weight:900;font-size:22px;color:#fff}
.brand small{color:#C9D7EC;font-weight:400;font-size:15px}
.panel{direction:rtl;color:#fff;display:flex;flex-direction:column;gap:16px;justify-content:center;height:100%}
.badge{align-self:flex-start;background:#F26B21;color:#fff;font-weight:700;font-size:20px;padding:7px 18px;border-radius:99px}
.t{font-size:42px;font-weight:700;line-height:1.3}
.i{font-size:29px;line-height:1.55;color:#FFE4D3}
.i b{color:#fff;background:#ffffff1f;padding:0 8px;border-radius:8px}
.fr{direction:ltr;text-align:left;font-size:19px;line-height:1.45;color:#B8C8E0;border-top:1px solid #ffffff26;padding-top:12px}
.center{direction:rtl;color:#fff;text-align:center;display:flex;flex-direction:column;align-items:center;justify-content:center;height:720px;gap:20px}
.center .logo{width:96px;height:96px;border-radius:28px;font-size:54px}
.center h1{font-size:58px;line-height:1.3}.center p{font-size:30px;color:#FFE4D3}.center .fr{text-align:center;border:0;font-size:22px}
"""


class Painter:
    def __init__(self):
        self.pw = sync_playwright().start()
        self.b = self.pw.chromium.launch()
        self.page = self.b.new_page(viewport={'width': W, 'height': H})

    def png(self, html, path, w=W, h=H, transparent=True):
        self.page.set_viewport_size({'width': w, 'height': h})
        self.page.set_content('<style>' + CSS + '</style>' + html)
        self.page.screenshot(path=str(path), omit_background=transparent, clip={'x': 0, 'y': 0, 'width': w, 'height': h})
        return path

    def close(self):
        self.b.close(); self.pw.stop()


def rgba(path):
    im = cv2.imread(str(path), cv2.IMREAD_UNCHANGED)
    if im.shape[2] == 3:
        im = np.dstack([im, np.full(im.shape[:2], 255, np.uint8)])
    return im


def over(dst, src, x, y, alpha=1.0):
    """Pose une image BGRA sur dst (BGR) à (x, y) avec une opacité globale."""
    h, w = src.shape[:2]
    x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, dst.shape[1]), min(y + h, dst.shape[0])
    if x1 <= x0 or y1 <= y0 or alpha <= 0: return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x]
    a = (s[:, :, 3:4].astype(np.uint16) * int(alpha * 256)) >> 8
    roi = dst[y0:y1, x0:x1]
    roi[:] = ((s[:, :, :3].astype(np.uint16) * a + roi.astype(np.uint16) * (255 - a)) // 255).astype(np.uint8)


# ---------------------------------------------------------------- Téléphone
PX, PY, SW, SH, BZ = 150, 30, 304, 658, 12     # écran 304×658 (rapport 390/844)


def phone_assets(P):
    fr = TMP / 'phone_frame.png'
    if not fr.exists():
        P.png(f'<div style="position:absolute;left:{PX - BZ}px;top:{PY - BZ}px;width:{SW + 2 * BZ}px;height:{SH + 2 * BZ}px;border-radius:46px;'
              f'border:{BZ}px solid #05101F;box-shadow:0 30px 70px #0009,0 0 0 2px #2A3B57"></div>', fr)
    mask = np.zeros((SH, SW), np.uint8)
    r = 34
    cv2.rectangle(mask, (r, 0), (SW - 1 - r, SH - 1), 255, -1)
    cv2.rectangle(mask, (0, r), (SW - 1, SH - 1 - r), 255, -1)
    for cx, cy in ((r, r), (SW - 1 - r, r), (r, SH - 1 - r), (SW - 1 - r, SH - 1 - r)):
        cv2.circle(mask, (cx, cy), r, 255, -1, cv2.LINE_AA)
    return rgba(fr), mask


def screen(img_path, mask):
    im = cv2.imread(str(img_path))
    im = cv2.resize(im, (SW, SH), interpolation=cv2.INTER_AREA)
    return np.dstack([im, mask])


def panel_html(step, total, title, instr, fr, x=560, w=660):
    badge = f'<div class="badge">الخطوة {step} من {total}</div>' if step else ''
    return (f'<div style="position:absolute;left:{x}px;top:0;width:{w}px;height:720px"><div class="panel">{badge}'
            f'<div class="t">{title}</div><div class="i">{instr}</div><div class="fr">{fr}</div></div></div>')


def bg(P):
    p = TMP / 'bg.png'
    if not p.exists():
        P.png('<div class="bg"><div class="brand"><small>Tutoriel</small> LENA <div class="logo">L</div></div></div>', p, transparent=False)
    return cv2.imread(str(p))


# ---------------------------------------------------------------- Scènes
def encode_frames(path, frames_iter):
    tmp = str(path) + '.part.mp4'
    pr = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'bgr24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-'] + ENC + [tmp], stdin=subprocess.PIPE)
    for f in frames_iter:
        pr.stdin.write(f.tobytes())
    pr.stdin.close()
    if pr.wait() == 0: os.replace(tmp, path)
    else: raise SystemExit('ffmpeg ' + str(path))


def ease(x): return 0.5 - 0.5 * math.cos(math.pi * max(0, min(1, x)))


def scene_title(P, name, h1, p_ar, fr, dur=4.0):
    out = TMP / f'{name}.mp4'
    if out.exists(): return out
    base = bg(P)
    lay = rgba(P.png(f'<div class="center"><div class="logo">L</div><h1>{h1}</h1><p>{p_ar}</p><div class="fr">{fr}</div></div>', TMP / f'{name}.png'))
    n = int(dur * FPS)
    def gen():
        for k in range(n):
            t = k / FPS
            f = base.copy()
            a = ease(t / .7) * (1 - ease((t - dur + .5) / .5))
            over(f, lay, 0, int(16 * (1 - ease(t / .7))), a)
            yield f
    encode_frames(out, gen())
    return out


def scene_phone(P, name, step, total, title, shots, dur_each=4.2):
    """shots : [(image, instruction_ar, instruction_fr, (x, y) en px 390×844 ou None)]"""
    out = TMP / f'{name}.mp4'
    if out.exists(): return out
    base = bg(P)
    frame, mask = phone_assets(P)
    scr = [screen(SHOTS / s[0], mask) for s in shots]
    pans = [rgba(P.png(panel_html(step, total, title, s[1], s[2]), TMP / f'{name}_p{i}.png')) for i, s in enumerate(shots)]
    n_each, xf = int(dur_each * FPS), int(.45 * FPS)
    total_n = n_each * len(shots)
    def gen():
        for k in range(total_n):
            i, kk = divmod(k, n_each)
            t = kk / FPS
            f = base.copy()
            intro = ease(k / (0.6 * FPS)) if i == 0 else 1
            outro = 1 - ease((k - total_n + 0.45 * FPS) / (0.45 * FPS))
            # Écran (fondu avec le suivant)
            sx = PX + int(-30 * (1 - intro))
            if i > 0 and kk < xf:
                over(f, scr[i - 1], sx, PY, intro * outro)
                over(f, scr[i], sx, PY, ease(kk / xf) * outro)
            else:
                over(f, scr[i], sx, PY, intro * outro)
            over(f, frame, int(-30 * (1 - intro)), 0, intro * outro)
            # Toucher
            tap = shots[i][3]
            if tap:
                cx, cy = sx + int(tap[0] * SW / 390), PY + int(tap[1] * SH / 844)
                t0 = 1.3
                if t >= t0:
                    ph = ((t - t0) % 1.1) / 1.1
                    a = min(1, (t - t0) / .3) * outro
                    ov = f.copy()
                    cv2.circle(ov, (cx, cy), 17, (33, 107, 242), -1, cv2.LINE_AA)
                    cv2.addWeighted(ov, .35 * a, f, 1 - .35 * a, 0, f)
                    ov = f.copy()
                    cv2.circle(ov, (cx, cy), 17, (255, 255, 255), 3, cv2.LINE_AA)
                    cv2.circle(ov, (cx, cy), int(18 + 26 * ph), (33, 107, 242), 3, cv2.LINE_AA)
                    aa = a * (1 - ph * .6)
                    cv2.addWeighted(ov, aa, f, 1 - aa, 0, f)
            # Texte
            if i > 0 and kk < xf:
                over(f, pans[i - 1], 0, 0, (1 - ease(kk / xf)) * outro)
                over(f, pans[i], 0, 0, ease(kk / xf) * outro)
            else:
                over(f, pans[i], 0, int(12 * (1 - intro)), intro * outro)
            yield f
    encode_frames(out, gen())
    return out


def scene_rec(P, name, step, total, title, rec, caps, phone=False, speed=1.0, trim=(0, None)):
    """Enregistrement réel (webm) + légendes chronométrées caps : [(t, instruction_ar, instruction_fr)]"""
    out = TMP / f'{name}.mp4'
    if out.exists(): return out
    src = REC / f'{rec}.webm'
    dur = float(subprocess.check_output(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', str(src)]).decode())
    a, b = trim[0], trim[1] or dur
    length = (b - a) / speed
    base = bg(P)
    if phone:
        frame, mask = phone_assets(P)
        px = (PX, PY, SW, SH); pnl = dict(x=560, w=660)
    else:
        vw, vh = 896, 560
        px = (34, 96, vw, vh); pnl = dict(x=962, w=290)
    def ph(c):
        h = panel_html(step, total, title, c[1], c[2], **pnl)
        if not phone:  # panneau étroit : textes plus petits
            h = h.replace('class="t"', 'class="t" style="font-size:30px"').replace('class="i"', 'class="i" style="font-size:22px"').replace('class="fr"', 'class="fr" style="font-size:15px"')
        return h
    pans = [rgba(P.png(ph(c), TMP / f'{name}_c{i}.png')) for i, c in enumerate(caps)]
    # Images de l'enregistrement, décodées par ffmpeg à la bonne taille
    x, y, w, h = px
    dec = subprocess.Popen(['ffmpeg', '-v', 'error', '-ss', str(a), '-t', str(b - a), '-i', str(src), '-vf',
                            f'setpts=PTS/{speed},fps={FPS},scale={w}:{h}:flags=area', '-f', 'rawvideo', '-pix_fmt', 'bgr24', '-'], stdout=subprocess.PIPE)
    shadow = np.zeros((h + 40, w + 40, 4), np.uint8)
    cv2.rectangle(shadow, (20, 20), (w + 20, h + 20), (0, 0, 0, 150), -1)
    shadow[:, :, 3] = cv2.GaussianBlur(shadow[:, :, 3], (0, 0), 12)
    n = int(length * FPS)
    def gen():
        last = None
        for k in range(n):
            raw = dec.stdout.read(w * h * 3)
            if len(raw) == w * h * 3: last = np.frombuffer(raw, np.uint8).reshape(h, w, 3)
            if last is None: last = np.zeros((h, w, 3), np.uint8)
            t = k / FPS
            fade = ease(t / .5) * (1 - ease((t - length + .45) / .45))
            f = base.copy()
            if phone:
                over(f, np.dstack([last, mask]), x, y, fade)
                over(f, frame, 0, 0, fade)
            else:
                over(f, shadow, x - 20, y - 14, fade)
                vid = np.dstack([last, np.full((h, w), 255, np.uint8)])
                over(f, vid, x, y, fade)
            ci = max([i for i, c in enumerate(caps) if c[0] <= t] or [0])
            tc = t - caps[ci][0]
            if ci > 0 and tc < .4:
                over(f, pans[ci - 1], 0, 0, (1 - ease(tc / .4)) * fade)
                over(f, pans[ci], 0, 0, ease(tc / .4) * fade)
            else:
                over(f, pans[ci], 0, 0, fade)
            yield f
        dec.stdout.close(); dec.wait()
    encode_frames(out, gen())
    return out


def concat(parts, dest):
    lst = TMP / (dest.stem + '.txt')
    lst.write_text(''.join(f"file '{p}'\n" for p in parts))
    tmp = str(dest) + '.part.mp4'
    subprocess.check_call(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', str(lst), '-c', 'copy', '-movflags', '+faststart', tmp])
    os.replace(tmp, dest)
