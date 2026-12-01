"""CARGO STATE – общежитие: сграда отвън, фоайе, етаж (коридор със стаи) и стая.

    blender --background --python build_dorm.py -- <изходна папка>

Резултат: dorm_exterior.glb, dorm_lobby.glb, dorm_floor.glb, dorm_room.glb.
  Dorm                 – всичко видимо (един обект, няколко материала)
  *-convcolonly        – невидими кутии за удари
Координати: Godot +Z (лицето/входа) = Blender -Y, подът е Z = 0.
"""
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix

_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_models.py"), encoding="utf-8").read()
exec(_src.split("build_tractor()\nbuild_trailer()")[0])

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)
rnd = random.Random(7)

W, D = 30.0, 14.0          # сградата: ширина (X), дълбочина
FH = 3.2                   # височина на етаж
FLOORS = 5                 # партер + 4 етажа със стаи


def dm_materials():
    mat("DmWall", (0.86, 0.81, 0.72), 0.0, 0.85)
    mat("DmAccent", (0.68, 0.33, 0.2), 0.0, 0.8)
    mat("DmBase", (0.4, 0.4, 0.39), 0.0, 0.9)
    mat("DmGlass", (0.07, 0.1, 0.12), 0.7, 0.05)
    mat("DmWinLit", (0.9, 0.8, 0.55), 0.0, 0.4, emission=(1.0, 0.82, 0.52), strength=1.0)
    mat("DmFrame", (0.9, 0.9, 0.88), 0.0, 0.5)
    mat("DmRoof", (0.16, 0.16, 0.17), 0.0, 0.9)
    mat("DmMetal", (0.6, 0.62, 0.64), 0.85, 0.35)
    mat("DmBlack", (0.03, 0.03, 0.035), 0.0, 0.5)
    mat("DmDoor", (0.42, 0.26, 0.14), 0.0, 0.55)
    mat("DmWood", (0.55, 0.38, 0.22), 0.0, 0.6)
    mat("DmLightWood", (0.78, 0.64, 0.46), 0.0, 0.6)
    mat("DmFloor", (0.58, 0.45, 0.32), 0.0, 0.5)
    mat("DmTile", (0.74, 0.73, 0.7), 0.0, 0.35)
    mat("DmCeil", (0.93, 0.93, 0.92), 0.0, 0.9)
    mat("DmCorr", (0.83, 0.81, 0.75), 0.0, 0.85)
    mat("DmWainscot", (0.36, 0.45, 0.5), 0.0, 0.7)
    mat("DmLight", (1.0, 1.0, 0.97), 0.0, 0.3, emission=(1.0, 0.97, 0.9), strength=3.0)
    mat("DmSky", (0.55, 0.72, 0.9), 0.0, 1.0, emission=(0.62, 0.78, 0.95), strength=1.2)
    mat("DmFabric", (0.22, 0.33, 0.52), 0.0, 0.9)
    mat("DmSheet", (0.92, 0.92, 0.9), 0.0, 0.9)
    mat("DmSofa", (0.3, 0.38, 0.34), 0.0, 0.9)
    mat("DmLeaf", (0.18, 0.42, 0.16), 0.0, 0.8)
    mat("DmPot", (0.6, 0.3, 0.18), 0.0, 0.8)
    mat("DmRug", (0.55, 0.2, 0.16), 0.0, 1.0)
    mat("DmSteel", (0.7, 0.72, 0.74), 0.95, 0.25)
    mat("DmScreen", (0.05, 0.1, 0.15), 0.0, 0.2, emission=(0.35, 0.6, 0.95), strength=1.5)
    mat("DmRed", (0.75, 0.08, 0.06), 0.0, 0.4)
    mat("DmCurtain", (0.75, 0.62, 0.4), 0.0, 0.95)
    mat("DmPoster", (0.2, 0.5, 0.65), 0.0, 0.7)


COLS = []


def col(name, x0, x1, y0, y1, z0, z1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(x1 - x0, y1 - y0, z1 - z0), verts=bm.verts)
    bmesh.ops.translate(bm, vec=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("%s%d-convcolonly" % (name, len(COLS)), me)
    bpy.context.collection.objects.link(ob)
    COLS.append(ob.name)


def B(x0, x1, y0, y1, z0, z1, m, bevel=0.004):
    return box(x0, x1, y0, y1, z0, z1, MATS[m], bevel=bevel, segs=1)


def plant(x, y, h=1.2, s=0.3):
    cyl(s, 0.45, (x, y, 0.225), "Z", MATS["DmPot"], verts=12)
    for k in range(5):
        a = k * 1.25
        cyl(s * 0.8, h * (0.6 + 0.1 * k), (x + math.cos(a) * s * 0.25, y + math.sin(a) * s * 0.25, 0.45 + h * 0.3 + k * 0.05), "Z", MATS["DmLeaf"], verts=6, r2=0.02)


def window(x, z, y, w, h, out, lit):
    """Прозорец по фасадата: стъкло (светнало или тъмно) + рамка; out = посока навън (±1 по Y)."""
    g = "DmWinLit" if lit else "DmGlass"
    B(x - w / 2, x + w / 2, *sorted((y, y + out * 0.04)), z, z + h, g)
    t = 0.07
    y0, y1 = sorted((y + out * 0.02, y + out * 0.09))
    B(x - w / 2 - t, x + w / 2 + t, y0, y1, z - t, z, "DmFrame")
    B(x - w / 2 - t, x + w / 2 + t, y0, y1, z + h, z + h + t, "DmFrame")
    B(x - w / 2 - t, x - w / 2, y0, y1, z, z + h, "DmFrame")
    B(x + w / 2, x + w / 2 + t, y0, y1, z, z + h, "DmFrame")
    B(x - 0.03, x + 0.03, y0, y1, z, z + h, "DmFrame")
    B(x - w / 2 - 0.12, x + w / 2 + 0.12, *sorted((y, y + out * 0.22)), z - 0.12, z - 0.04, "DmBase")   # перваз


# ---------------------------------------------------------------- отвън

def exterior():
    H = FLOORS * FH
    y0, y1 = -D / 2, D / 2
    B(-W / 2, W / 2, y0, y1, 0.6, H, "DmWall")
    B(-W / 2 - 0.1, W / 2 + 0.1, y0 - 0.1, y1 + 0.1, 0.0, 0.8, "DmBase")
    # хоризонтални ленти между етажите
    for f in range(1, FLOORS):
        z = f * FH
        B(-W / 2 - 0.06, W / 2 + 0.06, y0 - 0.06, y1 + 0.06, z - 0.08, z + 0.08, "DmFrame")
    # стълбищна кула със входа (отпред, в средата) – в акцентен цвят
    B(-3.2, 3.2, y0 - 0.7, y0 + 0.2, 0.0, H + 1.2, "DmAccent")
    for f in range(1, FLOORS):                                  # тесни прозорци на стълбището
        window(0.0, f * FH + 0.6, y0 - 0.7, 1.2, 1.9, -1, False)
    # вход: стъклена двойна врата, козирка, стъпала, табела
    B(-1.4, 1.4, y0 - 0.74, y0 - 0.68, 0.15, 2.65, "DmGlass")
    B(-1.5, 1.5, y0 - 0.8, y0 - 0.68, 2.65, 2.8, "DmMetal")
    for x in (-1.5, -0.04, 1.4):
        B(x, x + 0.1, y0 - 0.8, y0 - 0.68, 0.15, 2.65, "DmMetal")
    B(-3.8, 3.8, y0 - 2.9, y0 - 0.7, 3.1, 3.3, "DmMetal")
    for x in (-3.5, 3.4):
        B(x, x + 0.12, y0 - 2.8, y0 - 2.68, 0.0, 3.1, "DmMetal")
    B(-3.0, 3.0, y0 - 2.2, y0 - 0.7, 0.0, 0.16, "DmBase")
    B(-3.0, 3.0, y0 - 2.7, y0 - 2.2, 0.0, 0.08, "DmBase")
    B(-3.0, 3.0, y0 - 0.73, y0 - 0.71, 3.45, 4.35, "DmBlack")          # табела (надписът е в играта)
    # прозорци и балкони отпред и отзад
    cols = [-13.2, -10.2, -7.2, -4.6, 4.6, 7.2, 10.2, 13.2]
    for out, y in ((-1, y0), (1, y1)):
        for f in range(FLOORS):
            for k, x in enumerate(cols):
                if out < 0 and abs(x) < 4.0:
                    continue
                z = f * FH + 0.95
                window(x, z, y, 1.5, 1.55, out, rnd.random() < 0.35)
                if f >= 1 and k % 2 == 1:                        # балкон
                    yb0, yb1 = sorted((y, y + out * 1.1))
                    B(x - 1.3, x + 1.3, yb0, yb1, f * FH - 0.05, f * FH + 0.12, "DmBase")
                    ye = y + out * 1.1
                    B(x - 1.3, x + 1.3, *sorted((ye, ye - out * 0.05)), f * FH + 0.12, f * FH + 1.05, "DmGlass")
                    B(x - 1.3, x + 1.3, *sorted((ye, ye - out * 0.08)), f * FH + 1.0, f * FH + 1.08, "DmMetal")
    for sx in (-1, 1):                                           # страните
        x = sx * W / 2
        for f in range(FLOORS):
            for yy in (-3.5, 0.0, 3.5):
                z = f * FH + 0.95
                B(*sorted((x, x + sx * 0.04)), yy - 0.7, yy + 0.7, z, z + 1.5, "DmWinLit" if rnd.random() < 0.3 else "DmGlass")
                B(*sorted((x, x + sx * 0.09)), yy - 0.77, yy + 0.77, z - 0.07, z, "DmFrame")
                B(*sorted((x, x + sx * 0.09)), yy - 0.77, yy + 0.77, z + 1.5, z + 1.57, "DmFrame")
    # покрив: борд, покривна площ, машинно на асансьора, климатици
    B(-W / 2 - 0.1, W / 2 + 0.1, y0 - 0.1, y1 + 0.1, H, H + 0.15, "DmRoof")
    B(-W / 2, W / 2, y0, y0 + 0.25, H, H + 0.9, "DmWall")
    B(-W / 2, W / 2, y1 - 0.25, y1, H, H + 0.9, "DmWall")
    B(-W / 2, -W / 2 + 0.25, y0, y1, H, H + 0.9, "DmWall")
    B(W / 2 - 0.25, W / 2, y0, y1, H, H + 0.9, "DmWall")
    B(-6.5, -2.5, -2.0, 2.0, H, H + 2.6, "DmWall")
    for x in (5.0, 7.5, 10.0):
        B(x - 0.7, x + 0.7, 1.5, 3.0, H + 0.15, H + 1.2, "DmMetal")
    col("Body", -W / 2, W / 2, y0, y1, 0, H + 0.9)
    col("Tower", -3.2, 3.2, y0 - 0.7, y0, 0, H + 1.2)
    for x in (-3.5, 3.4):
        col("Post", x, x + 0.12, y0 - 2.8, y0 - 2.68, 0, 3.1)


# ---------------------------------------------------------------- фоайе

def lobby():
    LW, LD, LH = 16.0, 12.0, 3.4
    x0, x1, y0, y1 = -LW / 2, LW / 2, -LD / 2, LD / 2
    t = 0.2
    B(x0, x1, y0, y1, -0.1, 0.0, "DmTile")
    B(x0, x1, y0, y1, LH, LH + 0.1, "DmCeil")
    B(x0 - t, x1 + t, y1, y1 + t, 0, LH, "DmCorr")             # задна (асансьорите)
    B(x0 - t, x0, y0, y1, 0, LH, "DmCorr")
    B(x1, x1 + t, y0, y1, 0, LH, "DmCorr")
    B(x0 - t, -1.6, y0 - t, y0, 0, LH, "DmCorr")                # лице с входната врата
    B(1.6, x1 + t, y0 - t, y0, 0, LH, "DmCorr")
    B(-1.6, 1.6, y0 - t, y0, 2.7, LH, "DmCorr")
    B(-1.5, 1.5, y0 - 0.12, y0 - 0.08, 0.0, 2.7, "DmGlass")     # стъклената врата
    B(-1.6, 1.6, y0 - 0.25, y0 - 0.21, 0.0, 2.7, "DmSky")       # навън се вижда светло
    for x in (-1.6, -0.03, 1.5):
        B(x, x + 0.1, y0 - 0.15, y0 - 0.05, 0.0, 2.7, "DmMetal")
    # цокъл
    for (a, b, c, d) in ((x0, x1, y1 - 0.03, y1), (x0, x0 + 0.03, y0, y1), (x1 - 0.03, x1, y0, y1)):
        B(a, b, c, d, 0.0, 1.0, "DmWainscot")
    # асансьорите (две врати) на задната стена
    for x in (-1.6, 1.6):
        B(x - 0.75, x + 0.75, y1 - 0.06, y1, 0.0, 2.2, "DmSteel")
        B(x - 0.01, x + 0.01, y1 - 0.07, y1 - 0.06, 0.0, 2.2, "DmBlack")
        B(x - 0.9, x + 0.9, y1 - 0.09, y1, 2.2, 2.4, "DmMetal")
        B(x - 0.9, x - 0.75, y1 - 0.09, y1, 0.0, 2.2, "DmMetal")
        B(x + 0.75, x + 0.9, y1 - 0.09, y1, 0.0, 2.2, "DmMetal")
    B(-0.12, 0.12, y1 - 0.06, y1, 1.1, 1.4, "DmScreen")          # бутон/дисплей
    # рецепция вляво
    B(-6.5, -3.0, -1.0, -0.4, 0.0, 1.1, "DmWood")
    B(-6.6, -2.9, -1.1, -0.3, 1.1, 1.16, "DmLightWood")
    B(-3.6, -3.0, -0.4, 1.4, 0.0, 1.1, "DmWood")
    B(-5.2, -4.6, 0.6, 1.0, 0.75, 1.15, "DmScreen")
    B(-7.94, -7.9, -1.5, 1.5, 1.2, 2.6, "DmPoster")             # табло с обяви
    # пощенски кутии на дясната стена
    for r_ in range(3):
        for c_ in range(6):
            yy = -4.4 + c_ * 0.5
            B(x1 - 0.25, x1 - 0.03, yy, yy + 0.45, 1.0 + r_ * 0.38, 1.35 + r_ * 0.38, "DmMetal")
    # диван, масичка, килим, растения
    B(3.0, 6.6, 0.6, 1.5, 0.0, 0.45, "DmSofa")
    B(3.0, 6.6, 1.2, 1.5, 0.45, 1.0, "DmSofa")
    B(2.8, 3.1, 0.6, 1.5, 0.0, 0.7, "DmSofa")
    B(6.5, 6.8, 0.6, 1.5, 0.0, 0.7, "DmSofa")
    B(3.8, 5.8, -0.9, 0.0, 0.0, 0.42, "DmLightWood")
    B(2.5, 7.2, -1.6, 1.8, 0.0, 0.01, "DmRug")
    for p in ((-7.2, 5.2), (7.2, 5.2), (-7.2, -5.2), (7.2, -5.2)):
        plant(*p)
    # лампи на тавана
    for x in (-5, 0, 5):
        for y in (-3, 1.5):
            B(x - 0.6, x + 0.6, y - 0.6, y + 0.6, LH - 0.03, LH, "DmLight")
    col("W", x0 - t, x1 + t, y1, y1 + t, 0, LH)
    col("W", x0 - t, x0, y0, y1, 0, LH)
    col("W", x1, x1 + t, y0, y1, 0, LH)
    col("W", x0 - t, x1 + t, y0 - t, y0, 0, LH)
    col("Floor", x0 - t, x1 + t, y0 - t, y1 + t, -0.4, 0.0)
    col("Desk", -6.6, -2.9, -1.1, 1.4, 0, 1.2)
    col("Sofa", 2.8, 6.8, 0.6, 1.5, 0, 1.0)
    col("Table", 3.8, 5.8, -0.9, 0.0, 0, 0.42)
    col("Ceil", x0, x1, y0, y1, LH, LH + 0.1)


# ---------------------------------------------------------------- етаж (коридор)

DOOR_X = (-9.0, -1.0, 7.0)     # вратите (от двете страни)


def floor_corridor():
    CL, CW, CH = 32.0, 3.2, 3.0
    x0, x1, y0, y1 = -CL / 2, CL / 2, -CW / 2, CW / 2
    t = 0.2
    B(x0, x1, y0, y1, -0.1, 0.0, "DmFloor")
    B(x0, x1, y0, y1, CH, CH + 0.1, "DmCeil")
    for (ya, yb) in ((y0 - t, y0), (y1, y1 + t)):
        B(x0 - t, x1 + t, ya, yb, 0, CH, "DmCorr")
    B(x0 - t, x0, y0, y1, 0, CH, "DmCorr")
    B(x1, x1 + t, y0, y1, 0, CH, "DmCorr")
    # цокъл (тъмна долна част на стените)
    B(x0, x1, y0, y0 + 0.02, 0.0, 1.0, "DmWainscot")
    B(x0, x1, y1 - 0.02, y1, 0.0, 1.0, "DmWainscot")
    B(x0, x1, y0 + 0.02, y0 + 0.05, 1.0, 1.06, "DmLightWood")
    B(x0, x1, y1 - 0.05, y1 - 0.02, 1.0, 1.06, "DmLightWood")
    # вратите на стаите
    for side, y in ((-1, y0), (1, y1)):
        for x in DOOR_X:
            yi = y - side * 0.02
            B(x - 0.5, x + 0.5, *sorted((y, yi - side * 0.03)), 0.0, 2.1, "DmDoor")
            for (a, b) in ((x - 0.6, x - 0.5), (x + 0.5, x + 0.6)):
                B(a, b, *sorted((y, yi - side * 0.06)), 0.0, 2.2, "DmFrame")
            B(x - 0.6, x + 0.6, *sorted((y, yi - side * 0.06)), 2.1, 2.2, "DmFrame")
            cyl(0.03, 0.12, (x + 0.35, yi - side * 0.08, 1.0), "Y", MATS["DmSteel"], verts=8)
            B(x + 0.68, x + 1.42, *sorted((y, yi - side * 0.02)), 1.25, 1.85, "DmBlack")   # табелка
    # асансьорът – на лявата крайна стена (гледа към +X)
    B(x0, x0 + 0.06, -0.75, 0.75, 0.0, 2.2, "DmSteel")
    B(x0, x0 + 0.07, -0.01, 0.01, 0.0, 2.2, "DmBlack")
    B(x0, x0 + 0.09, -0.9, 0.9, 2.2, 2.4, "DmMetal")
    B(x0, x0 + 0.09, -0.9, -0.75, 0.0, 2.2, "DmMetal")
    B(x0, x0 + 0.09, 0.75, 0.9, 0.0, 2.2, "DmMetal")
    B(x0, x0 + 0.06, 1.05, 1.25, 1.1, 1.4, "DmScreen")
    # прозорец на дясната крайна стена (навън – небе)
    B(x1 - 0.03, x1, -1.0, 1.0, 0.9, 2.5, "DmSky")
    B(x1 - 0.1, x1, -1.08, 1.08, 0.82, 0.9, "DmFrame")
    B(x1 - 0.1, x1, -1.08, 1.08, 2.5, 2.58, "DmFrame")
    B(x1 - 0.1, x1, -0.03, 0.03, 0.9, 2.5, "DmFrame")
    # лампи, пожарогасител, радиатор, растение, пътека
    for x in range(-14, 16, 4):
        B(x - 0.35, x + 0.35, -0.35, 0.35, CH - 0.03, CH, "DmLight")
    cyl(0.09, 0.5, (x1 - 0.4, y1 - 0.15, 0.6), "Z", MATS["DmRed"], verts=10)
    B(x1 - 2.4, x1 - 1.2, y0 + 0.02, y0 + 0.1, 0.15, 0.75, "DmFrame")
    plant(x1 - 0.5, y0 + 0.5, 1.0, 0.25)
    B(x0 + 1.5, x1 - 1.0, -0.6, 0.6, 0.0, 0.01, "DmRug")
    col("Floor", x0 - t, x1 + t, y0 - t, y1 + t, -0.4, 0.0)
    col("W", x0 - t, x1 + t, y0 - t, y0, 0, CH)
    col("W", x0 - t, x1 + t, y1, y1 + t, 0, CH)
    col("W", x0 - t, x0, y0, y1, 0, CH)
    col("W", x1, x1 + t, y0, y1, 0, CH)
    col("Ceil", x0, x1, y0, y1, CH, CH + 0.1)


# ---------------------------------------------------------------- стая

def room():
    RW, RD, RH = 4.0, 5.0, 2.9
    x0, x1, y0, y1 = -RW / 2, RW / 2, -RD / 2, RD / 2
    t = 0.15
    dx = -1.2                                   # вратата (в лицевата стена, Godot +Z)
    B(x0, x1, y0, y1, -0.1, 0.0, "DmFloor")
    B(x0, x1, y0, y1, RH, RH + 0.1, "DmCeil")
    B(x0 - t, x0, y0, y1, 0, RH, "DmCorr")
    B(x1, x1 + t, y0, y1, 0, RH, "DmCorr")
    B(x0 - t, x1 + t, y0 - t, y0, 0, RH, "DmCorr")
    # задна стена с прозорец
    wx0, wx1, wz0, wz1 = -0.9, 0.9, 0.9, 2.3
    B(x0 - t, wx0, y1, y1 + t, 0, RH, "DmCorr")
    B(wx1, x1 + t, y1, y1 + t, 0, RH, "DmCorr")
    B(wx0, wx1, y1, y1 + t, 0, wz0, "DmCorr")
    B(wx0, wx1, y1, y1 + t, wz1, RH, "DmCorr")
    B(wx0, wx1, y1 + t, y1 + t + 0.02, wz0, wz1, "DmSky")
    B(wx0 - 0.05, wx1 + 0.05, y1 - 0.02, y1 + 0.02, wz0 - 0.05, wz0, "DmFrame")
    B(wx0 - 0.05, wx1 + 0.05, y1 - 0.02, y1 + 0.02, wz1, wz1 + 0.05, "DmFrame")
    B(-0.025, 0.025, y1, y1 + 0.03, wz0, wz1, "DmFrame")
    B(wx0 - 0.1, wx1 + 0.1, y1 - 0.22, y1, wz0 - 0.08, wz0, "DmFrame")       # перваз
    for sx in (-1, 1):                                                      # пердета
        B(sx * 1.0 - 0.18, sx * 1.0 + 0.18, y1 - 0.12, y1 - 0.06, 0.6, 2.5, "DmCurtain")
    B(-1.4, 1.4, y1 - 0.1, y1 - 0.07, 2.52, 2.56, "DmMetal")
    # вратата отвътре
    B(dx - 0.5, dx + 0.5, y0, y0 + 0.04, 0.0, 2.1, "DmDoor")
    B(dx - 0.6, dx + 0.6, y0, y0 + 0.06, 2.1, 2.2, "DmFrame")
    for (a, b) in ((dx - 0.6, dx - 0.5), (dx + 0.5, dx + 0.6)):
        B(a, b, y0, y0 + 0.06, 0.0, 2.2, "DmFrame")
    cyl(0.03, 0.12, (dx + 0.35, y0 + 0.08, 1.0), "Y", MATS["DmSteel"], verts=8)
    # легло до лявата стена
    B(x0 + 0.02, x0 + 0.98, -0.3, 1.9, 0.0, 0.42, "DmWood")
    B(x0 + 0.05, x0 + 0.95, -0.25, 1.85, 0.42, 0.6, "DmSheet")
    B(x0 + 0.04, x0 + 0.96, -0.3, 1.1, 0.6, 0.66, "DmFabric")                # завивка
    B(x0 + 0.15, x0 + 0.85, 1.4, 1.8, 0.6, 0.74, "DmSheet")                  # възглавница
    B(x0 + 0.02, x0 + 0.98, 1.9, 1.98, 0.0, 0.95, "DmWood")                  # табла
    B(x0 + 0.02, x0 + 0.5, -0.8, -0.38, 0.0, 0.5, "DmLightWood")              # нощно шкафче
    cyl(0.07, 0.25, (x0 + 0.25, -0.6, 0.62), "Z", MATS["DmMetal"], verts=10)
    cyl(0.14, 0.18, (x0 + 0.25, -0.6, 0.83), "Z", MATS["DmLight"], verts=12, r2=0.09)
    B(x0 + 0.02, x0 + 0.3, -0.2, 1.6, 1.55, 1.58, "DmLightWood")              # рафт над леглото
    for k in range(6):
        B(x0 + 0.05, x0 + 0.25, -0.1 + k * 0.12, -0.02 + k * 0.12, 1.58, 1.8 + (k % 3) * 0.03, ("DmRed", "DmPoster", "DmFabric")[k % 3])
    # бюро под прозореца с лаптоп, стол, лампа
    B(0.2, 1.9, y1 - 0.65, y1 - 0.05, 0.72, 0.76, "DmLightWood")
    for (a, b) in ((0.22, 0.28), (1.82, 1.88)):
        B(a, b, y1 - 0.62, y1 - 0.08, 0.0, 0.72, "DmMetal")
    B(0.75, 1.15, y1 - 0.5, y1 - 0.25, 0.76, 0.78, "DmBlack")
    B(0.75, 1.15, y1 - 0.26, y1 - 0.24, 0.78, 1.04, "DmScreen")
    B(0.6, 1.1, y1 - 1.2, y1 - 0.75, 0.45, 0.5, "DmBlack")                  # стол
    B(0.6, 1.1, y1 - 1.22, y1 - 1.17, 0.5, 1.0, "DmBlack")
    cyl(0.04, 0.45, (0.85, y1 - 0.97, 0.22), "Z", MATS["DmMetal"], verts=8)
    cyl(0.04, 0.4, (1.65, y1 - 0.25, 0.96), "Z", MATS["DmMetal"], verts=8)
    cyl(0.1, 0.12, (1.65, y1 - 0.3, 1.18), "Z", MATS["DmLight"], verts=10, r2=0.05)
    # гардероб до дясната стена, при вратата
    B(x1 - 0.62, x1 - 0.02, y0 + 0.05, y0 + 1.45, 0.0, 2.2, "DmLightWood")
    B(x1 - 0.64, x1 - 0.62, y0 + 0.75, y0 + 0.76, 0.1, 2.1, "DmWood")
    for yy in (y0 + 0.65, y0 + 0.86):
        B(x1 - 0.67, x1 - 0.64, yy - 0.01, yy + 0.01, 0.9, 1.3, "DmSteel")
    # килим, плакат, лампа на тавана, радиатор
    B(-0.6, 1.2, -1.2, 0.8, 0.0, 0.01, "DmRug")
    B(x1 - 0.02, x1, 0.2, 1.4, 1.2, 2.0, "DmPoster")
    cyl(0.25, 0.06, (0, 0, RH - 0.03), "Z", MATS["DmLight"], verts=16)
    B(-0.7, 0.7, y1 - 0.1, y1 - 0.02, 0.2, 0.7, "DmFrame")
    col("W", x0 - t, x0, y0, y1, 0, RH)
    col("W", x1, x1 + t, y0, y1, 0, RH)
    col("W", x0 - t, x1 + t, y0 - t, y0, 0, RH)
    col("W", x0 - t, x1 + t, y1, y1 + t, 0, RH)
    col("Floor", x0 - t, x1 + t, y0 - t, y1 + t, -0.4, 0.0)
    col("Bed", x0, x0 + 1.0, -0.8, 2.0, 0, 0.7)
    col("Desk", 0.2, 1.9, y1 - 0.65, y1, 0, 0.78)
    col("Wardrobe", x1 - 0.64, x1, y0, y0 + 1.45, 0, 2.2)
    col("Ceil", x0, x1, y0, y1, RH, RH + 0.1)


def build(name, fn):
    reset_scene()
    dm_materials()
    PARTS.clear()
    COLS.clear()
    fn()
    join("Dorm", PARTS)
    export(os.path.join(OUT, "dorm_%s.glb" % name), ["Dorm"] + COLS)
    print("общежитие: %s  %d стени" % (name, len(bpy.data.objects["Dorm"].data.polygons)))


build("exterior", exterior)
build("lobby", lobby)
build("floor", floor_corridor)
build("room", room)
print("ГОТОВО")
