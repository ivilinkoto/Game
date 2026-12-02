"""CARGO STATE – поща: сграда отвън и салон вътре.

    blender --background --python build_post.py -- <изходна папка>

Резултат: post_exterior.glb, post_interior.glb (същите правила като build_dorm.py):
  Dorm                 – всичко видимо
  *-convcolonly        – невидими кутии за удари
Координати: Godot +Z (лицето/входа) = Blender -Y, подът е Z = 0.
"""
import os, sys

_here = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(_here, "build_dorm.py"), encoding="utf-8").read()
exec(_src.split('build("exterior", exterior)')[0])

PW, PD, PH = 24.0, 16.0, 6.0


def post_materials():
    dm_materials()
    mat("PoYellow", (0.97, 0.72, 0.08), 0.0, 0.45)
    mat("PoNavy", (0.08, 0.16, 0.36), 0.0, 0.5)
    mat("PoWall", (0.82, 0.83, 0.84), 0.0, 0.8)
    mat("PoBox", (0.66, 0.5, 0.32), 0.0, 0.85)
    mat("PoTape", (0.85, 0.75, 0.55), 0.0, 0.6)


# ---------------------------------------------------------------- отвън

def post_exterior():
    y0, y1 = -PD / 2, PD / 2
    B(-PW / 2, PW / 2, y0, y1, 0.4, PH, "PoWall")
    B(-PW / 2 - 0.1, PW / 2 + 0.1, y0 - 0.1, y1 + 0.1, 0.0, 0.5, "DmBase")
    # покрив и фирмена лента (жълто + тъмносиньо)
    B(-PW / 2 - 0.3, PW / 2 + 0.3, y0 - 0.3, y1 + 0.3, PH, PH + 0.25, "DmRoof")
    B(-PW / 2 - 0.05, PW / 2 + 0.05, y0 - 0.12, y0 - 0.02, PH - 1.6, PH - 0.2, "PoYellow")
    B(-PW / 2 - 0.05, PW / 2 + 0.05, y0 - 0.14, y0 - 0.02, PH - 0.2, PH, "PoNavy")
    B(-PW / 2 - 0.05, PW / 2 + 0.05, y0 - 0.14, y0 - 0.02, PH - 1.75, PH - 1.6, "PoNavy")
    # плик (знак) на лентата вляво – надписът е в играта
    B(-10.2, -7.8, y0 - 0.2, y0 - 0.14, PH - 1.45, PH - 0.35, "DmSheet")
    B(-10.15, -7.85, y0 - 0.22, y0 - 0.2, PH - 0.95, PH - 0.85, "PoNavy")
    # витрини отпред (големи стъкла с рамки) и вход по средата
    for (xa, xb) in ((-11.0, -2.2), (2.2, 11.0)):
        B(xa, xb, y0 - 0.06, y0 - 0.02, 0.7, 3.6, "DmWinLit")
        B(xa - 0.12, xb + 0.12, y0 - 0.12, y0 - 0.02, 3.6, 3.75, "PoNavy")
        B(xa - 0.12, xb + 0.12, y0 - 0.12, y0 - 0.02, 0.55, 0.7, "PoNavy")
        n = int((xb - xa) / 2.2)
        for k in range(n + 1):
            x = xa + k * (xb - xa) / n
            B(x - 0.05, x + 0.05, y0 - 0.12, y0 - 0.02, 0.7, 3.6, "PoNavy")
    B(-1.5, 1.5, y0 - 0.06, y0 - 0.02, 0.15, 2.8, "DmGlass")
    for x in (-1.6, -0.05, 1.5):
        B(x, x + 0.1, y0 - 0.14, y0 - 0.02, 0.15, 2.8, "DmMetal")
    B(-1.6, 1.6, y0 - 0.14, y0 - 0.02, 2.8, 2.95, "DmMetal")
    # козирка и стъпала
    B(-3.2, 3.2, y0 - 2.4, y0, 3.9, 4.1, "PoNavy")
    B(-3.0, 3.0, y0 - 2.3, y0 - 2.2, 3.7, 3.9, "PoYellow")
    B(-2.6, 2.6, y0 - 1.6, y0, 0.0, 0.15, "DmBase")
    # пощенска кутия отпред
    B(4.0, 4.6, y0 - 1.6, y0 - 1.2, 0.0, 1.0, "PoYellow")
    B(3.95, 4.65, y0 - 1.65, y0 - 1.15, 1.0, 1.1, "PoNavy")
    B(4.1, 4.5, y0 - 1.66, y0 - 1.64, 0.75, 0.82, "DmBlack")
    # отстрани: рампа за товарене с ролетна врата
    x = PW / 2
    B(x - 0.02, x + 0.03, -3.5, 3.5, 1.0, 4.4, "DmMetal")
    for k in range(12):
        z = 1.05 + k * 0.28
        B(x + 0.03, x + 0.06, -3.4, 3.4, z, z + 0.22, "PoWall")
    B(x, x + 2.5, -4.0, 4.0, 0.0, 1.0, "DmBase")
    B(x - 0.1, x + 2.6, -4.2, 4.2, 4.6, 4.8, "PoNavy")
    # отзад и отстрани – малки прозорци
    for k in range(5):
        xx = -9.0 + k * 4.5
        B(xx - 0.8, xx + 0.8, y1, y1 + 0.04, 2.0, 3.4, "DmGlass")
    for yy in (-4.0, 0.0, 4.0):
        B(-PW / 2 - 0.04, -PW / 2, yy - 0.8, yy + 0.8, 2.0, 3.4, "DmGlass")
    # климатици на покрива
    for xx in (-6.0, 0.0, 6.0):
        B(xx - 0.8, xx + 0.8, 2.0, 3.4, PH + 0.25, PH + 1.2, "DmMetal")
    col("Body", -PW / 2, PW / 2, y0, y1, 0, PH + 0.3)
    col("Dock", x, x + 2.5, -4.0, 4.0, 0, 1.0)
    col("Box", 3.95, 4.65, y0 - 1.65, y0 - 1.15, 0, 1.1)


# ---------------------------------------------------------------- вътре

def parcels(x0, x1, y, z, depth=0.5):
    """Редица кашони върху рафт."""
    x = x0
    while x < x1 - 0.3:
        w = rnd.uniform(0.3, 0.55)
        h = rnd.uniform(0.22, 0.45)
        B(x, min(x + w, x1), y - depth / 2, y + depth / 2 - rnd.uniform(0, 0.15), z, z + h, "PoBox")
        B(x + 0.02, min(x + w, x1) - 0.02, y - depth / 2 - 0.005, y - depth / 2, z + h * 0.45, z + h * 0.55, "PoTape")
        x += w + 0.04


def post_interior():
    IW, ID, IH = 20.0, 12.0, 3.6
    x0, x1, y0, y1 = -IW / 2, IW / 2, -ID / 2, ID / 2
    t = 0.2
    B(x0, x1, y0, y1, -0.1, 0.0, "DmTile")
    B(x0, x1, y0, y1, IH, IH + 0.1, "DmCeil")
    B(x0 - t, x1 + t, y1, y1 + t, 0, IH, "PoWall")
    B(x0 - t, x0, y0, y1, 0, IH, "PoWall")
    B(x1, x1 + t, y0, y1, 0, IH, "PoWall")
    B(x0 - t, -1.6, y0 - t, y0, 0, IH, "PoWall")
    B(1.6, x1 + t, y0 - t, y0, 0, IH, "PoWall")
    B(-1.6, 1.6, y0 - t, y0, 2.8, IH, "PoWall")
    B(-1.5, 1.5, y0 - 0.12, y0 - 0.08, 0.0, 2.8, "DmGlass")
    B(-1.6, 1.6, y0 - 0.25, y0 - 0.21, 0.0, 2.8, "DmSky")
    for (xa, xb) in ((x0 + 0.5, -2.5), (2.5, x1 - 0.5)):
        B(xa, xb, y0 - 0.06, y0 - 0.02, 0.7, 3.0, "DmSky")
    # жълта лента по стените
    for (a, b_, c, d) in ((x0, x1, y1 - 0.03, y1), (x0, x0 + 0.03, y0, y1), (x1 - 0.03, x1, y0, y1)):
        B(a, b_, c, d, 2.7, 2.95, "PoYellow")
        B(a, b_, c, d, 0.0, 0.12, "PoNavy")
    # гишетата: плот през салона + стъкла + номера
    cy = 1.2
    B(x0 + 2.0, x1 - 4.0, cy - 0.35, cy + 0.35, 0.0, 1.05, "PoNavy")
    B(x0 + 1.95, x1 - 3.95, cy - 0.45, cy + 0.4, 1.05, 1.12, "DmLightWood")
    B(x0 + 2.0, x1 - 4.0, cy + 0.3, cy + 0.34, 1.12, 2.3, "DmGlass")
    for k in range(5):
        xx = x0 + 3.5 + k * 3.0
        B(xx - 0.05, xx + 0.05, cy + 0.28, cy + 0.36, 1.12, 2.3, "DmMetal")
        B(xx + 0.9, xx + 1.6, cy + 0.28, cy + 0.36, 2.35, 2.7, "PoYellow")
        B(xx + 1.0, xx + 1.45, cy - 0.3, cy - 0.05, 1.12, 1.4, "DmScreen")
    # опашка: стълбчета с ленти
    for k in range(4):
        xx = -4.0 + k * 2.0
        cyl(0.04, 1.0, (xx, -1.5, 0.5), "Z", MATS["DmSteel"], verts=8)
        cyl(0.18, 0.05, (xx, -1.5, 0.025), "Z", MATS["DmSteel"], verts=12)
        if k < 3:
            B(xx, xx + 2.0, -1.52, -1.48, 0.85, 0.95, "PoNavy")
    # пощенски кутии (абонаментни) на лявата стена
    for r_ in range(5):
        for c_ in range(8):
            yy = y0 + 0.8 + c_ * 0.42
            B(x0 + 0.02, x0 + 0.3, yy, yy + 0.38, 0.6 + r_ * 0.36, 0.92 + r_ * 0.36, "DmMetal")
            B(x0 + 0.3, x0 + 0.31, yy + 0.15, yy + 0.23, 0.72 + r_ * 0.36, 0.76 + r_ * 0.36, "DmBlack")
    # зад гишетата: стелажи с пратки по задната стена
    for k in range(4):
        sx = x0 + 1.5 + k * 3.6
        for lvl in range(4):
            z = 0.1 + lvl * 0.7
            B(sx, sx + 3.2, y1 - 0.7, y1 - 0.05, z, z + 0.05, "DmMetal")
            parcels(sx + 0.05, sx + 3.15, y1 - 0.38, z + 0.05)
        for xx in (sx, sx + 3.15):
            B(xx, xx + 0.05, y1 - 0.7, y1 - 0.05, 0.0, 2.9, "DmMetal")
    # маса за сортиране с пратки и колички
    B(x1 - 3.6, x1 - 0.6, 2.4, 3.6, 0.85, 0.92, "DmLightWood")
    for (xx, yy) in ((x1 - 3.5, 2.5), (x1 - 0.75, 2.5), (x1 - 3.5, 3.45), (x1 - 0.75, 3.45)):
        B(xx, xx + 0.06, yy, yy + 0.06, 0.0, 0.85, "DmMetal")
    parcels(x1 - 3.5, x1 - 0.7, 3.0, 0.92, 0.8)
    for k in range(2):
        bx = x1 - 3.0 + k * 1.4
        B(bx, bx + 0.9, 0.0, 0.6, 0.2, 0.9, "PoYellow")
        for (xx, yy) in ((bx + 0.1, 0.1), (bx + 0.8, 0.1), (bx + 0.1, 0.5), (bx + 0.8, 0.5)):
            cyl(0.07, 0.04, (xx, yy, 0.08), "X", MATS["DmBlack"], verts=10)
    # гардеробчета (униформи) отдясно
    for k in range(6):
        yy = y0 + 0.5 + k * 0.62
        B(x1 - 0.55, x1 - 0.02, yy, yy + 0.58, 0.0, 2.0, "PoNavy" if k % 2 else "DmSteel")
        B(x1 - 0.57, x1 - 0.55, yy + 0.25, yy + 0.33, 1.1, 1.3, "DmSteel")
    # пейка за чакащите, растения, лампи
    B(-8.6, -5.6, y0 + 0.4, y0 + 0.9, 0.0, 0.45, "PoNavy")
    B(-8.6, -5.6, y0 + 0.4, y0 + 0.5, 0.45, 0.9, "PoNavy")
    for p in ((-9.2, -5.3), (6.0, -5.3)):
        plant(*p)
    for x in (-6, 0, 6):
        for y in (-3, 2.5):
            B(x - 0.8, x + 0.8, y - 0.3, y + 0.3, IH - 0.03, IH, "DmLight")
    col("Floor", x0 - t, x1 + t, y0 - t, y1 + t, -0.4, 0.0)
    col("W", x0 - t, x1 + t, y1, y1 + t, 0, IH)
    col("W", x0 - t, x0, y0, y1, 0, IH)
    col("W", x1, x1 + t, y0, y1, 0, IH)
    col("W", x0 - t, x1 + t, y0 - t, y0, 0, IH)
    col("Counter", x0 + 1.95, x1 - 3.95, cy - 0.45, cy + 0.4, 0, 2.3)
    col("Shelves", x0 + 1.5, x0 + 1.5 + 4 * 3.6, y1 - 0.7, y1, 0, 2.9)
    col("Sort", x1 - 3.6, x1 - 0.6, 2.4, 3.6, 0, 0.95)
    col("Lockers", x1 - 0.57, x1, y0 + 0.5, y0 + 0.5 + 6 * 0.62, 0, 2.0)
    col("Bench", -8.6, -5.6, y0 + 0.4, y0 + 0.9, 0, 0.9)
    col("Ceil", x0, x1, y0, y1, IH, IH + 0.1)


def build_p(name, fn):
    reset_scene()
    post_materials()
    PARTS.clear()
    COLS.clear()
    fn()
    join("Dorm", PARTS)
    export(os.path.join(OUT, "post_%s.glb" % name), ["Dorm"] + COLS)
    print("поща: %s  %d стени" % (name, len(bpy.data.objects["Dorm"].data.polygons)))


build_p("exterior", post_exterior)
build_p("interior", post_interior)
print("ГОТОВО")
