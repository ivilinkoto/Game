#!/usr/bin/env python3
"""Генерира иконките, логото и екрана при пускане от icon_mark.svg.

    python3 build_branding.py /път/до/Godot_v4.3-stable_linux.x86_64

SVG-то се растеризира със самия Godot (raster.gd), надписите се рисуват с Pillow
и шрифта Inter (SIL Open Font License).
"""
import os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
GODOT = sys.argv[1]
FONTS = os.environ.get("INTER_DIR", "/usr/share/fonts/opentype/inter/")
ORANGE = (242, 169, 59, 255)
WHITE = (240, 244, 250, 255)
GREY = (150, 165, 185, 255)


def raster(svg_text, out, size):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as f:
        f.write(svg_text)
    subprocess.run([GODOT, "--headless", "-s", os.path.join(HERE, "raster.gd"), "--", f.name, out, str(size)],
                   check=True, capture_output=True)
    os.unlink(f.name)


def wordmark(scale):
    big = ImageFont.truetype(FONTS + "InterDisplay-BlackItalic.otf", int(150 * scale))
    tag = ImageFont.truetype(FONTS + "Inter-SemiBold.otf", int(36 * scale))
    d = ImageDraw.Draw(Image.new("RGBA", (10, 10)))
    w1 = d.textlength("CARGO ", font=big)
    w2 = d.textlength("STATE", font=big)
    W, H = int(w1 + w2 + 20 * scale), int(250 * scale)
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    dr.text((0, 0), "CARGO ", font=big, fill=WHITE)
    dr.text((w1, 0), "STATE", font=big, fill=ORANGE)
    t = "ТРАНСПОРТЕН  СИМУЛАТОР"
    tw = dr.textlength(t, font=tag)
    y = int(190 * scale)
    dr.rectangle([int(6 * scale), y + int(20 * scale), W / 2 - tw / 2 - int(20 * scale), y + int(24 * scale)], fill=ORANGE)
    dr.rectangle([W / 2 + tw / 2 + int(20 * scale), y + int(20 * scale), W - int(10 * scale), y + int(24 * scale)], fill=ORANGE)
    dr.text((W / 2 - tw / 2, y), t, font=tag, fill=GREY)
    return im


def main():
    os.chdir(HERE)
    svg = open("icon_mark.svg", encoding="utf-8").read()
    defs_end = svg.index("</defs>") + len("</defs>")
    head = svg[:defs_end]
    body = svg[svg.index("  <!-- сянка -->"):svg.index("</svg>")]
    # Адаптивна иконка за Android: преден план (камионът в безопасната зона) и фон
    fg = head + '\n  <g transform="translate(256 262) scale(0.6) translate(-256 -250)">\n' + body + "  </g>\n</svg>\n"
    bg = head + '\n  <rect width="512" height="512" fill="url(#bg)"/>\n' \
        '  <path d="M206 330 L306 330 L470 512 L42 512 Z" fill="url(#road)" opacity="0.8"/>\n</svg>\n'
    raster(svg, "icon_192.png", 192)
    raster(svg, "icon_512.png", 512)
    raster(fg, "icon_fg_432.png", 432)
    raster(bg, "icon_bg_432.png", 432)
    big_icon = os.path.join(tempfile.gettempdir(), "cs_icon_1024.png")
    raster(svg, big_icon, 1024)
    icon = Image.open(big_icon).convert("RGBA")

    # Широко лого (менюто)
    wm = wordmark(1.0)
    ic = icon.resize((300, 300), Image.LANCZOS)
    logo = Image.new("RGBA", (340 + wm.width, 300), (0, 0, 0, 0))
    logo.alpha_composite(ic, (0, 0))
    logo.alpha_composite(wm, (340, (300 - wm.height) // 2 + 10))
    logo.save("logo.png")

    # Екран при пускане
    sp = Image.new("RGBA", (1280, 720), (12, 19, 29, 255))
    glow = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([340, 40, 940, 520], fill=(242, 169, 59, 60))
    sp.alpha_composite(glow.filter(ImageFilter.GaussianBlur(120)))
    sp.alpha_composite(icon.resize((280, 280), Image.LANCZOS), (500, 110))
    wm2 = wordmark(0.75)
    sp.alpha_composite(wm2, (640 - wm2.width // 2, 430))
    sp.convert("RGB").save("splash.png")


if __name__ == "__main__":
    main()
