"""Generates Meetra's app icons from code (no design tools needed).

Usage (from the repo root):
    python3 tools/branding/generate_icons.py

Requires Pillow and numpy. Writes launcher icons for Android, iOS and web for
both student_app and admin_app, plus master PNGs in */assets/.

The mark: two students side by side (two heads + two shoulder arches) that
together form an "M", with a spark where they meet. Background is the
Aurora Glass gradient (violet -> blue -> aqua) with a pink aurora glow and a
frosted glass sheen.
"""
import json
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SS = 2048  # supersampled working size

VIOLET = (124, 92, 255)
BLUE = (91, 140, 255)
AQUA = (34, 211, 238)
PINK = (255, 92, 168)
INK = (7, 10, 26)
INK_SOFT = (21, 27, 61)


def lerp(a, b, t):
    return a + (b - a) * t


def gradient(size, stops, angle_deg=135):
    """Linear gradient along the diagonal. stops = [(pos, (r,g,b)), ...]."""
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / (size - 1)
    a = np.deg2rad(angle_deg)
    t = (x * np.sin(a) - y * np.cos(a))
    t = (t - t.min()) / (t.max() - t.min())
    out = np.zeros((size, size, 3), np.float32)
    for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
        m = (t >= p0) & (t <= p1)
        k = ((t - p0) / max(p1 - p0, 1e-6))[m][:, None]
        out[m] = np.array(c0) * (1 - k) + np.array(c1) * k
    return out


def radial_glow(size, cx, cy, r, color, strength):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / r
    a = np.clip(1 - d, 0, 1) ** 2 * strength
    return a[..., None], np.array(color, np.float32)


def background(size, dark=False):
    if dark:
        rgb = gradient(size, [(0, INK_SOFT), (1, INK)])
        glows = [(0.25, 0.2, 0.8, VIOLET, 0.75), (0.85, 0.9, 0.7, AQUA, 0.55), (0.9, 0.15, 0.5, PINK, 0.45)]
    else:
        rgb = gradient(size, [(0, VIOLET), (0.55, BLUE), (1, AQUA)])
        glows = [(0.88, 0.1, 0.55, PINK, 0.65), (0.1, 0.95, 0.5, VIOLET, 0.35)]
    for gx, gy, gr, gc, gs in glows:
        a, c = radial_glow(size, gx * size, gy * size, gr * size, gc, gs)
        rgb = rgb * (1 - a) + c * a
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), 'RGB')


def cubic(p0, p1, p2, p3, n=80):
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 3 * p0[0] + 3 * (1 - t) ** 2 * t * p1[0] + 3 * (1 - t) * t ** 2 * p2[0] + t ** 3 * p3[0]
        y = (1 - t) ** 3 * p0[1] + 3 * (1 - t) ** 2 * t * p1[1] + 3 * (1 - t) * t ** 2 * p2[1] + t ** 3 * p3[1]
        pts.append((x, y))
    return pts


def glyph_mask(size, scale=1.0):
    """White mark on transparent, on a 1024 design grid scaled to `size`."""
    s = size / 1024 * scale
    off = (size - 1024 * s) / 2

    def P(x, y):
        return (off + x * s, off + y * s)

    img = Image.new('L', (size, size), 0)
    d = ImageDraw.Draw(img)
    path = []
    path += cubic(P(292, 742), P(292, 540), P(330, 440), P(402, 440))
    path += cubic(P(402, 440), P(474, 440), P(512, 520), P(512, 620))[1:]
    path += cubic(P(512, 620), P(512, 520), P(550, 440), P(622, 440))[1:]
    path += cubic(P(622, 440), P(694, 440), P(732, 540), P(732, 742))[1:]
    w = 104 * s
    # Stamp a round brush along the path: clean, artifact-free thick stroke
    # with round caps (PIL's wide line joints leave hairline gaps).
    for (x0, y0), (x1, y1) in zip(path, path[1:]):
        steps = max(1, int(np.hypot(x1 - x0, y1 - y0) / (w * 0.08)))
        for k in range(steps + 1):
            x, y = lerp(x0, x1, k / steps), lerp(y0, y1, k / steps)
            d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=255)
    for hx in (402, 622):
        c = P(hx, 300)
        r = 64 * s
        d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=255)
    return img


def spark_mask(size, scale=1.0):
    s = size / 1024 * scale
    off = (size - 1024 * s) / 2
    cx, cy = off + 512 * s, off + 318 * s
    R, r = 46 * s, 11 * s
    pts = []
    for i in range(8):
        ang = np.pi / 4 * i - np.pi / 2
        rad = R if i % 2 == 0 else r
        pts.append((cx + rad * np.cos(ang), cy + rad * np.sin(ang)))
    img = Image.new('L', (size, size), 0)
    ImageDraw.Draw(img).polygon(pts, fill=255)
    return img


def compose(size_out, rounded=True, dark=False, glyph_scale=1.0, sheen=True):
    S = SS
    bg = background(S, dark=dark).convert('RGBA')

    if sheen:  # frosted glass highlight across the top half
        sheen_img = Image.new('L', (S, S), 0)
        ImageDraw.Draw(sheen_img).rounded_rectangle(
            [S * 0.08, S * 0.06, S * 0.92, S * 0.52], radius=S * 0.18, fill=46)
        sheen_img = sheen_img.filter(ImageFilter.GaussianBlur(S * 0.02))
        white = Image.new('RGBA', (S, S), (255, 255, 255, 255))
        bg = Image.composite(white, bg, sheen_img)

    gm = glyph_mask(S, glyph_scale)
    # soft shadow under the mark
    shadow = gm.filter(ImageFilter.GaussianBlur(S * 0.018))
    shadow_layer = Image.new('RGBA', (S, S), (20, 10, 60, 255))
    bg = Image.composite(shadow_layer, bg, shadow.point(lambda v: int(v * 0.45)).transform(
        (S, S), Image.AFFINE, (1, 0, 0, 0, 1, -S * 0.012)))
    if dark:
        mark_fill = Image.fromarray(gradient(S, [(0, VIOLET), (0.5, BLUE), (1, AQUA)]).astype(np.uint8)).convert('RGBA')
    else:
        mark_fill = Image.new('RGBA', (S, S), (255, 255, 255, 255))
    bg = Image.composite(mark_fill, bg, gm)
    sm = spark_mask(S, glyph_scale)
    bg = Image.composite(Image.new('RGBA', (S, S), PINK + (255,) if not dark else (255, 255, 255, 255)), bg, sm)

    if rounded:
        mask = Image.new('L', (S, S), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.225), fill=255)
        bg.putalpha(mask)
    out = bg.resize((size_out, size_out), Image.LANCZOS)
    return out


def save(img, path, rgb=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if rgb:
        img = img.convert('RGB')
    img.save(path, optimize=True)
    print('wrote', os.path.relpath(path, ROOT))


def generate(app, dark=False):
    base = os.path.join(ROOT, app)
    master_round = compose(1024, rounded=True, dark=dark)
    master_square = compose(1024, rounded=False, dark=dark)
    save(master_round, os.path.join(base, 'assets', 'icon', 'app_icon.png'))
    save(master_square, os.path.join(base, 'assets', 'branding', 'meetra_icon_square.png'), rgb=True)

    # Android legacy launcher icons
    res = os.path.join(base, 'android', 'app', 'src', 'main', 'res')
    if os.path.isdir(res):
        for folder, px in [('mipmap-mdpi', 48), ('mipmap-hdpi', 72), ('mipmap-xhdpi', 96),
                           ('mipmap-xxhdpi', 144), ('mipmap-xxxhdpi', 192)]:
            icon = master_round.resize((px, px), Image.LANCZOS)
            for name in ('launcher_icon.png', 'ic_launcher.png'):
                p = os.path.join(res, folder, name)
                if os.path.exists(p) or name == 'launcher_icon.png':
                    save(icon, p)

    # iOS (must be opaque, full-bleed; iOS rounds the corners itself)
    iconset = os.path.join(base, 'ios', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
    contents = os.path.join(iconset, 'Contents.json')
    if os.path.exists(contents):
        with open(contents) as f:
            data = json.load(f)
        for entry in data.get('images', []):
            fn = entry.get('filename')
            if not fn:
                continue
            pts = float(entry['size'].split('x')[0])
            scale = float(entry['scale'].rstrip('x'))
            px = int(round(pts * scale))
            save(master_square.resize((px, px), Image.LANCZOS), os.path.join(iconset, fn), rgb=True)

    # Web
    web = os.path.join(base, 'web')
    if os.path.isdir(web):
        save(master_round.resize((192, 192), Image.LANCZOS), os.path.join(web, 'icons', 'Icon-192.png'))
        save(master_round.resize((512, 512), Image.LANCZOS), os.path.join(web, 'icons', 'Icon-512.png'))
        maskable = compose(1024, rounded=False, dark=dark, glyph_scale=0.78)
        save(maskable.resize((192, 192), Image.LANCZOS), os.path.join(web, 'icons', 'Icon-maskable-192.png'))
        save(maskable.resize((512, 512), Image.LANCZOS), os.path.join(web, 'icons', 'Icon-maskable-512.png'))
        save(master_round.resize((64, 64), Image.LANCZOS), os.path.join(web, 'favicon.png'))

    # iOS launch image (shown on the ink launch screen before Flutter starts)
    launch = os.path.join(base, 'ios', 'Runner', 'Assets.xcassets', 'LaunchImage.imageset')
    if os.path.isdir(launch):
        for fn, px in [('LaunchImage.png', 120), ('LaunchImage@2x.png', 240), ('LaunchImage@3x.png', 360)]:
            save(master_round.resize((px, px), Image.LANCZOS), os.path.join(launch, fn))

    # Android launch screen logo
    if os.path.isdir(res):
        # 288px in drawable-xxhdpi = 96dp on screen
        save(master_round.resize((288, 288), Image.LANCZOS), os.path.join(res, 'drawable-xxhdpi', 'launch_logo.png'))

    # macOS app icon set, if present
    mac = os.path.join(base, 'macos', 'Runner', 'Assets.xcassets', 'AppIcon.appiconset')
    if os.path.isdir(mac):
        for fn in os.listdir(mac):
            if fn.endswith('.png'):
                px = Image.open(os.path.join(mac, fn)).size[0]
                save(master_round.resize((px, px), Image.LANCZOS), os.path.join(mac, fn))


if __name__ == '__main__':
    generate('student_app', dark=False)
    generate('admin_app', dark=True)
