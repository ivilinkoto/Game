"""CARGO STATE – модели на влекача и полуремаркето, изградени със скрипт в Blender.

    blender --background --python build_models.py -- <изходна папка>

Координати в Blender: X надясно, -Y напред (към кабината), Z нагоре, земята е Z = 0.
glTF ги превръща в Godot: напред става +Z, нагоре +Y.

Изход:
  tractor.glb  – възли Body (купето), WheelFront, WheelRear (двойно колело), центрирани колела
  trailer.glb  – възли Body, Legs (опорни крака), WheelTrailer
Материалите Paint (боя на влекача), Cargo (страните на ремаркето) и TailLight (стопове)
се сменят от играта.
"""
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)

# ------------------------------------------------------------------ материали
MATS = {}

def mat(name, color, metallic=0.0, rough=0.5, emission=None, strength=1.0, coat=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if coat > 0:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.05
    if emission:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    MATS[name] = m
    return m

def materials():
    mat("Paint", (0.80, 0.25, 0.05), 0.35, 0.28, coat=0.6)
    mat("PaintWhite", (0.92, 0.92, 0.9), 0.1, 0.3, coat=0.5)
    mat("Chrome", (0.9, 0.9, 0.92), 1.0, 0.12)
    mat("Alu", (0.72, 0.74, 0.76), 0.9, 0.35)
    mat("Plastic", (0.035, 0.037, 0.04), 0.0, 0.6)
    mat("DarkMetal", (0.08, 0.085, 0.09), 0.7, 0.45)
    mat("Rubber", (0.025, 0.025, 0.027), 0.0, 0.9)
    mat("Glass", (0.03, 0.045, 0.06), 0.3, 0.04)
    mat("Mirror", (0.6, 0.65, 0.7), 1.0, 0.05)
    mat("HeadLight", (0.95, 0.95, 0.9), 0.0, 0.1, emission=(1.0, 0.97, 0.88), strength=1.5)
    mat("Amber", (1.0, 0.55, 0.05), 0.0, 0.2, emission=(1.0, 0.5, 0.05), strength=0.6)
    mat("TailLight", (0.55, 0.02, 0.02), 0.0, 0.2, emission=(1.0, 0.05, 0.02), strength=0.3)
    mat("Plate", (0.95, 0.95, 0.95), 0.0, 0.4)
    mat("Cargo", (0.75, 0.75, 0.78), 0.2, 0.45)
    mat("Roof", (0.85, 0.86, 0.87), 0.3, 0.4)

# ------------------------------------------------------------------ помощни
PARTS = []          # обектите на текущия модел

def _finish(obj, m, bevel=0.0, segs=2, smooth=True):
    if m:
        obj.data.materials.append(m)
    if bevel > 0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(40)
        mod.harden_normals = False
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    PARTS.append(obj)
    return obj

def _obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob

def box(x0, x1, y0, y1, z0, z1, m, bevel=0.0, rot_x=0.0, name="box", segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(x1 - x0, y1 - y0, z1 - z0), verts=bm.verts)
    if rot_x:
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(rot_x, 3, "X"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), verts=bm.verts)
    return _finish(_obj(name, bm), m, bevel, segs)

def sym_box(xa, xb, y0, y1, z0, z1, m, **kw):
    """Кутия от двете страни (xa..xb и -xb..-xa)."""
    box(xa, xb, y0, y1, z0, z1, m, **kw)
    box(-xb, -xa, y0, y1, z0, z1, m, **kw)

def cyl(r, depth, loc, axis, m, verts=24, bevel=0.0, r2=None, name="cyl", segs=2):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts,
                          radius1=r, radius2=r if r2 is None else r2, depth=depth)
    if axis == "X":
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "Y"), verts=bm.verts)
    elif axis == "Y":
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "X"), verts=bm.verts)
    bmesh.ops.translate(bm, vec=loc, verts=bm.verts)
    return _finish(_obj(name, bm), m, bevel, segs)

def arc(x0, x1, cy, cz, r_in, r_out, a0, a1, m, segs=16):
    """Калник: дъга (ъгли от a0 до a1 около ос X), с дебелина по X."""
    bm = bmesh.new()
    rings = []
    for x in (x0, x1):
        ring = []
        for i in range(segs + 1):
            a = a0 + (a1 - a0) * i / segs
            for r in (r_out, r_in):
                ring.append(bm.verts.new((x, cy + math.cos(a) * r, cz + math.sin(a) * r)))
        rings.append(ring)
    def q(a, b, c, d):
        try:
            bm.faces.new((a, b, c, d))
        except ValueError:
            pass
    for i in range(segs):
        o0, i0, o1, i1 = 2 * i, 2 * i + 1, 2 * i + 2, 2 * i + 3
        L, R = rings
        q(L[o0], L[o1], R[o1], R[o0])         # външна повърхност
        q(L[i0], R[i0], R[i1], L[i1])         # вътрешна
        q(L[o0], L[i0], L[i1], L[o1])         # страни
        q(R[o0], R[o1], R[i1], R[i0])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _finish(_obj("arc", bm), m, 0.0)

def prism(profile, x0, x1, m, bevel=0.0, x0_top=None, top_z=None, name="prism", segs=3):
    """Тяло по профил (y, z) в равнината YZ, изтеглено по X. По желание горните точки са по-тесни."""
    bm = bmesh.new()
    left, right = [], []
    for (y, z) in profile:
        nx0, nx1 = x0, x1
        if x0_top is not None and z >= top_z:
            nx0, nx1 = x0_top, -x0_top
        left.append(bm.verts.new((nx0, y, z)))
        right.append(bm.verts.new((nx1, y, z)))
    bm.faces.new(left)
    bm.faces.new(list(reversed(right)))
    n = len(profile)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((left[i], left[j], right[j], right[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _finish(_obj(name, bm), m, bevel, segs)

def join(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    # Гладко по ъгъл: заоблените части са гладки, острите ръбове остават остри
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    except Exception:
        pass
    return ob

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    materials()

def export(path, names):
    bpy.ops.object.select_all(action="DESELECT")
    for n in names:
        bpy.data.objects[n].select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)

# ------------------------------------------------------------------ колела

def wheel(name, width, radius=0.55, dual=False, rim_r=0.36, rim_color="Chrome"):
    """Колело с ос по X, външната страна е +X, центрирано в (0,0,0)."""
    global PARTS
    PARTS = []
    tires = [(-width * 0.52, width), (width * 0.52, width)] if dual else [(0.0, width)]
    for (cx, w) in tires:
        cyl(radius, w, (cx, 0, 0), "X", MATS["Rubber"], verts=40, bevel=0.07, segs=4)
        # протектор: тънки ребра по окръжността
        for i in range(28):
            a = 2 * math.pi * i / 28
            b = box(cx - w * 0.42, cx + w * 0.42, -0.025, 0.025, radius - 0.02, radius + 0.012,
                    MATS["Rubber"], name="tread")
            b.rotation_euler = (a, 0, 0)
            bpy.context.view_layer.objects.active = b
            bpy.ops.object.select_all(action="DESELECT")
            b.select_set(True)
            bpy.ops.object.transform_apply(rotation=True)
    outer = tires[-1][0] + tires[-1][1] / 2
    # джанта: вдлъбнат диск, главина, болтове, отвори
    cyl(rim_r, 0.03, (outer - 0.01, 0, 0), "X", MATS[rim_color], verts=40, bevel=0.01)
    cyl(rim_r * 0.92, 0.06, (outer - 0.05, 0, 0), "X", MATS["DarkMetal"], verts=40)
    cyl(0.16, 0.08, (outer + 0.02, 0, 0), "X", MATS[rim_color], verts=24, bevel=0.015, r2=0.13)
    cyl(0.07, 0.06, (outer + 0.07, 0, 0), "X", MATS["DarkMetal"], verts=16)
    for i in range(10):
        a = 2 * math.pi * i / 10
        cyl(0.022, 0.05, (outer + 0.045, math.cos(a) * 0.12, math.sin(a) * 0.12), "X", MATS["Chrome"], verts=6)
        cyl(0.035, 0.04, (outer + 0.0, math.cos(a + 0.31) * 0.26, math.sin(a + 0.31) * 0.26), "X",
            MATS["DarkMetal"], verts=12)
    return join(name, PARTS)

# ------------------------------------------------------------------ влекач
# Габарити (съвпадат с физиката в truck.gd): колела x ±1.1, предна ос y=-2.5,
# задни оси y=1.6 и 2.9, радиус 0.55; седло y=2.2, горна част z=1.235.

def front_y(z):
    """Предната стена на кабината е леко наклонена назад."""
    return -3.6 + (z - 1.3) * 0.065

FRONT_TILT = math.atan(0.065)

def on_front(x0, x1, z0, z1, depth, out, m, bevel=0.0, name="front"):
    zc = (z0 + z1) / 2
    yc = front_y(zc) - out + depth / 2
    b = box(x0, x1, yc - depth / 2, yc + depth / 2, z0, z1, m, bevel=bevel, name=name)
    # завъртане около хоризонталната ос през центъра, за да легне на наклона
    bpy.ops.object.select_all(action="DESELECT")
    b.select_set(True)
    bpy.context.view_layer.objects.active = b
    bpy.context.scene.cursor.location = (0, yc, zc)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    b.rotation_euler = (-FRONT_TILT, 0, 0)
    bpy.ops.object.transform_apply(location=False, rotation=True)
    bpy.context.scene.cursor.location = (0, 0, 0)
    return b

def build_tractor():
    global PARTS
    reset_scene()
    PARTS = []
    P, W = MATS["Paint"], MATS["PaintWhite"]
    # --- кабина: профил отстрани (y, z), с дефлектор на покрива
    prof = [(-3.6, 1.3), (front_y(3.12), 3.12), (-3.25, 3.95), (-1.2, 3.95), (-1.2, 1.3)]
    prism(prof, -1.225, 1.225, P, bevel=0.07, x0_top=-1.16, top_z=3.9, name="cab", segs=4)
    # странични удължители зад кабината
    sym_box(1.16, 1.2, -1.22, -0.92, 1.55, 3.85, P, bevel=0.02)
    # бяла лента отстрани
    sym_box(1.2, 1.232, -3.45, -1.3, 2.05, 2.17, W, bevel=0.01)
    sym_box(1.2, 1.232, -2.2, -1.3, 2.17, 2.45, W, bevel=0.01)
    # --- отпред
    on_front(-1.05, 1.05, 2.28, 3.06, 0.03, 0.012, MATS["Glass"], name="windshield")
    on_front(-1.13, 1.13, 3.06, 3.2, 0.2, 0.16, MATS["Plastic"], bevel=0.02, name="visor")
    for x in (-0.45, 0.45):
        on_front(x - 0.4, x + 0.3, 2.3, 2.33, 0.02, 0.04, MATS["Plastic"], name="wiper")
    on_front(-0.88, 0.88, 1.42, 2.16, 0.05, 0.02, MATS["Plastic"], bevel=0.02, name="grille")
    for i, z in enumerate((1.5, 1.67, 1.84, 2.01)):
        w = 0.82 - i * 0.02
        on_front(-w, w, z, z + 0.06, 0.05, 0.06, MATS["Chrome"], bevel=0.012, name="slat")
    on_front(-0.2, 0.2, 2.08, 2.14, 0.03, 0.07, MATS["Chrome"], bevel=0.01, name="badge")
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.9, s * 1.19))
        on_front(x0, x1, 1.38, 1.64, 0.06, 0.04, MATS["Chrome"], bevel=0.02, name="lampframe")
        on_front(x0 + 0.03, x1 - 0.03, 1.41, 1.61, 0.04, 0.07, MATS["HeadLight"], bevel=0.01, name="lamp")
        a0, a1 = sorted((s * 1.05, s * 1.19))
        on_front(a0, a1, 1.66, 1.72, 0.03, 0.04, MATS["Amber"], name="indicator")
    # броня
    box(-1.24, 1.24, -3.76, -3.48, 0.62, 1.34, MATS["Plastic"], bevel=0.05, segs=3)
    box(-1.0, 1.0, -3.8, -3.6, 0.55, 0.66, MATS["Plastic"], bevel=0.03)
    box(-0.27, 0.27, -3.785, -3.75, 0.8, 0.92, MATS["Plate"], bevel=0.005)
    for s in (-1, 1):
        cyl(0.07, 0.05, (s * 0.95, -3.77, 0.82), "Y", MATS["HeadLight"], verts=16)
        cyl(0.085, 0.04, (s * 0.95, -3.76, 0.82), "Y", MATS["Chrome"], verts=16)
    # странични стъкла и врати
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.195, s * 1.225))
        box(x0, x1, -3.33, -2.45, 2.32, 3.08, MATS["Glass"], bevel=0.01)
        box(x0, x1, -2.42, -2.4, 1.35, 3.08, MATS["Plastic"])          # процеп на вратата
        hx0, hx1 = sorted((s * 1.22, s * 1.25))
        box(hx0, hx1, -2.62, -2.46, 1.95, 2.0, MATS["Chrome"], bevel=0.008)
        # стъпала под вратата (зад предното колело)
        for z in (0.75, 1.05):
            sx0, sx1 = sorted((s * 0.95, s * 1.18))
            box(sx0, sx1, -1.9, -1.35, z, z + 0.05, MATS["Alu"], bevel=0.01)
        # огледала
        ax0, ax1 = sorted((s * 1.2, s * 1.5))
        box(ax0, ax1, -3.42, -3.38, 2.86, 2.9, MATS["Plastic"])
        mx0, mx1 = sorted((s * 1.43, s * 1.62))
        box(mx0, mx1, -3.48, -3.34, 2.35, 2.95, P, bevel=0.04, segs=3)
        gx0, gx1 = sorted((s * 1.45, s * 1.6))
        box(gx0, gx1, -3.34, -3.33, 2.4, 2.9, MATS["Mirror"])
        # предни калници
        arc(*sorted((s * 0.9, s * 1.235)), -2.5, 0.55, 0.62, 0.7, math.radians(0), math.radians(180),
            MATS["Plastic"])
    # светлини на покрива
    cyl(0.025, 1.9, (0, -3.32, 4.06), "X", MATS["Chrome"], verts=12)
    for i in range(6):
        x = -0.75 + i * 0.3
        cyl(0.075, 0.1, (x, -3.36, 4.06), "Y", MATS["Chrome"], verts=16)
        cyl(0.062, 0.02, (x, -3.42, 4.06), "Y", MATS["HeadLight"], verts=16)
    for s in (-1, 1):
        cyl(0.012, 0.5, (s * 0.9, -1.6, 4.2), "Z", MATS["Plastic"], verts=6)
    # --- шаси
    sym_box(0.36, 0.5, -3.4, 3.55, 0.78, 1.08, MATS["DarkMetal"], bevel=0.01)
    for y in (-0.8, 0.9, 2.2, 3.3):
        box(-0.5, 0.5, y - 0.06, y + 0.06, 0.82, 1.02, MATS["DarkMetal"])
    # резервоар (вдясно) и кутии (вляво)
    cyl(0.32, 1.5, (0.92, -0.45, 0.78), "Y", MATS["Chrome"], verts=32, bevel=0.06, segs=3)
    for y in (-1.0, 0.1):
        cyl(0.335, 0.05, (0.92, y, 0.78), "Y", MATS["Plastic"], verts=32)
    box(-1.18, -0.55, -1.2, 0.3, 0.45, 1.08, MATS["Plastic"], bevel=0.04)
    cyl(0.16, 1.2, (-0.85, 0.85, 0.6), "Y", MATS["Alu"], verts=20, bevel=0.03)
    # седло
    cyl(0.68, 0.1, (0, 2.2, 1.18), "Z", MATS["DarkMetal"], verts=32, bevel=0.02)
    box(-0.08, 0.08, 2.2, 2.9, 1.2, 1.24, MATS["Plastic"])
    sym_box(0.3, 0.42, 1.9, 2.5, 1.0, 1.15, MATS["DarkMetal"])
    # задни калници и калобрани
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.82, s * 1.44))
        box(x0, x1, 0.95, 3.55, 1.17, 1.22, MATS["Plastic"], bevel=0.015)
        box(x0, x1, 3.5, 3.55, 0.28, 1.17, MATS["Rubber"])
    # задна греда и стопове
    box(-1.2, 1.2, 3.5, 3.62, 0.72, 0.95, MATS["DarkMetal"], bevel=0.01)
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.75, s * 1.12))
        box(x0, x1, 3.62, 3.66, 0.76, 0.91, MATS["TailLight"], bevel=0.01)
    body = join("Body", PARTS)

    wf = wheel("WheelFront", 0.32)
    wr = wheel("WheelRear", 0.28, dual=True)
    for o in (wf, wr):
        o.location = (0, 0, 0)
    export(os.path.join(OUT, "tractor.glb"), ["Body", "WheelFront", "WheelRear"])

# ------------------------------------------------------------------ полуремарке
# Физиката в trailer.gd: шворц на y=-5.0 (напред) и z=1.235, дъно на рамата z=1.24,
# оси на y = 2.1, 3.4, 4.7, колела x ±1.05, радиус 0.55; опорни крака на y=-2.4.

def build_trailer():
    global PARTS
    reset_scene()
    PARTS = []
    L0, L1 = -6.0, 6.0
    C, A = MATS["Cargo"], MATS["Alu"]
    # рама и под
    box(-1.27, 1.27, L0, L1, 1.24, 1.44, MATS["DarkMetal"], bevel=0.02)
    sym_box(0.4, 0.55, L0 + 0.3, L1 - 0.2, 0.95, 1.24, MATS["DarkMetal"])
    box(-0.25, 0.25, -5.3, -4.7, 1.2, 1.24, MATS["DarkMetal"])     # плоча на шворца
    # кутия: страни (цвят на товара), покрив, предна стена
    box(-1.27, 1.27, L0 + 0.06, L1 - 0.06, 1.44, 4.0, C, bevel=0.03)
    box(-1.29, 1.29, L0, L1, 3.98, 4.04, MATS["Roof"], bevel=0.015)
    # алуминиеви ребра и рамка
    for i in range(13):
        y = L0 + 0.06 + i * (L1 - L0 - 0.12) / 12
        sym_box(1.27, 1.3, y - 0.035, y + 0.035, 1.44, 3.98, A, bevel=0.008)
    sym_box(1.27, 1.31, L0, L1, 1.4, 1.52, A, bevel=0.01)
    sym_box(1.27, 1.31, L0, L1, 3.9, 4.0, A, bevel=0.01)
    box(-1.3, 1.3, L0 - 0.04, L0 + 0.02, 1.44, 4.02, A, bevel=0.01)           # предна рамка
    box(-1.22, 1.22, L0 - 0.05, L0 - 0.03, 1.5, 3.95, C)                       # предна стена
    # задни врати
    box(-1.3, 1.3, L1 - 0.02, L1 + 0.06, 1.4, 4.02, A, bevel=0.01)
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.02, s * 1.22))
        box(x0, x1, L1 + 0.06, L1 + 0.09, 1.5, 3.95, MATS["Roof"], bevel=0.01)
        for z in (1.8, 2.6, 3.4, 3.8):
            hx0, hx1 = sorted((s * 1.08, s * 1.28))
            box(hx0, hx1, L1 + 0.09, L1 + 0.12, z - 0.04, z + 0.04, MATS["Chrome"])
        for xr in (0.35, 0.85):
            cyl(0.025, 2.45, (s * xr, L1 + 0.13, 2.72), "Z", MATS["Chrome"], verts=10)
            box(*sorted((s * (xr - 0.02), s * (xr + 0.18))), L1 + 0.12, L1 + 0.16, 2.0, 2.06, MATS["Chrome"])
    # светлини отзад и броня
    box(-1.25, 1.25, L1 - 0.1, L1 + 0.05, 0.98, 1.24, MATS["DarkMetal"])
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.75, s * 1.2))
        box(x0, x1, L1 + 0.05, L1 + 0.08, 1.02, 1.2, MATS["TailLight"], bevel=0.01)
        a0, a1 = sorted((s * 0.62, s * 0.74))
        box(a0, a1, L1 + 0.05, L1 + 0.08, 1.02, 1.2, MATS["Amber"])
    box(-1.15, 1.15, L1 - 0.15, L1 - 0.02, 0.45, 0.6, MATS["Alu"], bevel=0.02)       # задна защита
    sym_box(0.6, 0.7, L1 - 0.15, L1 - 0.05, 0.6, 1.0, MATS["DarkMetal"])
    # странична защита и габаритни светлини
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.2, s * 1.26))
        for z in (0.62, 0.92):
            box(x0, x1, -2.0, 1.4, z, z + 0.1, A, bevel=0.01)
        for y in (-1.9, -0.6, 0.7):
            box(x0, x1, y, y + 0.08, 0.62, 1.24, MATS["DarkMetal"])
        for y in (-5.5, -3.0, -0.5, 2.0, 5.5):
            mx0, mx1 = sorted((s * 1.3, s * 1.32))
            box(mx0, mx1, y, y + 0.1, 1.46, 1.52, MATS["Amber"])
        # калници над трите оси
        fx0, fx1 = sorted((s * 0.85, s * 1.32))
        box(fx0, fx1, 1.45, 5.35, 1.15, 1.2, MATS["Plastic"], bevel=0.01)
        box(fx0, fx1, 5.3, 5.35, 0.3, 1.15, MATS["Rubber"])
    # конектори отпред
    for i, c in enumerate(("Amber", "TailLight")):
        cyl(0.05, 0.08, (-0.3 + i * 0.2, L0 - 0.08, 1.75), "Y", MATS[c], verts=12)
    body = join("Body", PARTS)

    PARTS = []
    for s in (-1, 1):
        cyl(0.07, 1.25, (s * 0.85, -2.4, 0.6), "Z", MATS["DarkMetal"], verts=12)
        box(s * 0.85 - 0.08, s * 0.85 + 0.08, -2.48, -2.32, 0.6, 1.24, MATS["DarkMetal"])
        box(s * 0.85 - 0.2, s * 0.85 + 0.2, -2.6, -2.2, 0.0, 0.04, MATS["DarkMetal"])
    cyl(0.03, 1.7, (0, -2.4, 0.95), "X", MATS["DarkMetal"], verts=8)
    box(0.85, 1.05, -2.45, -2.35, 0.9, 1.0, MATS["DarkMetal"])
    join("Legs", PARTS)

    wheel("WheelTrailer", 0.4, rim_color="Alu")
    export(os.path.join(OUT, "trailer.glb"), ["Body", "Legs", "WheelTrailer"])


build_tractor()
build_trailer()
print("ГОТОВО:", OUT)
