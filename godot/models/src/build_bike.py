"""CARGO STATE – градски велосипед с кошница (личното колело на играча).

    blender --background --python build_bike.py -- <изходна папка>

Резултат: bike.glb с отделни възли (въртят се в играта):
  Frame   – рамка, седалка, калници, кошница, верига, звънец
  Bars    – вилка + кормило (завиване около оста на вилката)
  WheelF / WheelR – колелата (въртене около X)
  Crank   – курбели + педали + плоча (въртене около X)
Размери (м): колела r=0.34, междуосие 1.08, седалка 0.95, кормило 1.02.
Координати: Godot +Z (напред) = Blender -Y. Средата на задвижването (курбела) е в началото по Y.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix

_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_models.py"), encoding="utf-8").read()
exec(_src.split("build_tractor()\nbuild_trailer()")[0])

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)

R = 0.34                 # радиус на колелото (с гумата)
YF, YR = -0.62, 0.46     # предна и задна ос (Blender Y; напред е -Y)
ZA = R                   # височина на осите
BB = (0.0, 0.0, 0.30)    # курбел (x, y, z)


def bike_materials():
    mat("BkFrame", (0.05, 0.22, 0.42), 0.6, 0.3, coat=0.6)
    mat("BkChrome", (0.85, 0.86, 0.88), 1.0, 0.12)
    mat("BkBlack", (0.03, 0.03, 0.035), 0.0, 0.55)
    mat("BkTire", (0.05, 0.05, 0.05), 0.0, 0.8)
    mat("BkSaddle", (0.18, 0.11, 0.07), 0.0, 0.5)
    mat("BkBasket", (0.08, 0.08, 0.09), 0.6, 0.4)
    mat("BkYellow", (0.97, 0.72, 0.08), 0.0, 0.4)
    mat("BkLight", (1.0, 1.0, 0.95), 0.0, 0.3, emission=(1.0, 0.98, 0.9), strength=2.0)
    mat("BkRed", (0.8, 0.05, 0.04), 0.0, 0.3, emission=(0.9, 0.05, 0.03), strength=1.5)


def tube(a, b, r, m, verts=10, name="tube"):
    """Тръба от точка a до точка b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=r, depth=d.length)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=q.to_matrix(), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(a + b) / 2, verts=bm.verts)
    return _finish(_obj(name, bm), MATS[m], 0.0, smooth=True)


def ring(cx, cy, cz, r_major, r_minor, m, segs=40, sides=10, name="ring"):
    """Тор в равнината YZ (колело)."""
    bm = bmesh.new()
    rings = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        c = Vector((0, math.cos(a), math.sin(a)))
        row = []
        for j in range(sides):
            b = 2 * math.pi * j / sides
            p = c * (r_major + r_minor * math.cos(b)) + Vector((r_minor * math.sin(b), 0, 0))
            row.append(bm.verts.new(p + Vector((cx, cy, cz))))
        rings.append(row)
    for i in range(segs):
        A, Bv = rings[i], rings[(i + 1) % segs]
        for j in range(sides):
            bm.faces.new((A[j], A[(j + 1) % sides], Bv[(j + 1) % sides], Bv[j]))
    return _finish(_obj(name, bm), MATS[m], 0.0, smooth=True)


def wheel(y):
    start = len(PARTS)
    ring(0, y, ZA, R - 0.025, 0.025, "BkTire", segs=48, sides=10, name="tire")
    ring(0, y, ZA, R - 0.055, 0.008, "BkChrome", segs=40, sides=6, name="rim")
    cyl(0.03, 0.12, (0, y, ZA), "X", MATS["BkChrome"], verts=12)
    for k in range(18):
        a = 2 * math.pi * k / 18
        side = 0.035 if k % 2 else -0.035
        tube((side, y, ZA), (0, y + math.cos(a) * (R - 0.06), ZA + math.sin(a) * (R - 0.06)), 0.0025, "BkChrome", verts=4)
    return PARTS[start:]


def build():
    reset_scene()
    bike_materials()
    PARTS.clear()
    groups = {}
    # ---- колелата (около началото на своите оси, за да се въртят)
    groups["WheelF"] = wheel(YF)
    groups["WheelR"] = wheel(YR)
    # ---- курбел: плоча, курбели, педали
    s = len(PARTS)
    cyl(0.1, 0.012, (0.06, BB[1], BB[2]), "X", MATS["BkChrome"], verts=24)
    for side, ang in ((1, 0.0), (-1, math.pi)):
        x = side * 0.09
        e = Vector((x, BB[1] + math.sin(ang) * 0.17, BB[2] - math.cos(ang) * 0.17))
        tube((x, BB[1], BB[2]), e, 0.012, "BkChrome", verts=6)
        box(e.x + side * 0.01 - 0.05, e.x + side * 0.01 + 0.05, e.y - 0.05, e.y + 0.05, e.z - 0.012, e.z + 0.012, MATS["BkBlack"], bevel=0.005)
    groups["Crank"] = PARTS[s:]
    # ---- кормило и вилка (ос на вилката: от главата към предната ос)
    s = len(PARTS)
    head_top = Vector((0, YF + 0.12, 0.98))
    head_bot = Vector((0, YF + 0.06, 0.72))
    for side in (-1, 1):
        tube((side * 0.05, head_bot.y, head_bot.z), (side * 0.05, YF, ZA), 0.014, "BkFrame", verts=8)
    tube(head_bot, head_top, 0.022, "BkFrame", verts=10)
    tube(head_top, (0, head_top.y + 0.02, 1.04), 0.015, "BkChrome", verts=8)
    stem = Vector((0, head_top.y - 0.06, 1.04))
    tube((0, head_top.y + 0.02, 1.04), stem, 0.014, "BkChrome", verts=8)
    tube((-0.3, stem.y + 0.06, 1.02), (0.3, stem.y + 0.06, 1.02), 0.012, "BkChrome", verts=8)
    for side in (-1, 1):
        tube((side * 0.2, stem.y + 0.06, 1.02), (side * 0.32, stem.y + 0.1, 1.02), 0.017, "BkBlack", verts=8)   # дръжки
    cyl(0.025, 0.02, (0.16, stem.y + 0.04, 1.045), "Z", MATS["BkChrome"], verts=12)                                # звънец
    # фар и кошница отпред
    cyl(0.045, 0.06, (0, YF - 0.06, 0.92), "Y", MATS["BkBlack"], verts=12)
    cyl(0.038, 0.01, (0, YF - 0.095, 0.92), "Y", MATS["BkLight"], verts=12)
    bx0, bx1, by0, by1, bz0, bz1 = -0.2, 0.2, YF - 0.34, YF - 0.04, 0.78, 1.0
    box(bx0, bx1, by0, by1, bz0, bz0 + 0.015, MATS["BkBasket"], bevel=0.003)
    for k in range(6):
        x = bx0 + k * (bx1 - bx0) / 5
        tube((x, by0, bz0), (x, by0, bz1), 0.005, "BkBasket", verts=4)
        tube((x, by1, bz0), (x, by1, bz1), 0.005, "BkBasket", verts=4)
    for k in range(5):
        y = by0 + k * (by1 - by0) / 4
        tube((bx0, y, bz0), (bx0, y, bz1), 0.005, "BkBasket", verts=4)
        tube((bx1, y, bz0), (bx1, y, bz1), 0.005, "BkBasket", verts=4)
    for z in (bz0 + 0.1, bz1):
        tube((bx0, by0, z), (bx1, by0, z), 0.006, "BkBasket", verts=4)
        tube((bx0, by1, z), (bx1, by1, z), 0.006, "BkBasket", verts=4)
        tube((bx0, by0, z), (bx0, by1, z), 0.006, "BkBasket", verts=4)
        tube((bx1, by0, z), (bx1, by1, z), 0.006, "BkBasket", verts=4)
    box(-0.27, 0.27, YF + 0.0, YF + 0.05, ZA + R + 0.02, ZA + R + 0.03, MATS["BkFrame"])                            # калник отпред (къс)
    groups["Bars"] = PARTS[s:]
    # ---- рамка (дамски тип – ниска горна тръба, лесно качване)
    s = len(PARTS)
    seat_top = Vector((0, 0.17, 0.86))
    tube(BB, seat_top, 0.02, "BkFrame")                                      # седалкова тръба
    tube(BB, head_bot, 0.024, "BkFrame")                                     # долна тръба
    tube((0, 0.08, 0.62), (0, head_bot.y + 0.03, 0.85), 0.018, "BkFrame")    # ниска горна
    for side in (-1, 1):
        tube((side * 0.04, BB[1], BB[2]), (side * 0.06, YR, ZA), 0.011, "BkFrame", verts=8)      # долни задни вилки
        tube((side * 0.04, seat_top.y - 0.02, seat_top.z - 0.04), (side * 0.06, YR, ZA), 0.01, "BkFrame", verts=8)
    tube(seat_top, (0, 0.2, 0.95), 0.013, "BkChrome", verts=8)               # колче
    box(-0.07, 0.07, 0.12, 0.38, 0.95, 1.0, MATS["BkSaddle"], bevel=0.02)  # седалка
    box(-0.03, 0.03, 0.02, 0.14, 0.96, 0.99, MATS["BkSaddle"], bevel=0.01)
    # калник отзад, багажник, стоп, верига
    for k in range(10):
        a0 = math.radians(-10 + k * 13)
        a1 = math.radians(-10 + (k + 1) * 13)
        p0 = (0, YR + math.cos(a0) * (R + 0.04), ZA + math.sin(a0) * (R + 0.04))
        p1 = (0, YR + math.cos(a1) * (R + 0.04), ZA + math.sin(a1) * (R + 0.04))
        tube(p0, p1, 0.03, "BkFrame", verts=6)
    box(-0.12, 0.12, YR - 0.1, YR + 0.3, ZA + R + 0.06, ZA + R + 0.08, MATS["BkBlack"], bevel=0.005)
    for side in (-1, 1):
        tube((side * 0.11, YR + 0.28, ZA + R + 0.07), (side * 0.06, YR, ZA), 0.007, "BkBlack", verts=6)
    box(-0.04, 0.04, YR + 0.3, YR + 0.33, ZA + R + 0.02, ZA + R + 0.06, MATS["BkRed"], bevel=0.005)
    for z in (BB[2] + 0.1, BB[2] - 0.1):
        tube((0.06, BB[1], z), (0.06, YR, ZA + (0.04 if z > BB[2] else -0.04)), 0.006, "BkBlack", verts=4)
    cyl(0.04, 0.012, (0.06, YR, ZA), "X", MATS["BkChrome"], verts=16)
    # стойка
    tube((-0.05, YR - 0.15, ZA - 0.05), (-0.18, YR - 0.05, 0.01), 0.01, "BkChrome", verts=6)
    groups["Frame"] = PARTS[s:]
    # обединяване на групите и пивоти (колела – на осите, курбел – в средата, кормило – по вилката)
    names = []
    for gname, objs in groups.items():
        ob = join(gname, objs)
        if gname == "WheelF":
            piv = Vector((0, YF, ZA))
        elif gname == "WheelR":
            piv = Vector((0, YR, ZA))
        elif gname == "Crank":
            piv = Vector(BB)
        elif gname == "Bars":
            piv = head_bot
        else:
            piv = Vector((0, 0, 0))
        ob.data.transform(Matrix.Translation(-piv))
        ob.location = piv
        names.append(ob.name)
    # колизия
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(0.45, 1.75, 1.0), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, -0.08, 0.55), verts=bm.verts)
    me = bpy.data.meshes.new("col")
    bm.to_mesh(me)
    bm.free()
    co = bpy.data.objects.new("Body-convcolonly", me)
    bpy.context.collection.objects.link(co)
    names.append(co.name)
    export(os.path.join(OUT, "bike.glb"), names)
    print("колело: %d стени" % sum(len(bpy.data.objects[n].data.polygons) for n in names))


build()
print("ГОТОВО")
