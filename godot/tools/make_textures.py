#!/usr/bin/env python3
"""Текстури за картата (трева, асфалт, фасади, покриви…), генерирани процедурно.
    python3 tools/make_textures.py
Резултатът е в world/tex/. Всички са безшевни (повтарят се без видим ръб)."""
import os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "world", "tex")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def tile_noise(size, scale, octaves=4):
    """Безшевен шум: сума от периодични синусоиди с случайни фази (тайлва перфектно)."""
    y, x = np.mgrid[0:size, 0:size] / size * 2 * np.pi
    out = np.zeros((size, size))
    amp = 1.0
    for o in range(octaves):
        f = scale * (2 ** o)
        for _ in range(6):
            kx, ky = rng.integers(-f, f + 1, 2)
            if kx == 0 and ky == 0:
                continue
            out += amp * np.sin(kx * x + ky * y + rng.uniform(0, 2 * np.pi))
        amp *= 0.5
    out -= out.min()
    return out / out.max()


def grain(size, strength):
    g = rng.normal(0, strength, (size, size))
    return g


def save(arr, name):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name))


def grass():
    s = 512
    n = tile_noise(s, 2) * 0.6 + tile_noise(s, 8) * 0.4
    base = np.array([72, 112, 48])
    var = np.array([40, 34, 18])
    img = base + (n[..., None] - 0.5) * var * 2 + grain(s, 10)[..., None]
    save(img, "grass.png")


def asphalt():
    s = 512
    n = tile_noise(s, 4) * 0.5 + tile_noise(s, 16) * 0.5
    img = 58 + (n - 0.5) * 18 + grain(s, 9)
    img = np.repeat(img[..., None], 3, axis=2) + np.array([0, 0, 3])
    # редки по-светли камъчета
    pts = rng.integers(0, s, (2500, 2))
    for (y, x) in pts:
        img[y, x] += 40
    save(img, "asphalt.png")


def concrete():
    s = 256
    n = tile_noise(s, 3)
    img = 150 + (n - 0.5) * 30 + grain(s, 6)
    img = np.repeat(img[..., None], 3, axis=2) + np.array([2, 0, -4])
    for i in range(0, s, 128):                      # фуги на плочите
        img[i:i + 2, :, :] -= 40
        img[:, i:i + 2, :] -= 40
    save(img, "concrete.png")


def facade(name, wall, window, size_px=256, floors=2, cols=2, balcony=False, lit=0.35, frame=(230, 230, 225)):
    """Фасада: 'floors' етажа × 'cols' прозореца. Плюс карта на светещите прозорци за нощта."""
    s = size_px
    im = Image.new("RGB", (s, s), wall)
    em = Image.new("RGB", (s, s), (0, 0, 0))
    d, de = ImageDraw.Draw(im), ImageDraw.Draw(em)
    ch, cw = s // floors, s // cols
    for fy in range(floors):
        for cx in range(cols):
            x0, y0 = cx * cw + cw * 0.22, fy * ch + ch * 0.28
            x1, y1 = cx * cw + cw * 0.78, fy * ch + ch * 0.78
            d.rectangle([x0 - 3, y0 - 3, x1 + 3, y1 + 3], fill=frame)
            d.rectangle([x0, y0, x1, y1], fill=window)
            d.line([(x0 + x1) / 2, y0, (x0 + x1) / 2, y1], fill=frame, width=3)
            if random.random() < lit:
                warm = random.choice([(255, 214, 140), (255, 236, 190), (220, 230, 255)])
                de.rectangle([x0, y0, x1, y1], fill=warm)
            if balcony:
                d.rectangle([cx * cw + cw * 0.12, y1 + 6, cx * cw + cw * 0.88, y1 + ch * 0.16], fill=(200, 200, 195))
                d.line([cx * cw + cw * 0.12, y1 + 6, cx * cw + cw * 0.88, y1 + 6], fill=(120, 120, 120), width=2)
        d.line([0, fy * ch, s, fy * ch], fill=tuple(int(c * 0.82) for c in wall), width=2)   # плочи между етажите
    arr = np.asarray(im).astype(np.float32) + grain(s, 5)[..., None]
    save(arr, name + ".png")
    em.save(os.path.join(OUT, name + "_lit.png"))


def corrugated():
    s = 256
    x = np.arange(s)
    rib = (np.sin(x / s * 2 * np.pi * 16) * 0.5 + 0.5)
    img = 150 + rib[None, :] * 50 + grain(s, 4)
    img = np.repeat(img[..., None], 3, axis=2) * np.array([0.92, 0.96, 1.0])
    save(img, "warehouse.png")


def roof():
    s = 256
    n = tile_noise(s, 3)
    img = 95 + (n - 0.5) * 25 + grain(s, 8)
    img = np.repeat(img[..., None], 3, axis=2) + np.array([0, -2, -6])
    save(img, "roof.png")


def tiles_roof():
    s = 256
    img = np.zeros((s, s, 3))
    for y in range(s):
        row = (y // 16)
        for x in range(s):
            off = 16 if row % 2 else 0
            u = ((x + off) % 32) / 32
            v = (y % 16) / 16
            shade = 0.75 + 0.25 * np.cos((u - 0.5) * np.pi) * (1 - v * 0.4)
            img[y, x] = np.array([168, 70, 45]) * shade
    img += grain(s, 6)[..., None]
    save(img, "roof_tiles.png")


def rock():
    s = 512
    n = tile_noise(s, 3) * 0.6 + tile_noise(s, 12) * 0.4
    img = 110 + (n - 0.5) * 70 + grain(s, 10)
    img = np.repeat(img[..., None], 3, axis=2) * np.array([1.0, 0.97, 0.9])
    save(img, "rock.png")


random.seed(3)
grass(); asphalt(); concrete(); corrugated(); roof(); tiles_roof(); rock()
facade("panel", (196, 192, 182), (55, 70, 85), floors=2, cols=2, balcony=True, lit=0.4)
facade("office", (150, 165, 180), (40, 70, 100), floors=3, cols=3, lit=0.5, frame=(170, 180, 190))
facade("house", (225, 200, 150), (60, 70, 80), floors=2, cols=2, lit=0.45, frame=(245, 240, 230))
facade("house2", (190, 210, 200), (60, 70, 80), floors=2, cols=2, lit=0.45, frame=(250, 250, 245))
print("ok", sorted(os.listdir(OUT)))
