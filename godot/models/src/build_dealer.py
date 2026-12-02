"""CARGO STATE – автосалон за камиони: остъклен шоурум, в който се влиза пеша (без отделен интериор).

    blender --background --python build_dealer.py -- <изходна папка>

Резултат: dealer.glb (същите правила като build_dorm.py):
  Dorm                 – всичко видимо
  *-convcolonly        – невидими кутии за удари
Координати: Godot +Z (лицето/входа) = Blender -Y, подът е Z = 0. Сградата е центрирана в (0, 0).
Камионите по подиумите, служителите и надписите се слагат в играта (dealer.gd).
"""
import os, sys

_here = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(_here, "build_dorm.py"), encoding="utf-8").read()
exec(_src.split('build("exterior", exterior)')[0])

W, D, H = 36.0, 22.0, 8.5
X0, X1, Y0, Y1 = -W / 2, W / 2, -D / 2, D / 2
DOOR = 1.4                       # половината от ширината на входа
# подиуми (в Blender: x, y) – същите като в dealer.gd (там y → -z)
PODS = [(-10.5, -1.5, 4.3), (10.5, -1.5, 4.3), (0.0, 4.6, 5.0)]


def dl_materials():
    dm_materials()
    mat("DlFloor", (0.8, 0.81, 0.82), 0.2, 0.12, coat=0.6)
    mat("DlDark", (0.11, 0.115, 0.125), 0.3, 0.45)
    mat("DlWhite", (0.94, 0.94, 0.95), 0.0, 0.25, coat=0.5)
    mat("DlAccent", (0.86, 0.12, 0.08), 0.1, 0.35, coat=0.6)
    mat("DlGlass", (0.6, 0.7, 0.78), 0.3, 0.03)
    mat("DlLed", (0.9, 0.95, 1.0), 0.0, 0.2, emission=(0.85, 0.92, 1.0), strength=4.0)
    mat("DlLedRed", (1.0, 0.2, 0.12), 0.0, 0.2, emission=(1.0, 0.18, 0.1), strength=3.0)
    mat("DlAsphalt", (0.16, 0.16, 0.17), 0.0, 0.9)
    mat("DlLeather", (0.12, 0.12, 0.13), 0.0, 0.5)
    mat("DlFlag1", (0.86, 0.12, 0.08), 0.0, 0.8)
    mat("DlFlag2", (0.95, 0.95, 0.95), 0.0, 0.8)
    mat("DlFlag3", (0.12, 0.3, 0.7), 0.0, 0.8)


def glass_wall_x(y, xa, xb, z0=0.05, z1=H - 0.6, step=3.0):
    """Стъклена стена по X (при дадено y) с алуминиеви колони."""
    B(xa, xb, y - 0.03, y + 0.03, z0, z1, "DlGlass", bevel=0.0)
    n = max(1, int(round((xb - xa) / step)))
    for k in range(n + 1):
        x = xa + (xb - xa) * k / n
        B(x - 0.06, x + 0.06, y - 0.1, y + 0.1, z0, z1, "DmMetal")
    B(xa, xb, y - 0.1, y + 0.1, z0 - 0.05, z0 + 0.12, "DmMetal")
    B(xa, xb, y - 0.1, y + 0.1, 3.4, 3.5, "DmMetal")                  # хоризонтален ригел


def glass_wall_y(x, ya, yb, z0=0.05, z1=H - 0.6, step=3.0):
    B(x - 0.03, x + 0.03, ya, yb, z0, z1, "DlGlass", bevel=0.0)
    n = max(1, int(round((yb - ya) / step)))
    for k in range(n + 1):
        y = ya + (yb - ya) * k / n
        B(x - 0.1, x + 0.1, y - 0.06, y + 0.06, z0, z1, "DmMetal")
    B(x - 0.1, x + 0.1, ya, yb, z0 - 0.05, z0 + 0.12, "DmMetal")
    B(x - 0.1, x + 0.1, ya, yb, 3.4, 3.5, "DmMetal")


def sofa(x, y, w, face):
    """Диван: face = посока, в която гледа седящият (±1 по Y)."""
    y0, y1 = sorted((y, y - face * 0.9))
    B(x - w / 2, x + w / 2, y0, y1, 0.0, 0.42, "DlLeather", bevel=0.04)
    yb0, yb1 = sorted((y - face * 0.7, y - face * 0.9))
    B(x - w / 2, x + w / 2, yb0, yb1, 0.42, 0.95, "DlLeather", bevel=0.05)
    for s in (-1, 1):
        B(x + s * w / 2 - 0.12, x + s * w / 2 + 0.0 if s > 0 else x + s * w / 2 + 0.12, y0, y1, 0.42, 0.68, "DlLeather", bevel=0.03)


def chair(x, y, face):
    cyl(0.25, 0.08, (x, y, 0.46), "Z", MATS["DlLeather"], verts=16)
    cyl(0.03, 0.42, (x, y, 0.21), "Z", MATS["DmSteel"], verts=8)
    cyl(0.24, 0.03, (x, y, 0.02), "Z", MATS["DmSteel"], verts=16)
    B(x - 0.24, x + 0.24, *sorted((y - face * 0.22, y - face * 0.28)), 0.5, 0.95, "DlLeather", bevel=0.03)


def dealer():
    # --- подове: пред сградата (плочки), шоурум (лъскав)
    B(X0 - 1.0, X1 + 1.0, Y0 - 6.0, Y1 + 0.5, -0.1, 0.02, "DmTile", bevel=0.0)
    B(X0, X1, Y0, Y1, 0.02, 0.05, "DlFloor", bevel=0.0)
    for k in range(1, 12):                                       # фуги на плочките
        x = X0 + k * 3.0
        B(x - 0.01, x + 0.01, Y0, Y1, 0.05, 0.052, "DmBase", bevel=0.0)
    for k in range(1, 8):
        y = Y0 + k * 2.75
        B(X0, X1, y - 0.01, y + 0.01, 0.05, 0.052, "DmBase", bevel=0.0)

    # --- стени: отзад плътна, отстрани задната половина плътна, предната – стъкло
    B(X0, X1, Y1 - 0.4, Y1, 0.0, H, "DlDark")
    for (xa, xb) in ((X0, X0 + 0.4), (X1 - 0.4, X1)):
        B(xa, xb, 1.0, Y1, 0.0, H, "DlDark")
    glass_wall_y(X0 + 0.1, Y0, 1.0)
    glass_wall_y(X1 - 0.1, Y0, 1.0)
    glass_wall_x(Y0, X0, -DOOR - 0.15)
    glass_wall_x(Y0, DOOR + 0.15, X1)
    # входът: рамка, плъзгащи се врати (отворени встрани), стъкло над вратата
    B(-DOOR - 0.15, DOOR + 0.15, Y0 - 0.12, Y0 + 0.12, 2.6, 2.8, "DmMetal")
    B(-DOOR - 0.15, DOOR + 0.15, Y0 - 0.03, Y0 + 0.03, 2.8, H - 0.6, "DlGlass", bevel=0.0)
    for s in (-1, 1):
        B(*sorted((s * DOOR, s * (DOOR + 0.15))), Y0 - 0.12, Y0 + 0.12, 0.05, 2.8, "DmMetal")
        x0, x1 = sorted((s * (DOOR + 0.2), s * (DOOR + 1.6)))
        B(x0, x1, Y0 + 0.14, Y0 + 0.18, 0.05, 2.55, "DlGlass", bevel=0.0)          # отворена врата
        B(x0, x1, Y0 + 0.13, Y0 + 0.19, 2.5, 2.58, "DmMetal")
    B(-DOOR, DOOR, Y0 - 0.6, Y0 + 0.6, 0.05, 0.07, "DmBlack", bevel=0.0)            # изтривалка
    # --- покрив: плоча, фронтон с червена лента, козирка над входа на колони
    B(X0 - 0.3, X1 + 0.3, Y0 - 0.3, Y1 + 0.3, H - 0.6, H, "DlWhite")
    B(X0 - 0.32, X1 + 0.32, Y0 - 0.34, Y0 - 0.28, H - 0.55, H - 0.25, "DlAccent")
    B(X0 - 0.32, X1 + 0.32, Y0 - 0.36, Y0 - 0.33, H - 0.42, H - 0.38, "DlLedRed")
    B(X0 - 0.3, X1 + 0.3, Y0 - 0.3, Y1 + 0.3, H, H + 0.25, "DmRoof")
    B(-7.0, 7.0, Y0 - 5.0, Y0, 3.6, 3.9, "DlWhite")
    B(-7.02, 7.02, Y0 - 5.02, Y0 - 4.94, 3.62, 3.88, "DlAccent")
    for x in (-6.0, -3.0, 0.0, 3.0, 6.0):
        B(x - 0.6, x + 0.6, Y0 - 4.5, Y0 - 0.4, 3.58, 3.6, "DlLed", bevel=0.0)
    for x in (-6.4, 6.4):
        cyl(0.14, 3.6, (x, Y0 - 4.6, 1.8), "Z", MATS["DmSteel"], verts=16)
    # таван вътре: светлинни панели
    for i in range(6):
        for j in range(4):
            x = X0 + 3.0 + i * 6.0
            y = Y0 + 3.0 + j * 5.3
            B(x - 1.2, x + 1.2, y - 0.5, y + 0.5, H - 0.66, H - 0.6, "DlLed", bevel=0.0)
    B(X0 + 0.4, X1 - 0.4, Y0 + 0.2, Y1 - 0.4, H - 0.62, H - 0.6, "DmCeil", bevel=0.0)

    # --- задна стена: LED стена с марката, екран, витрина с аксесоари
    B(-9.0, 9.0, Y1 - 0.48, Y1 - 0.4, 3.2, 7.2, "DlDark")
    B(-9.0, 9.0, Y1 - 0.5, Y1 - 0.48, 3.2, 3.26, "DlLedRed")
    B(-9.0, 9.0, Y1 - 0.5, Y1 - 0.48, 7.14, 7.2, "DlLedRed")
    for x in (-9.0, 9.0):
        B(x - 0.03, x + 0.03, Y1 - 0.5, Y1 - 0.48, 3.2, 7.2, "DlLedRed")
    # --- подиуми: кръгли, бели, с LED пръстен
    for (px, py, r) in PODS:
        cyl(r, 0.16, (px, py, 0.13), "Z", MATS["DlWhite"], verts=64, bevel=0.03)
        cyl(r + 0.04, 0.03, (px, py, 0.07), "Z", MATS["DlLed"], verts=64)
        cyl(r - 0.3, 0.02, (px, py, 0.215), "Z", MATS["DlDark"], verts=64)
    # инфо стойки до подиумите (екран на крак)
    for (px, py, r) in PODS[:2]:
        sx = 1.0 if px < 0 else -1.0
        x, y = px + sx * (r + 0.7), py - 2.2
        B(x - 0.08, x + 0.08, y - 0.08, y + 0.08, 0.05, 1.1, "DmSteel")
        b = B(x - 0.35, x + 0.35, y - 0.04, y + 0.04, 1.05, 1.55, "DlDark")
        B(x - 0.31, x + 0.31, y - 0.05, y - 0.04, 1.09, 1.51, "DmScreen", bevel=0.0)
        B(x - 0.3, x + 0.3, y - 0.3, y + 0.3, 0.05, 0.08, "DlDark")
        col("Kiosk", x - 0.3, x + 0.3, y - 0.3, y + 0.3, 0, 1.55)

    # --- продажби (отзад вляво): извито гише, монитори, столове за клиенти, логото отзад
    dx, dy = -13.0, 7.2
    B(dx - 2.6, dx + 2.6, dy - 0.35, dy + 0.35, 0.05, 1.05, "DlWhite", bevel=0.03)
    B(dx - 2.62, dx + 2.62, dy - 0.38, dy - 0.33, 0.12, 0.95, "DlAccent")
    B(dx - 2.7, dx + 2.7, dy - 0.45, dy + 0.55, 1.05, 1.12, "DlDark")
    for s in (-1, 1):
        B(dx + s * 2.6 - 0.35, dx + s * 2.6 + 0.35, dy - 0.35, dy + 1.6, 0.05, 1.05, "DlWhite", bevel=0.03)
    for mx in (dx - 1.2, dx + 1.0):
        B(mx - 0.32, mx + 0.32, dy + 0.12, dy + 0.16, 1.2, 1.6, "DlDark")
        B(mx - 0.3, mx + 0.3, dy + 0.11, dy + 0.12, 1.22, 1.58, "DmScreen", bevel=0.0)
        B(mx - 0.04, mx + 0.04, dy + 0.15, dy + 0.2, 1.12, 1.22, "DmSteel")
    B(dx - 0.3, dx + 0.1, dy - 0.1, dy + 0.15, 1.12, 1.2, "DmSheet")         # папка с договори
    for cx in (dx - 1.1, dx + 1.1):
        chair(cx, dy - 1.1, 1)
    chair(dx - 1.0, dy + 1.0, -1)
    chair(dx + 1.2, dy + 1.0, -1)
    col("Desk", dx - 2.95, dx + 2.95, dy - 0.45, dy + 0.55, 0, 1.1)
    col("DeskL", dx - 2.95, dx - 2.25, dy - 0.45, dy + 1.6, 0, 1.1)
    col("DeskR", dx + 2.25, dx + 2.95, dy - 0.45, dy + 1.6, 0, 1.1)
    # --- кът за клиенти (отзад вдясно): дивани, масичка, телевизор, кафе машина, растения
    lx, ly = 12.5, 7.6
    sofa(lx - 1.8, ly + 1.7, 3.0, -1)
    sofa(lx + 1.8, ly + 1.7, 2.4, -1)
    B(lx - 1.1, lx + 1.1, ly - 0.2, ly + 0.5, 0.05, 0.42, "DmLightWood", bevel=0.02)
    B(lx - 1.05, lx + 1.05, ly - 0.15, ly + 0.45, 0.42, 0.45, "DlGlass", bevel=0.0)
    B(lx - 0.4, lx - 0.1, ly, ly + 0.25, 0.45, 0.47, "DmPoster", bevel=0.0)           # каталози
    B(lx - 2.2, lx + 2.2, Y1 - 0.46, Y1 - 0.4, 2.6, 4.3, "DlDark")
    B(lx - 2.15, lx + 2.15, Y1 - 0.47, Y1 - 0.46, 2.65, 4.25, "DmScreen", bevel=0.0)
    B(X1 - 1.6, X1 - 0.4, ly - 3.6, ly - 1.6, 0.05, 1.0, "DlDark")                     # кафе
    B(X1 - 1.4, X1 - 0.8, ly - 3.0, ly - 2.6, 1.0, 1.45, "DmSteel")
    cyl(0.04, 0.1, (X1 - 1.1, ly - 2.2, 1.05), "Z", MATS["DmSheet"], verts=10)
    col("Sofa1", lx - 3.3, lx - 0.3, ly + 0.8, ly + 1.7, 0, 0.95)
    col("Sofa2", lx + 0.6, lx + 3.0, ly + 0.8, ly + 1.7, 0, 0.95)
    col("Table", lx - 1.1, lx + 1.1, ly - 0.2, ly + 0.5, 0, 0.45)
    col("Coffee", X1 - 1.6, X1 - 0.4, ly - 3.6, ly - 1.6, 0, 1.45)
    for (px, py) in ((X0 + 1.2, Y1 - 1.2), (X1 - 1.2, Y1 - 1.2), (X0 + 1.2, Y0 + 1.2), (X1 - 1.2, Y0 + 1.2),
                     (-4.8, Y1 - 1.0), (4.8, Y1 - 1.0)):
        plant(px, py, 1.6, 0.42)
        col("Plant", px - 0.45, px + 0.45, py - 0.45, py + 0.45, 0, 1.2)

    # --- отвън: три флагчета, тотем с логото, лампи на паркинга
    for k, fm in enumerate(("DlFlag1", "DlFlag2", "DlFlag3")):
        x = X0 - 3.0 - k * 2.2
        y = Y0 - 4.5
        cyl(0.06, 9.0, (x, y, 4.5), "Z", MATS["DmSteel"], verts=10)
        cyl(0.1, 0.12, (x, y, 9.06), "Z", MATS["DmSteel"], verts=10)
        B(x + 0.06, x + 1.9, y - 0.02, y + 0.02, 6.9, 8.9, fm, bevel=0.0)
        col("Flag", x - 0.15, x + 0.15, y - 0.15, y + 0.15, 0, 9)
    tx, ty = X1 + 4.5, Y0 - 5.0
    B(tx - 0.9, tx + 0.9, ty - 0.35, ty + 0.35, 0.0, 6.5, "DlDark", bevel=0.03)
    B(tx - 0.92, tx + 0.92, ty - 0.37, ty + 0.37, 5.2, 6.4, "DlAccent", bevel=0.02)
    B(tx - 0.6, tx + 0.6, ty - 0.38, ty - 0.36, 1.0, 4.6, "DlLed", bevel=0.0)
    col("Totem", tx - 0.9, tx + 0.9, ty - 0.35, ty + 0.35, 0, 6.5)

    # --- удари: стени (с отвор за входа), колони, покрив
    col("Back", X0, X1, Y1 - 0.4, Y1, 0, H)
    col("SideL", X0, X0 + 0.25, Y0, Y1, 0, H)
    col("SideR", X1 - 0.25, X1, Y0, Y1, 0, H)
    col("FrontL", X0, -DOOR, Y0 - 0.12, Y0 + 0.12, 0, H)
    col("FrontR", DOOR, X1, Y0 - 0.12, Y0 + 0.12, 0, H)
    col("Lintel", -DOOR, DOOR, Y0 - 0.12, Y0 + 0.12, 2.6, H)
    col("Roof", X0, X1, Y0, Y1, H - 0.6, H + 0.25)
    col("Canopy", -7.0, 7.0, Y0 - 5.0, Y0, 3.6, 3.9)
    for x in (-6.4, 6.4):
        col("Post", x - 0.15, x + 0.15, Y0 - 4.75, Y0 - 4.45, 0, 3.6)


reset_scene()
dl_materials()
PARTS.clear()
COLS.clear()
dealer()
join("Dorm", PARTS)
export(os.path.join(OUT, "dealer.glb"), ["Dorm"] + COLS)
print("автосалон: %d стени" % len(bpy.data.objects["Dorm"].data.polygons))
