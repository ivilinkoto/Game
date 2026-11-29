#!/usr/bin/env python3
"""Текстури за кабината: табло с уреди, бутони, кожа, пластмаса, плат…
    python3 models/src/make_interior_textures.py   → models/tex/*.png"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tex")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(3)
FONT = "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf"
FONT_B = "/usr/share/fonts/opentype/inter/Inter-Bold.otf"


def font(size, bold=False):
    return ImageFont.truetype(FONT_B if bold else FONT, size)


def tile_noise(size, scale, octaves=3):
    y, x = np.mgrid[0:size, 0:size] / size * 2 * np.pi
    out = np.zeros((size, size))
    amp = 1.0
    for o in range(octaves):
        f = scale * (2 ** o)
        for _ in range(8):
            kx, ky = rng.integers(-f, f + 1, 2)
            if kx == 0 and ky == 0:
                continue
            out += amp * np.sin(kx * x + ky * y + rng.uniform(0, 2 * np.pi))
        amp *= 0.5
    out -= out.min()
    return out / out.max()


def save(arr, name):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name))


def leather():
    """Кожа: клетъчен шум (Уорли) върху мрежа от разместени точки – повтаря се без шев."""
    s, cells = 512, 40
    cs = s / cells
    jitter = rng.uniform(0.15, 0.85, (cells, cells, 2))
    yy, xx = np.mgrid[0:s, 0:s] + 0.5
    ci, cj = (xx // cs).astype(int), (yy // cs).astype(int)
    d1 = np.full((s, s), 1e9)
    d2 = np.full((s, s), 1e9)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            ni, nj = (ci + di) % cells, (cj + dj) % cells
            px = (ci + di + jitter[nj, ni, 0]) * cs
            py = (cj + dj + jitter[nj, ni, 1]) * cs
            d = np.hypot(xx - px, yy - py)
            d2 = np.where(d < d1, d1, np.minimum(d2, d))
            d1 = np.minimum(d1, d)
    edge = np.clip((d2 - d1) / 3.0, 0, 1)
    base = 30 + edge * 16 + tile_noise(s, 2) * 6
    save(np.dstack([base, base * 0.98, base * 0.96]), "leather.png")


def plastic():
    s = 512
    n = tile_noise(s, 24, 2)
    base = 38 + n * 10 + rng.normal(0, 3, (s, s))
    save(np.dstack([base, base, base * 1.04]), "plastic.png")


def fabric():
    s = 256
    yy, xx = np.mgrid[0:s, 0:s]
    weave = (np.sin(xx * np.pi / 2) * np.sin(yy * np.pi / 2)) * 6
    base = 34 + weave + rng.normal(0, 4, (s, s)) + tile_noise(s, 3) * 8
    save(np.dstack([base * 0.95, base, base * 1.12]), "fabric.png")


def liner():
    s = 256
    base = 150 + tile_noise(s, 6) * 12 + rng.normal(0, 4, (s, s))
    save(np.dstack([base, base * 0.98, base * 0.94]), "liner.png")


def floor():
    s = 256
    img = np.full((s, s), 28.0)
    for y in range(0, s, 32):
        for x in range(0, s, 32):
            ox = 16 if (y // 32) % 2 else 0
            yy, xx = np.mgrid[0:s, 0:s]
    yy, xx = np.mgrid[0:s, 0:s]
    a = ((xx + yy) % 32 < 12) & ((xx - yy) % 32 < 12)
    img += a * 18 + rng.normal(0, 3, (s, s))
    save(np.dstack([img, img, img]), "floor.png")


def cluster():
    W, H = 1024, 400
    im = Image.new("RGB", (W, H), (8, 10, 14))
    d = ImageDraw.Draw(im)
    # рамка и фон
    d.rounded_rectangle([6, 6, W - 6, H - 6], 40, outline=(60, 64, 72), width=6, fill=(10, 12, 16))
    def dial(cx, cy, r, vmax, step, label, unit, red_from=None):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(14, 17, 22), outline=(90, 95, 105), width=5)
        d.ellipse([cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10], outline=(40, 44, 52), width=2)
        a0, a1 = 225, -45
        for k in range(0, vmax + 1, step // 2):
            t = k / vmax
            a = math.radians(a0 + (a1 - a0) * t)
            big = k % step == 0
            r1 = r - 18
            r2 = r - (42 if big else 30)
            col = (230, 70, 50) if red_from and k >= red_from else (230, 232, 236)
            d.line([cx + math.cos(a) * r1, cy - math.sin(a) * r1, cx + math.cos(a) * r2, cy - math.sin(a) * r2],
                   fill=col, width=5 if big else 3)
            if big:
                txt = str(k // (100 if unit == "x100 об/мин" else 1))
                f = font(26, True)
                tw = d.textlength(txt, font=f)
                rr = r - 70
                d.text((cx + math.cos(a) * rr - tw / 2, cy - math.sin(a) * rr - 15), txt, font=f, fill=col)
        f2 = font(20)
        tw = d.textlength(unit, font=f2)
        d.text((cx - tw / 2, cy + r * 0.52), unit, font=f2, fill=(150, 160, 175))
        d.ellipse([cx - 14, cy - 14, cx + 14, cy + 14], fill=(50, 54, 62))
    dial(200, 200, 180, 120, 20, "", "км/ч")
    dial(W - 200, 200, 180, 2500, 500, "", "x100 об/мин", red_from=2000)
    # среден дисплей
    d.rounded_rectangle([400, 60, 624, 340], 18, fill=(4, 14, 26), outline=(40, 90, 140), width=3)
    f = font(30, True)
    d.text((512 - d.textlength("CARGO", font=f) / 2, 80), "CARGO", font=f, fill=(242, 169, 59))
    d.text((512 - d.textlength("STATE", font=f) / 2, 112), "STATE", font=f, fill=(230, 235, 240))
    f3 = font(22)
    rows = (("Гориво", 0.8), ("AdBlue", 0.7), ("Масло", "92 °C"), ("Въздух", "8.4 bar"))
    for i, (k, v) in enumerate(rows):
        y = 170 + i * 38
        d.text((418, y), k, font=f3, fill=(140, 170, 200))
        if isinstance(v, float):
            for j in range(8):
                on = j < int(v * 8)
                d.rectangle([520 + j * 11, y + 6, 527 + j * 11, y + 22], fill=(120, 220, 140) if on else (40, 50, 60))
        else:
            d.text((606 - d.textlength(v, font=f3), y), v, font=f3, fill=(220, 230, 240))
    # контролни лампи
    for i, col in enumerate(((60, 200, 90), (240, 170, 40), (60, 140, 240), (230, 70, 50), (60, 200, 90))):
        x = 330 + i * 92
        d.ellipse([x - 9, 360 - 9, x + 9, 360 + 9], fill=tuple(int(c * 0.45) for c in col))
    im.save(os.path.join(OUT, "cluster.png"))


def switches():
    W, H = 512, 320
    im = Image.new("RGB", (W, H), (24, 26, 30))
    d = ImageDraw.Draw(im)
    labels = ["ФАР", "МЪГЛА", "AUX", "РЕТ", "ESP", "ASR", "КЛИМА", "СЕДЛО"]
    for i in range(8):
        x = 18 + (i % 4) * 124
        y = 20 + (i // 4) * 150
        d.rounded_rectangle([x, y, x + 106, y + 120], 14, fill=(36, 38, 44), outline=(70, 74, 82), width=3)
        d.rounded_rectangle([x + 40, y + 14, x + 66, y + 22], 3, fill=(240, 160, 40) if i in (0, 4) else (70, 70, 74))
        f = font(22, True)
        d.text((x + 53 - d.textlength(labels[i], font=f) / 2, y + 70), labels[i], font=f, fill=(210, 214, 220))
    im.save(os.path.join(OUT, "switches.png"))


def wheel_buttons():
    W, H = 256, 128
    im = Image.new("RGB", (W, H), (22, 23, 26))
    d = ImageDraw.Draw(im)
    for i in range(4):
        x = 14 + (i % 2) * 120
        y = 12 + (i // 2) * 58
        d.rounded_rectangle([x, y, x + 106, y + 48], 12, fill=(40, 42, 48), outline=(80, 84, 92), width=3)
        sym = ["+", "−", "◄", "►"][i]
        f = font(30, True)
        d.text((x + 53 - d.textlength(sym, font=f) / 2, y + 4), sym, font=f, fill=(220, 224, 230))
    im.save(os.path.join(OUT, "wheel_buttons.png"))


def tacho():
    W, H = 512, 128
    im = Image.new("RGB", (W, H), (20, 22, 26))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([16, 20, 300, 108], 8, fill=(10, 30, 18), outline=(60, 70, 64), width=3)
    f = font(34, True)
    d.text((30, 38), "08:42  ▶ 2", font=f, fill=(120, 240, 150))
    for i in range(4):
        d.rounded_rectangle([320 + i * 46, 46, 356 + i * 46, 82], 6, fill=(50, 52, 58))
    d.rectangle([20, 112, 300, 116], fill=(60, 60, 60))
    im.save(os.path.join(OUT, "tacho.png"))


leather(); plastic(); fabric(); liner(); floor(); cluster(); switches(); wheel_buttons(); tacho()
print(sorted(os.listdir(OUT)))
