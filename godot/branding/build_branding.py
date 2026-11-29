#!/usr/bin/env python3
"""Подготвя изображенията от Scenario (папка source/) за играта:

  source/icon_scenario.png        -> icon_1024/512/192.png (прозрачни ъгли),
                                     icon_bg_432.png + icon_fg_432.png (адаптивна иконка на Android)
  source/logo_scenario.png        -> logo.png (прозрачен фон)
  source/background_scenario.png  -> background.png (меню), splash.png (екран при пускане с логото)

    python3 build_branding.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
NAVY = (12, 19, 35, 255)


def rounded_mask(size, inset, radius, ss=4):
    m = Image.new("L", (size * ss, size * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        [inset * ss, inset * ss, (size - inset) * ss - 1, (size - inset) * ss - 1], radius * ss, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def icons():
    src = Image.open("source/icon_scenario.png").convert("RGBA").resize((1024, 1024), Image.LANCZOS)
    icon = src.copy()
    icon.putalpha(rounded_mask(1024, 6, 215))          # белите ъгли от генератора стават прозрачни
    icon.save("icon_1024.png")
    icon.resize((512, 512), Image.LANCZOS).save("icon_512.png")
    icon.resize((192, 192), Image.LANCZOS).save("icon_192.png")
    # Адаптивна иконка: телефонът показва само вътрешните ~66%, затова картината е 80% от слоя
    full = Image.new("RGBA", (1024, 1024), NAVY)
    full.alpha_composite(icon)
    bg = Image.new("RGBA", (432, 432), NAVY)
    sc = int(432 * 0.80)
    bg.alpha_composite(full.resize((sc, sc), Image.LANCZOS), ((432 - sc) // 2, (432 - sc) // 2))
    bg.convert("RGB").save("icon_bg_432.png")
    Image.new("RGBA", (432, 432), (0, 0, 0, 0)).save("icon_fg_432.png")


def logo():
    lg = np.asarray(Image.open("source/logo_scenario.png").convert("RGB")).astype(np.float32)
    edge = np.concatenate([lg[:20].reshape(-1, 3), lg[-20:].reshape(-1, 3),
                           lg[:, :20].reshape(-1, 3), lg[:, -20:].reshape(-1, 3)])
    bgc = np.median(edge, axis=0)                       # цветът на фона
    d = np.sqrt(((lg - bgc) ** 2).sum(axis=2))
    alpha = np.clip((d - 10.0) / 28.0, 0, 1)
    a3 = np.maximum(alpha[..., None], 1e-3)
    rgb = np.clip((lg - bgc * (1 - a3)) / a3, 0, 255)   # без примес на фона по ръбовете
    out = Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA")
    x0, y0, x1, y1 = Image.fromarray((alpha > 0.08).astype(np.uint8) * 255).getbbox()
    pad = 12
    out = out.crop((max(x0 - pad, 0), max(y0 - pad, 0), min(x1 + pad, out.width), min(y1 + pad, out.height)))
    out.save("logo.png")
    return out


def backgrounds(logo_img):
    back = Image.open("source/background_scenario.png").convert("RGBA")
    W, H = 1920, 1080
    bh = int(back.height * W / back.width)
    back = back.resize((W, bh), Image.LANCZOS).crop((0, (bh - H) // 2, W, (bh - H) // 2 + H))
    back.convert("RGB").save("background.png")
    grad = Image.new("L", (W, 1))
    for x in range(W):
        grad.putpixel((x, 0), int(max(0.0, 1 - x / (W * 0.62)) ** 1.4 * 170))
    shade = Image.new("RGBA", (W, H), (8, 12, 22, 255))
    shade.putalpha(grad.resize((W, H)))
    sp = back.copy()
    sp.alpha_composite(shade)
    lw = int(W * 0.40)
    lh = int(logo_img.height * lw / logo_img.width)
    sp.alpha_composite(logo_img.resize((lw, lh), Image.LANCZOS), (int(W * 0.05), (H - lh) // 2 - 40))
    sp.convert("RGB").save("splash.png")


if __name__ == "__main__":
    os.chdir(HERE)
    icons()
    backgrounds(logo())
