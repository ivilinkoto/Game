"""CARGO STATE – автошкола: салонът вътре (сградата отвън е тази на пощата, пребоядисана в играта).

    blender --background --python build_school.py -- <изходна папка>

Резултат: school_interior.glb (същите правила като build_dorm.py):
  Dorm                 – всичко видимо
  *-convcolonly        – невидими кутии за удари
Координати: Godot +Z (входът) = Blender -Y, подът е Z = 0.

Вътре: рецепция вляво от входа, класна стая (чинове, бяла дъска, телевизор, учителска маса),
табла с пътни знаци, симулатор с кормило и три екрана, пейка за чакащите.
"""
import os, sys

_here = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(_here, "build_dorm.py"), encoding="utf-8").read()
exec(_src.split('build("exterior", exterior)')[0])


def school_materials():
    dm_materials()
    mat("ScRed", (0.78, 0.1, 0.08), 0.0, 0.45)
    mat("ScGrey", (0.16, 0.17, 0.2), 0.0, 0.6)
    mat("ScWall", (0.9, 0.9, 0.9), 0.0, 0.8)
    mat("ScBoard", (0.96, 0.97, 0.97), 0.0, 0.15)
    mat("ScWhite", (0.97, 0.97, 0.97), 0.0, 0.5)
    mat("ScBlue", (0.08, 0.32, 0.75), 0.0, 0.5)
    mat("ScYellow", (0.98, 0.78, 0.1), 0.0, 0.5)
    mat("ScChair", (0.2, 0.24, 0.3), 0.0, 0.6)
    mat("ScMarker", (0.1, 0.2, 0.6), 0.0, 0.6)


def sign_disc(x, y, z, kind):
    """Пътен знак на лявата стена (гледа към +X): забрана, задължителен, предупреждение, информация."""
    if kind == "ban":
        cyl(0.34, 0.03, (x + 0.02, y, z), "X", MATS["ScRed"], verts=28)
        cyl(0.26, 0.03, (x + 0.04, y, z), "X", MATS["ScWhite"], verts=28)
        B(x + 0.05, x + 0.06, y - 0.17, y + 0.17, z - 0.04, z + 0.04, "DmBlack")
    elif kind == "must":
        cyl(0.34, 0.03, (x + 0.02, y, z), "X", MATS["ScBlue"], verts=28)
        B(x + 0.04, x + 0.05, y - 0.04, y + 0.04, z - 0.2, z + 0.12, "ScWhite")
        B(x + 0.04, x + 0.05, y - 0.12, y + 0.12, z + 0.08, z + 0.14, "ScWhite")
    elif kind == "warn":
        # триъгълник от ленти (червен кант, бяло поле)
        B(x + 0.02, x + 0.04, y - 0.36, y + 0.36, z - 0.3, z - 0.22, "ScRed")
        for k in range(8):
            w = 0.36 * (1.0 - (k + 1) / 9.0)
            B(x + 0.02, x + 0.04, y - w, y + w, z - 0.22 + k * 0.07, z - 0.15 + k * 0.07, "ScWhite" if 0 < k < 6 else "ScRed")
        B(x + 0.045, x + 0.055, y - 0.03, y + 0.03, z - 0.14, z + 0.12, "DmBlack")
    else:
        B(x + 0.02, x + 0.04, y - 0.32, y + 0.32, z - 0.32, z + 0.32, "ScBlue")
        B(x + 0.045, x + 0.055, y - 0.12, y + 0.12, z - 0.18, z + 0.2, "ScWhite")


def chair(x, y, face):
    """Стол; face = посока на погледа по Y (+1 = към дъската)."""
    B(x - 0.22, x + 0.22, y - 0.2, y + 0.2, 0.43, 0.47, "ScChair")
    yb = y - face * 0.2
    B(x - 0.22, x + 0.22, *sorted((yb, yb - face * 0.04)), 0.47, 0.9, "ScChair")
    for dx in (-0.19, 0.19):
        for dy in (-0.17, 0.17):
            B(x + dx - 0.015, x + dx + 0.015, y + dy - 0.015, y + dy + 0.015, 0.0, 0.43, "DmSteel")


def school_interior():
    IW, ID, IH = 20.0, 12.0, 3.6
    x0, x1, y0, y1 = -IW / 2, IW / 2, -ID / 2, ID / 2
    t = 0.2
    B(x0, x1, y0, y1, -0.1, 0.0, "DmTile")
    B(x0, x1, y0, y1, IH, IH + 0.1, "DmCeil")
    B(x0 - t, x1 + t, y1, y1 + t, 0, IH, "ScWall")
    B(x0 - t, x0, y0, y1, 0, IH, "ScWall")
    B(x1, x1 + t, y0, y1, 0, IH, "ScWall")
    B(x0 - t, -1.6, y0 - t, y0, 0, IH, "ScWall")
    B(1.6, x1 + t, y0 - t, y0, 0, IH, "ScWall")
    B(-1.6, 1.6, y0 - t, y0, 2.8, IH, "ScWall")
    B(-1.5, 1.5, y0 - 0.12, y0 - 0.08, 0.0, 2.8, "DmGlass")
    B(-1.6, 1.6, y0 - 0.25, y0 - 0.21, 0.0, 2.8, "DmSky")
    for (xa, xb) in ((x0 + 0.5, -2.5), (2.5, x1 - 0.5)):
        B(xa, xb, y0 - 0.06, y0 - 0.02, 0.7, 3.0, "DmSky")
    # червена лента и тъмен цокъл по стените
    for (a, b_, c, d) in ((x0, x1, y1 - 0.03, y1), (x0, x0 + 0.03, y0, y1), (x1 - 0.03, x1, y0, y1)):
        B(a, b_, c, d, 2.75, 2.95, "ScRed")
        B(a, b_, c, d, 0.0, 0.12, "ScGrey")
    # ---- рецепцията вляво от входа (плотът гледа към входа)
    ry0, ry1 = -2.7, -2.1
    B(-9.0, -4.6, ry0, ry1, 0.0, 1.05, "ScRed")
    B(-9.1, -4.5, ry0 - 0.1, ry1, 1.05, 1.12, "DmLightWood")
    B(-4.6, -4.0, ry0, 0.0, 0.0, 1.05, "ScRed")            # страничното крило
    B(-4.7, -3.9, ry0 - 0.1, 0.0, 1.05, 1.12, "DmLightWood")
    B(-9.0, -4.6, ry0 + 0.05, ry1 - 0.05, 1.12, 1.16, "ScGrey")
    B(-5.6, -5.0, -1.9, -1.8, 1.12, 1.5, "DmScreen")       # мониторът на служителката (встрани от нея)
    B(-5.35, -5.25, -1.85, -1.75, 1.05, 1.12, "DmBlack")
    B(-8.6, -8.0, -2.4, -2.2, 1.12, 1.18, "ScWhite")       # листовки
    # стол зад плота
    chair(-6.9, -1.2, -1)
    # табло зад рецепцията с логото
    B(x0 + 0.02, x0 + 0.05, -3.5, 0.5, 1.4, 2.6, "ScGrey")
    B(x0 + 0.05, x0 + 0.07, -3.3, 0.3, 1.9, 2.1, "ScRed")
    # ---- пътните знаци по лявата стена (зад класа)
    for k, kind in enumerate(("ban", "warn", "must", "info", "ban", "warn")):
        sign_disc(x0, 1.0 + k * 0.82, 1.9, kind)
    # ---- класната стая (дясната половина), чиновете гледат към задната стена
    B(1.0, 8.0, y1 - 0.05, y1 - 0.02, 0.9, 2.4, "ScBoard")             # бялата дъска
    B(0.95, 8.05, y1 - 0.07, y1 - 0.02, 0.85, 0.9, "DmMetal")
    B(0.95, 8.05, y1 - 0.07, y1 - 0.02, 2.4, 2.45, "DmMetal")
    B(1.0, 8.0, y1 - 0.15, y1 - 0.05, 0.86, 0.89, "DmMetal")           # рафтче за маркерите
    B(2.0, 2.6, y1 - 0.06, y1 - 0.05, 1.6, 1.62, "ScMarker")           # „надпис“ – схема на кръстовище
    B(2.28, 2.32, y1 - 0.06, y1 - 0.05, 1.2, 2.1, "ScMarker")
    B(4.0, 6.5, y1 - 0.06, y1 - 0.05, 1.5, 1.53, "ScRed")
    B(5.2, 5.24, y1 - 0.06, y1 - 0.05, 1.1, 2.0, "ScRed")
    B(8.6, 9.8, y1 - 0.12, y1 - 0.04, 1.5, 2.2, "DmBlack")             # телевизор
    B(8.65, 9.75, y1 - 0.13, y1 - 0.12, 1.55, 2.15, "DmScreen")
    # учителска маса
    B(3.2, 5.8, 3.6, 4.4, 0.72, 0.77, "DmWood")
    for (xx, yy) in ((3.25, 3.65), (5.7, 3.65), (3.25, 4.3), (5.7, 4.3)):
        B(xx, xx + 0.05, yy, yy + 0.05, 0.0, 0.72, "DmMetal")
    B(4.2, 4.8, 3.9, 4.2, 0.77, 0.79, "DmBlack")                         # лаптоп
    B(4.2, 4.8, 4.18, 4.2, 0.79, 1.15, "DmScreen")
    chair(4.5, 4.9, -1)
    # чинове: 3 реда по 3, с по два стола
    for row in range(3):
        yy = 1.6 - row * 1.7
        for c_ in range(3):
            xx = 2.0 + c_ * 2.6
            B(xx - 1.0, xx + 1.0, yy, yy + 0.5, 0.72, 0.76, "DmLightWood")
            for dx in (-0.95, 0.9):
                B(xx + dx, xx + dx + 0.05, yy + 0.02, yy + 0.48, 0.0, 0.72, "DmSteel")
            for dx in (-0.5, 0.5):
                chair(xx + dx, yy - 0.35, 1)
            B(xx - 0.7, xx - 0.3, yy + 0.1, yy + 0.38, 0.76, 0.78, "ScWhite")  # тест на чина
    # ---- симулатор (задния ляв ъгъл): седалка, кормило, три екрана
    sx, sy = -6.5, 4.2
    B(sx - 1.0, sx + 1.0, sy - 1.0, sy + 0.6, 0.0, 0.25, "ScGrey")
    B(sx - 0.3, sx + 0.3, sy - 0.75, sy - 0.2, 0.25, 0.7, "ScChair")
    B(sx - 0.3, sx + 0.3, sy - 0.8, sy - 0.7, 0.7, 1.3, "ScChair")
    B(sx - 0.05, sx + 0.05, sy - 0.05, sy + 0.25, 0.25, 0.95, "DmBlack")
    cyl(0.2, 0.04, (sx, sy + 0.0, 1.0), "Y", MATS["DmBlack"], verts=20)
    for (dx, rot) in ((-1.05, 0), (0.0, 0), (1.05, 0)):
        B(sx + dx - 0.5, sx + dx + 0.5, sy + 0.55, sy + 0.6, 1.05, 1.65, "DmBlack")
        B(sx + dx - 0.46, sx + dx + 0.46, sy + 0.54, sy + 0.55, 1.09, 1.61, "DmScreen")
    B(sx - 0.05, sx + 0.05, sy + 0.6, sy + 0.7, 0.25, 1.1, "DmMetal")
    # пейка за чакащите до входа (вдясно) и растения
    B(3.0, 6.0, y0 + 0.4, y0 + 0.9, 0.0, 0.45, "ScGrey")
    B(3.0, 6.0, y0 + 0.4, y0 + 0.5, 0.45, 0.9, "ScGrey")
    for p in ((-9.2, y0 + 0.8), (9.2, y0 + 0.8), (9.2, 3.0), (-9.2, y1 - 0.6)):
        plant(*p)
    # лампи
    for x in (-6, 0, 6):
        for y in (-3, 2.5):
            B(x - 0.8, x + 0.8, y - 0.3, y + 0.3, IH - 0.03, IH, "DmLight")
    col("Floor", x0 - t, x1 + t, y0 - t, y1 + t, -0.4, 0.0)
    col("W", x0 - t, x1 + t, y1, y1 + t, 0, IH)
    col("W", x0 - t, x0, y0, y1, 0, IH)
    col("W", x1, x1 + t, y0, y1, 0, IH)
    col("W", x0 - t, x1 + t, y0 - t, y0, 0, IH)
    col("Desk", -9.1, -4.5, ry0 - 0.1, ry1, 0, 1.2)
    col("DeskSide", -4.7, -3.9, ry0 - 0.1, 0.0, 0, 1.2)
    col("Teacher", 3.2, 5.8, 3.6, 4.4, 0, 0.8)
    for row in range(3):
        yy = 1.6 - row * 1.7
        col("Desks", 0.9, 8.3, yy - 0.6, yy + 0.5, 0, 0.8)
    col("Sim", sx - 1.0, sx + 1.0, sy - 1.0, sy + 0.7, 0, 1.0)
    col("Bench", 3.0, 6.0, y0 + 0.4, y0 + 0.9, 0, 0.9)
    col("Ceil", x0, x1, y0, y1, IH, IH + 0.1)


reset_scene()
school_materials()
PARTS.clear()
COLS.clear()
school_interior()
join("Dorm", PARTS)
export(os.path.join(OUT, "school_interior.glb"), ["Dorm"] + COLS)
print("автошкола: %d стени" % len(bpy.data.objects["Dorm"].data.polygons))
print("ГОТОВО")
