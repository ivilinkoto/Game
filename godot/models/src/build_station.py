"""CARGO STATE – бензиностанция (и бензиностанция с автосервиз), изградена в Blender.

    blender --background --python build_station.py -- <изходна папка>

Резултат: station_fuel.glb и station_service.glb. Възли:
  Station                  – всичко видимо
  *-convcolonly            – невидими кутии за удари (Godot ги прави на StaticBody)
Координати: Godot +Z (към пътя) = Blender -Y, земята е Z = 0, центърът е под навеса.
Камионите минават под навеса по оста Y (между колонките и отстрани).
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix

_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_models.py"), encoding="utf-8").read()
exec(_src.split("build_tractor()\nbuild_trailer()")[0])

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)

CAN_W, CAN_D, CAN_Z = 26.0, 16.0, 6.4      # навес: ширина (X), дълбочина (Y), височина отдолу
ISL_X = 4.6                                # островите с колонките
SHOP_Y = 19.0


def st_materials():
    mat("StWhite", (0.74, 0.75, 0.76), 0.0, 0.4)
    mat("StStripe", (0.05, 0.42, 0.36), 0.1, 0.3)          # тюркоазена лента (собствен стил, без марки)
    mat("StAccent", (0.95, 0.62, 0.12), 0.0, 0.35)         # оранжев акцент
    mat("StSteel", (0.62, 0.64, 0.66), 0.9, 0.3)
    mat("StDark", (0.06, 0.065, 0.07), 0.2, 0.45)
    mat("StConcrete", (0.55, 0.55, 0.53), 0.0, 0.85)
    mat("StCurb", (0.7, 0.7, 0.68), 0.0, 0.8)
    mat("StYellow", (0.95, 0.75, 0.05), 0.0, 0.4)
    mat("StRubber", (0.03, 0.03, 0.03), 0.0, 0.6)
    mat("StGlass", (0.08, 0.12, 0.14), 0.6, 0.04)
    mat("StLight", (1.0, 1.0, 0.98), 0.0, 0.3, emission=(1.0, 0.98, 0.92), strength=1.0)
    mat("StScreen", (0.02, 0.05, 0.03), 0.0, 0.2, emission=(0.35, 1.0, 0.55), strength=1.0)
    mat("StShopIn", (0.9, 0.86, 0.75), 0.0, 0.6, emission=(1.0, 0.93, 0.78), strength=1.0)
    mat("StGarage", (0.58, 0.6, 0.62), 0.6, 0.45)
    mat("StRed", (0.75, 0.06, 0.05), 0.0, 0.4)


COLS = []


def col(name, x0, x1, y0, y1, z0, z1):
    """Невидима кутия за удари."""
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


def canopy():
    hx, hy = CAN_W / 2, CAN_D / 2
    z0, z1 = CAN_Z, CAN_Z + 1.25
    # покрив (тънка плоча) и фризът около него – заоблени ръбове
    box(-hx + 0.1, hx - 0.1, -hy + 0.1, hy - 0.1, z1 - 0.12, z1 - 0.02, MATS["StWhite"], bevel=0.03)
    for (x0, x1, y0, y1) in ((-hx, hx, -hy, -hy + 0.28), (-hx, hx, hy - 0.28, hy), (-hx, -hx + 0.28, -hy, hy), (hx - 0.28, hx, -hy, hy)):
        box(x0, x1, y0, y1, z0, z1, MATS["StWhite"], bevel=0.08, segs=3)
    # цветни ленти по фриза (отвън)
    for s in (-1, 1):
        box(-hx - 0.02, hx + 0.02, s * hy - 0.05 if s < 0 else hy - 0.03, s * hy + 0.03 if s < 0 else hy + 0.05,
            z0 + 0.3, z0 + 0.62, MATS["StStripe"], bevel=0.02)
        box(-hx - 0.02, hx + 0.02, s * hy - 0.05 if s < 0 else hy - 0.03, s * hy + 0.03 if s < 0 else hy + 0.05,
            z0 + 0.68, z0 + 0.76, MATS["StAccent"], bevel=0.01)
        box(s * hx - 0.05 if s < 0 else hx - 0.03, s * hx + 0.03 if s < 0 else hx + 0.05, -hy - 0.02, hy + 0.02,
            z0 + 0.3, z0 + 0.62, MATS["StStripe"], bevel=0.02)
    # таван: панели с касети и вградени лампи
    box(-hx + 0.28, hx - 0.28, -hy + 0.28, hy - 0.28, z0 + 0.15, z0 + 0.2, MATS["StWhite"], bevel=0.01)
    for ix in range(-4, 5):
        x = ix * 2.7
        box(x - 0.04, x + 0.04, -hy + 0.3, hy - 0.3, z0 + 0.1, z0 + 0.15, MATS["StSteel"], bevel=0.005)
    for ix in (-3, -1, 1, 3):
        for iy in (-2, 0, 2):
            x, y = ix * 2.7 + (1.35 if ix < 0 else -1.35), iy * 2.6
            box(x - 0.55, x + 0.55, y - 0.55, y + 0.55, z0 + 0.12, z0 + 0.15, MATS["StDark"], bevel=0.01)
            box(x - 0.48, x + 0.48, y - 0.48, y + 0.48, z0 + 0.1, z0 + 0.12, MATS["StLight"], bevel=0.005)
    # колони върху островите – с облицовка и цокъл
    for x in (-ISL_X, ISL_X):
        for y in (-2.3, 2.3):
            box(x - 0.36, x + 0.36, y - 0.36, y + 0.36, 0.2, z0 + 0.15, MATS["StWhite"], bevel=0.12, segs=3)
            box(x - 0.39, x + 0.39, y - 0.39, y + 0.39, 0.2, 1.1, MATS["StSteel"], bevel=0.08, segs=2)
            box(x - 0.37, x + 0.37, y - 0.37, y + 0.37, 2.6, 3.0, MATS["StStripe"], bevel=0.1, segs=2)
            col("Column", x - 0.4, x + 0.4, y - 0.4, y + 0.4, 0, z0)


def dispenser(x, y):
    """Колонка за гориво с два дисплея, пистолети и маркучи (двустранна, гледа към ±X)."""
    w, d, h = 0.62, 1.15, 2.25
    box(x - w / 2, x + w / 2, y - d / 2, y + d / 2, 0.2, 0.32, MATS["StDark"], bevel=0.02)               # основа
    box(x - w / 2 + 0.03, x + w / 2 - 0.03, y - d / 2 + 0.03, y + d / 2 - 0.03, 0.32, h - 0.35, MATS["StWhite"], bevel=0.06, segs=3)
    box(x - w / 2, x + w / 2, y - d / 2, y + d / 2, h - 0.35, h, MATS["StStripe"], bevel=0.08, segs=3)    # горна част
    box(x - w / 2 - 0.01, x + w / 2 + 0.01, y - d / 2 + 0.1, y + d / 2 - 0.1, h - 0.27, h - 0.08, MATS["StAccent"], bevel=0.02)
    for s in (-1, 1):
        fx = x + s * (w / 2 + 0.005)
        # дисплей (сума / литри / цена) – тъмна рамка и светещи редове
        box(*sorted((fx - s * 0.01, fx + s * 0.012)), y - 0.36, y + 0.36, 1.35, 1.9, MATS["StDark"], bevel=0.01)
        for k, zz in enumerate((1.78, 1.62, 1.47)):
            box(*sorted((fx + s * 0.012, fx + s * 0.016)), y - 0.3, y + 0.3 - k * 0.1, zz - 0.045, zz + 0.045, MATS["StScreen"], bevel=0.0)
        # клавиатура
        box(*sorted((fx - s * 0.005, fx + s * 0.02)), y - 0.12, y + 0.12, 1.12, 1.28, MATS["StSteel"], bevel=0.008)
        # гнезда за пистолетите и пистолетите
        for k, yy in enumerate((-0.32, 0.0, 0.32)):
            box(*sorted((fx, fx + s * 0.1)), y + yy - 0.07, y + yy + 0.07, 0.95, 1.05, MATS["StDark"], bevel=0.01)
            nm = MATS["StAccent"] if k == 1 else (MATS["StRubber"] if k == 0 else MATS["StStripe"])
            box(*sorted((fx + s * 0.02, fx + s * 0.13)), y + yy - 0.035, y + yy + 0.035, 0.78, 1.0, nm, bevel=0.012)
            # маркуч – виси на дъга от горе
            hx0 = x + s * (w / 2 - 0.05)
            pts = [(hx0, y + yy * 0.6, h - 0.45)]
            for t in range(1, 9):
                a = t / 8.0
                pts.append((hx0 + s * (0.18 * math.sin(a * math.pi) + 0.05 * a), y + yy * (0.6 + 0.4 * a),
                            h - 0.45 - 1.6 * math.sin(a * math.pi * 0.5) + 0.25 * a * a * 0.0 + (0.3 * a if a > 0.85 else 0.0)))
            pts[-1] = (fx + s * 0.1, y + yy, 0.95)
            tube(pts, 0.022, MATS["StRubber"], sides=8, name="hose")
    col("Pump", x - w / 2, x + w / 2, y - d / 2, y + d / 2, 0, h)


def islands():
    for x in (-ISL_X, ISL_X):
        L, W = 7.4, 1.5
        box(x - W / 2, x + W / 2, -L / 2, L / 2, 0.0, 0.2, MATS["StCurb"], bevel=0.05, segs=2)
        box(x - W / 2 - 0.04, x + W / 2 + 0.04, -L / 2 - 0.04, L / 2 + 0.04, 0.0, 0.07, MATS["StYellow"], bevel=0.02)
        col("Island", x - W / 2, x + W / 2, -L / 2, L / 2, 0, 0.2)
        dispenser(x, 0.0)
        # предпазни стълбчета в краищата
        for y in (-L / 2 + 0.3, L / 2 - 0.3):
            cyl(0.1, 1.1, (x, y, 0.75), "Z", MATS["StYellow"], verts=16, bevel=0.02)
            for zz in (0.55, 0.85):
                cyl(0.102, 0.08, (x, y, zz + 0.2), "Z", MATS["StDark"], verts=16)
            col("Bollard", x - 0.12, x + 0.12, y - 0.12, y + 0.12, 0, 1.3)
        # кошче и пожарогасител
        box(x - 0.2, x + 0.2, 2.9, 3.2, 0.2, 0.95, MATS["StSteel"], bevel=0.03)
        cyl(0.08, 0.5, (x + 0.35, -3.0, 0.5), "Z", MATS["StRed"], verts=12, bevel=0.02)


def shop():
    w, d, h = 18.0, 9.0, 4.6
    y0 = SHOP_Y - d / 2
    y1 = SHOP_Y + d / 2
    # стени (без лицето към колонките – то е стъклено)
    box(-w / 2, w / 2, y0 + 0.25, y1, 0.0, h, MATS["StWhite"], bevel=0.05)
    box(-w / 2 - 0.15, w / 2 + 0.15, y0 - 0.15, y1 + 0.15, h, h + 0.9, MATS["StStripe"], bevel=0.06)      # корниз
    box(-w / 2 - 0.16, w / 2 + 0.16, y0 - 0.16, y0 - 0.1, h + 0.75, h + 0.85, MATS["StAccent"], bevel=0.01)
    # остъклена фасада: светъл интериор отзад, стъкло и алуминиеви профили
    box(-w / 2 + 0.6, w / 2 - 0.6, y0 + 0.4, y0 + 0.45, 0.4, h - 0.5, MATS["StShopIn"], bevel=0.0)
    box(-w / 2 + 0.6, w / 2 - 0.6, y0 + 0.12, y0 + 0.16, 0.4, h - 0.5, MATS["StGlass"], bevel=0.0)
    n = 8
    for i in range(n + 1):
        x = -w / 2 + 0.6 + i * (w - 1.2) / n
        box(x - 0.05, x + 0.05, y0 + 0.08, y0 + 0.2, 0.35, h - 0.45, MATS["StSteel"], bevel=0.01)
    for z in (0.35, 2.4, h - 0.5):
        box(-w / 2 + 0.55, w / 2 - 0.55, y0 + 0.08, y0 + 0.2, z - 0.05, z + 0.05, MATS["StSteel"], bevel=0.01)
    # входна врата (плъзгаща) и козирка над нея
    box(-1.2, 1.2, y0 + 0.02, y0 + 0.12, 0.0, 2.4, MATS["StDark"], bevel=0.01)
    box(-1.1, -0.02, y0 - 0.02, y0 + 0.04, 0.05, 2.3, MATS["StGlass"], bevel=0.0)
    box(0.02, 1.1, y0 - 0.02, y0 + 0.04, 0.05, 2.3, MATS["StGlass"], bevel=0.0)
    box(-2.0, 2.0, y0 - 1.2, y0 + 0.1, 2.9, 3.05, MATS["StWhite"], bevel=0.03)
    # тротоар пред магазина
    box(-w / 2 - 0.5, w / 2 + 0.5, y0 - 2.2, y0 + 0.1, 0.0, 0.15, MATS["StCurb"], bevel=0.03)
    # климатици на покрива
    for x in (-5.0, 3.0):
        box(x - 0.8, x + 0.8, SHOP_Y, SHOP_Y + 1.2, h + 0.9, h + 1.7, MATS["StSteel"], bevel=0.04)
    col("Shop", -w / 2, w / 2, y0, y1, 0, h + 0.9)


def totem():
    """Пилон с цените (цифрите се пишат от играта отгоре)."""
    x, y = -16.0, -14.0
    box(x - 1.2, x + 1.2, y - 0.3, y + 0.3, 0.0, 8.0, MATS["StStripe"], bevel=0.12, segs=3)
    box(x - 1.25, x + 1.25, y - 0.35, y + 0.35, 0.0, 0.6, MATS["StSteel"], bevel=0.04)
    box(x - 1.25, x + 1.25, y - 0.35, y + 0.35, 7.6, 8.2, MATS["StAccent"], bevel=0.06)
    for s in (-1, 1):
        fy = y + s * 0.31
        box(x - 1.0, x + 1.0, *sorted((fy, fy + s * 0.02)), 5.6, 7.2, MATS["StWhite"], bevel=0.01)         # знак (капка)
        for k in range(3):
            zz = 1.6 + k * 1.25
            box(x - 1.0, x + 1.0, *sorted((fy, fy + s * 0.02)), zz, zz + 1.0, MATS["StDark"], bevel=0.01)  # табла за цени
    # емблема на знака
    for s in (-1, 1):
        cyl(0.42, 0.04, (x, y + s * 0.34, 6.4), "Y", MATS["StStripe"], verts=24, bevel=0.01)
        cyl(0.3, 0.05, (x, y + s * 0.35, 6.4), "Y", MATS["StAccent"], verts=24, bevel=0.01)
    col("Totem", x - 1.25, x + 1.25, y - 0.35, y + 0.35, 0, 8.2)


def lamp_posts():
    for (x, y) in ((-14.0, 10.0), (14.0, 10.0), (-14.0, -12.0), (14.0, -12.0)):
        cyl(0.11, 8.0, (x, y, 4.0), "Z", MATS["StSteel"], verts=12, r2=0.08)
        box(x - 0.08, x + 0.08, y - 0.08, y + 1.4, 7.9, 8.0, MATS["StSteel"], bevel=0.02)
        box(x - 0.25, x + 0.25, y + 1.0, y + 1.6, 7.75, 7.9, MATS["StDark"], bevel=0.03)
        box(x - 0.2, x + 0.2, y + 1.05, y + 1.55, 7.73, 7.75, MATS["StLight"], bevel=0.0)
        col("Post", x - 0.15, x + 0.15, y - 0.15, y + 0.15, 0, 8)
    # колонка за въздух и вода
    box(12.0, 12.5, 14.0, 14.4, 0.0, 1.3, MATS["StStripe"], bevel=0.05)
    box(12.05, 12.45, 13.98, 14.0, 0.9, 1.15, MATS["StScreen"], bevel=0.0)


def garage():
    """Автосервиз: хале с две секционни врати."""
    cx, cy, w, d, h = 28.0, 14.0, 16.0, 14.0, 7.0
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - d / 2, cy + d / 2
    box(x0, x1, y0 + 0.2, y1, 0.0, h, MATS["StGarage"], bevel=0.05)
    # ребра на ламарината
    for i in range(1, 32):
        x = x0 + i * w / 32
        box(x - 0.03, x + 0.03, y1 - 0.02, y1 + 0.05, 0.2, h - 0.1, MATS["StSteel"], bevel=0.0)
    box(x0 - 0.2, x1 + 0.2, y0 - 0.2, y1 + 0.2, h, h + 0.6, MATS["StStripe"], bevel=0.06)
    box(x0, x1, y0 - 0.02, y0 + 0.22, 0.0, h, MATS["StWhite"], bevel=0.03)     # лице
    for dx in (-3.8, 3.8):
        gx = cx + dx
        box(gx - 2.8, gx + 2.8, y0 - 0.05, y0 + 0.05, 0.0, 4.6, MATS["StDark"], bevel=0.02)     # отвор
        for k in range(12):
            z = 0.1 + k * 0.37
            box(gx - 2.65, gx + 2.65, y0 - 0.1, y0 - 0.04, z, z + 0.33, MATS["StGarage"], bevel=0.02)
        box(gx - 2.4, gx + 2.4, y0 - 0.11, y0 - 0.05, 2.7, 3.0, MATS["StGlass"], bevel=0.0)
    box(x0 + 0.5, x1 - 0.5, y0 - 0.12, y0 - 0.02, 5.2, 6.4, MATS["StAccent"], bevel=0.03)        # табела
    col("Garage", x0, x1, y0, y1, 0, h + 0.6)


def build(kind):
    reset_scene()
    st_materials()
    PARTS.clear()
    COLS.clear()
    canopy()
    islands()
    shop()
    totem()
    lamp_posts()
    if kind == "service":
        garage()
    join("Station", PARTS)
    export(os.path.join(OUT, "station_%s.glb" % kind), ["Station"] + COLS)
    print("готова:", kind)


build("fuel")
build("service")
print("ГОТОВО")
