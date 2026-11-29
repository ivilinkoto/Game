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
    mat("Paint", (0.82, 0.26, 0.05), 0.45, 0.22, coat=0.8)
    mat("PaintWhite", (0.92, 0.92, 0.9), 0.1, 0.3, coat=0.5)
    mat("Chrome", (0.9, 0.9, 0.92), 1.0, 0.12)
    mat("Alu", (0.72, 0.74, 0.76), 0.9, 0.35)
    mat("Plastic", (0.035, 0.037, 0.04), 0.0, 0.6)
    mat("DarkMetal", (0.08, 0.085, 0.09), 0.7, 0.45)
    mat("Rubber", (0.025, 0.025, 0.027), 0.0, 0.9)
    g = mat("Glass", (0.05, 0.07, 0.09), 0.2, 0.03)
    g.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.42
    try:
        g.blend_method = "BLEND"
    except Exception:
        pass
    try:
        g.surface_render_method = "BLENDED"
    except Exception:
        pass
    mat("Interior", (0.09, 0.09, 0.1), 0.0, 0.8)
    mat("Trim", (0.2, 0.2, 0.22), 0.0, 0.7)
    mat("Liner", (0.55, 0.55, 0.53), 0.0, 0.95)
    mat("Fabric", (0.11, 0.12, 0.15), 0.0, 0.95)
    mat("Gauge", (0.92, 0.92, 0.9), 0.0, 0.3, emission=(0.9, 0.95, 1.0), strength=0.4)
    mat("Leather", (0.1, 0.1, 0.11), 0.0, 0.55)
    mat("Floor", (0.12, 0.12, 0.13), 0.0, 0.9)
    mat("Needle", (1.0, 0.35, 0.1), 0.0, 0.3, emission=(1.0, 0.3, 0.05), strength=1.5)
    for tname in ("ClusterTex", "NavScreen", "SwitchTex", "WheelBtnTex", "TachoTex"):
        mat(tname, (1, 1, 1), 0.0, 0.4)
    mat("Screen", (0.05, 0.15, 0.3), 0.0, 0.1, emission=(0.2, 0.55, 1.0), strength=1.2)
    mat("Seat", (0.16, 0.15, 0.14), 0.0, 0.9)
    mat("Curtain", (0.22, 0.12, 0.08), 0.0, 0.95)
    mat("Reflex", (0.9, 0.08, 0.05), 0.2, 0.25)
    mat("ReflexWhite", (0.95, 0.95, 0.92), 0.2, 0.25)
    mat("Checker", (0.55, 0.57, 0.6), 0.9, 0.5)
    mat("HoseRed", (0.7, 0.05, 0.04), 0.0, 0.5)
    mat("HoseYellow", (0.85, 0.65, 0.05), 0.0, 0.5)
    mat("Blue", (0.1, 0.25, 0.75), 0.0, 0.4)
    mat("DRL", (0.95, 0.97, 1.0), 0.0, 0.1, emission=(0.85, 0.92, 1.0), strength=3.0)
    mat("Mirror", (0.6, 0.65, 0.7), 1.0, 0.05)
    mat("HeadLight", (0.95, 0.95, 0.9), 0.0, 0.1, emission=(1.0, 0.97, 0.88), strength=1.5)
    mat("Amber", (1.0, 0.55, 0.05), 0.0, 0.2, emission=(1.0, 0.5, 0.05), strength=0.6)
    mat("TailLight", (0.55, 0.02, 0.02), 0.0, 0.2, emission=(1.0, 0.05, 0.02), strength=0.3)
    mat("Plate", (0.95, 0.95, 0.95), 0.0, 0.4)
    mat("Cargo", (0.75, 0.75, 0.78), 0.2, 0.45)
    mat("Roof", (0.85, 0.86, 0.87), 0.3, 0.4)

# ------------------------------------------------------------------ помощни
PARTS = []          # обектите на текущия модел
MIRRORS = []        # (име, x, y, z, ширина, височина) – огледала с картина отзад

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
    if bevel == 0.0:
        smallest = min(abs(x1 - x0), abs(y1 - y0), abs(z1 - z0))
        bevel = min(0.025, smallest * 0.3)
        segs = 2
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


def lathe(profile, m, segs=36, loc=(0, 0, 0), name="lathe", smooth=True):
    """Тяло на въртене около ос X. profile: [(радиус, x)] отвътре навън."""
    bm = bmesh.new()
    rings = []
    for i in range(segs):
        a = 2 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        rings.append([bm.verts.new((loc[0] + x, loc[1] + ca * r, loc[2] + sa * r)) for (r, x) in profile])
    for i in range(segs):
        A, B = rings[i], rings[(i + 1) % segs]
        for j in range(len(profile) - 1):
            try:
                bm.faces.new((A[j], A[j + 1], B[j + 1], B[j]))
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _finish(_obj(name, bm), m, 0.0, smooth=smooth)

def loft(sections, m, subdiv=2, inset=0.06, name="loft", open_start=False):
    """Обвивка през напречни сечения (еднакъв брой точки, затворени), със затворени краища.
    Краищата получават вътрешен кант, за да остане формата стегната след заглаждането."""
    bm = bmesh.new()
    loops = [[bm.verts.new(p) for p in sec] for sec in sections]
    n = len(sections[0])
    for a, b in zip(loops, loops[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    caps = [bm.faces.new(list(reversed(loops[-1])))] if open_start else [bm.faces.new(loops[0]), bm.faces.new(list(reversed(loops[-1])))]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in caps:
        bmesh.ops.inset_region(bm, faces=[f], thickness=inset, depth=0.0)
    ob = _obj(name, bm)
    if subdiv:
        mod = ob.modifiers.new("subd", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
    return _finish(ob, m, 0.0)

def tube(points, radius, m, sides=10, name="tube"):
    """Тръба (маркуч, ауспух) по поредица от точки."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = max(1, sides // 4)
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (*p, 1.0)
    ob = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(ob)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.view_layer.objects.active
    return _finish(ob, m, 0.0)

def helix(start, end, radius, coils, steps_per_coil=14):
    """Точки на спирала (спирален въздушен маркуч) между две точки."""
    s, e = Vector(start), Vector(end)
    d = (e - s)
    axis = d.normalized()
    ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
    u = axis.cross(ref).normalized()
    v = axis.cross(u).normalized()
    pts = []
    n = int(coils * steps_per_coil)
    for i in range(n + 1):
        t = i / n
        a = 2 * math.pi * coils * t
        p = s + d * t + (u * math.cos(a) + v * math.sin(a)) * radius
        pts.append(tuple(p))
    return pts

def tex_quad(mat_name, center, w, h, yaw=0.0, pitch=0.0, face="back", angle=0.0):
    """Правоъгълник с UV (0..1) за текстура: уреди, екрани, бутони.
    face="back": гледа към шофьора (+Y); "up": нагоре; "z": по +Z (за волана)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    hw, hh = w / 2, h / 2
    if face == "back":
        corners = [(hw, 0, -hh), (-hw, 0, -hh), (-hw, 0, hh), (hw, 0, hh)]     # от шофьора: +X е вляво
    elif face == "up":
        corners = [(hw, hh, 0), (-hw, hh, 0), (-hw, -hh, 0), (hw, -hh, 0)]
    else:
        corners = [(-hw, -hh, 0), (hw, -hh, 0), (hw, hh, 0), (-hw, hh, 0)]
    uvs = [(0, 0), (1, 0), (1, 1), (0, 1)]
    vs = [bm.verts.new(c) for c in corners]
    f = bm.faces.new(vs)
    for loop, t in zip(f.loops, uvs):
        loop[uv].uv = t
    ob = _obj("q_" + mat_name, bm)
    ob.data.materials.append(MATS[mat_name])
    if face != "up":
        ob.rotation_euler = (pitch, 0, yaw)
    ob.location = center
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=True, rotation=True)
    PARTS.append(ob)
    return ob


def rot_apply(ob, rx=0.0, ry=0.0, rz=0.0, pivot=(0, 0, 0)):
    """Завърта готов обект около точка и прилага завъртането."""
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    ob.rotation_euler = (rx, ry, rz)
    bpy.ops.object.transform_apply(location=False, rotation=True)
    bpy.context.scene.cursor.location = (0, 0, 0)
    return ob

# ------------------------------------------------------------------ колела

def tire(cx, width, radius, m, lugs=True):
    """Гума: заоблен профил с канали на протектора + напречни блокове."""
    h = width / 2
    prof = [(radius * 0.66, cx - h * 0.92), (radius * 0.72, cx - h), (radius * 0.9, cx - h * 1.02),
            (radius * 0.97, cx - h * 0.92), (radius, cx - h * 0.7), (radius, cx - h * 0.42),
            (radius - 0.018, cx - h * 0.38), (radius - 0.018, cx - h * 0.3), (radius, cx - h * 0.26),
            (radius, cx + h * 0.26), (radius - 0.018, cx + h * 0.3), (radius - 0.018, cx + h * 0.38),
            (radius, cx + h * 0.42), (radius, cx + h * 0.7), (radius * 0.97, cx + h * 0.92),
            (radius * 0.9, cx + h * 1.02), (radius * 0.72, cx + h), (radius * 0.66, cx + h * 0.92)]
    lathe(prof, m, segs=48, name="tire")
    for i in range(36 if lugs else 0):
        a = 2 * math.pi * (i + 0.5) / 36
        for side in (-1, 1):
            b = box(cx + side * h * 0.45 - h * 0.2, cx + side * h * 0.45 + h * 0.2, -0.018, 0.018,
                    radius - 0.012, radius + 0.008, m, name="lug")
            rot_apply(b, rx=a)

def rim(face_x, dish, m_rim, outward=1):
    """Джанта: вдлъбнат диск с отвори, главина с капачки на болтовете. outward: +1 навън към +X."""
    o = outward
    prof = [(0.06, face_x - o * dish), (0.15, face_x - o * dish), (0.2, face_x - o * (dish - 0.01)),
            (0.3, face_x - o * (dish * 0.4)), (0.345, face_x - o * 0.01), (0.37, face_x),
            (0.385, face_x - o * 0.005), (0.385, face_x - o * 0.05), (0.36, face_x - o * 0.07)]
    if o < 0:
        prof = [(r, x) for (r, x) in prof]
    lathe(prof, MATS[m_rim], segs=40, name="rim")
    # вентилационни отвори в диска
    for i in range(10):
        a = 2 * math.pi * (i + 0.5) / 10
        r = 0.255
        cyl(0.034, 0.02, (face_x - o * dish * 0.62, math.cos(a) * r, math.sin(a) * r), "X",
            MATS["DarkMetal"], verts=12)
    # главина: купол и гайки
    hub = face_x - o * dish
    cyl(0.13, 0.05, (hub + o * 0.025, 0, 0), "X", MATS["Chrome"], verts=24, r2=0.11)
    for i in range(10):
        a = 2 * math.pi * i / 10
        cyl(0.022, 0.07, (hub + o * 0.045, math.cos(a) * 0.105, math.sin(a) * 0.105), "X",
            MATS["Chrome"], verts=6, r2=0.016)
    cyl(0.06, 0.09, (hub + o * 0.05, 0, 0), "X", MATS["Chrome"], verts=20, r2=0.035)

def wheel(name, width, radius=0.55, dual=False, rim_color="Chrome", dish=0.12):
    """Колело с ос по X, външната страна е +X, центрирано в (0,0,0)."""
    global PARTS
    PARTS = []
    tires = [(-width * 0.53, width), (width * 0.53, width)] if dual else [(0.0, width)]
    for (cx, w) in tires:
        tire(cx, w, radius, MATS["Rubber"])
        cyl(0.345, w * 0.5, (cx - w * 0.22, 0, 0), "X", MATS["DarkMetal"], verts=32)   # вътрешността на джантата
    outer = tires[-1][0] + tires[-1][1] / 2 - 0.02
    rim(outer, dish + (0.1 if dual else 0.0), rim_color)
    return join(name, PARTS)


# ================================================================== БИБЛИОТЕКА ОТ ЧАСТИ
# Всяка част се изгражда в собствена координатна система (начало = точката на монтаж),
# записва се отделно в models/parts/<име>.glb и после се сглобява в камиона с place().
# Напред е -Y, нагоре +Z, навън (към лявата страна на камиона) е +X.

LIB = {}


def rrect(cx, cz, w, h, r, y, n=4, taper_top=0.0):
    """Затворен заоблен правоъгълник в равнината XZ (за сечения на loft)."""
    pts = []
    corners = [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)]
    for (ox, oz, a0) in corners:
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            x = ox + math.cos(a) * r
            z = oz + math.sin(a) * r
            if z > 0:
                x *= 1.0 - taper_top
            pts.append((cx + x, y, cz + z))
    return pts


def make_part(name, builder):
    n0 = len(PARTS)
    builder()
    objs = PARTS[n0:]
    del PARTS[n0:]
    ob = join("part_" + name, objs)
    LIB[name] = ob
    return ob


def place(name, loc, rx=0.0, ry=0.0, rz=0.0, mirror=False):
    """Копие на частта, огледално по X при нужда, завъртяно и поставено; влиза в текущия модел."""
    src = LIB[name]
    ob = src.copy()
    ob.data = src.data.copy()
    bpy.context.collection.objects.link(ob)
    if mirror:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(ob.data)
        bm.free()
    ob.rotation_euler = (rx, ry, rz)
    ob.location = loc
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    PARTS.append(ob)
    return ob


def export_library():
    os.makedirs(os.path.join(OUT, "parts"), exist_ok=True)
    for name, ob in LIB.items():
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "parts", name + ".glb"), export_format="GLB",
                                  use_selection=True, export_apply=True, export_yup=True)
    for ob in LIB.values():
        bpy.data.objects.remove(ob, do_unlink=True)
    LIB.clear()


def part_headlight():
    """Фар: корпус, който се стеснява назад, два хромирани рефлектора с крушки,
    изпъкнало стъкло, LED дневна светлина и мигач. Центърът на предната страна е в (0,0,0)."""
    W, H = 0.3, 0.21
    secs = [rrect(0, 0, W, H, 0.05, -0.012), rrect(0, 0, W - 0.004, H - 0.004, 0.05, 0.0),
            rrect(-0.01, 0, W - 0.03, H - 0.03, 0.045, 0.08), rrect(-0.02, 0, W - 0.09, H - 0.08, 0.04, 0.16)]
    loft(secs, MATS["Plastic"], subdiv=1, inset=0.0, name="hl_house", open_start=True)
    # вътрешен фон на фара (сребрист), видим през стъклото
    box(-0.13, 0.13, 0.07, 0.075, -0.085, 0.085, MATS["Alu"])
    for cx in (-0.07, 0.055):
        lathe([(0.0, 0.0), (0.02, 0.003), (0.038, 0.014), (0.05, 0.032), (0.054, 0.04)], MATS["Chrome"], segs=28, name="refl")
        rot_apply(PARTS[-1], rz=-math.pi / 2)
        PARTS[-1].location = (cx, -0.005 + 0.045, 0.012)
        bpy.ops.object.transform_apply(location=True)
        cyl(0.014, 0.03, (cx, 0.03, 0.012), "Y", MATS["HeadLight"], verts=12)
    # стъкло: леко изпъкнало
    gl = [rrect(0, 0, W - 0.01, H - 0.01, 0.045, -0.008), rrect(0, 0, W - 0.02, H - 0.02, 0.04, -0.02)]
    loft(gl, MATS["Glass"], subdiv=1, inset=0.0, name="hl_glass")
    # LED лента по долния ръб, извита нагоре в края
    tube([(-0.13, -0.006, -0.075), (0.0, -0.006, -0.08), (0.1, -0.006, -0.07), (0.13, -0.006, -0.035)], 0.007, MATS["DRL"])
    box(0.105, 0.14, -0.01, 0.02, -0.015, 0.075, MATS["Amber"], bevel=0.01)


def part_mirror():
    """Огледало: аеродинамичен корпус (капка в напречно сечение), извити рамене,
    широкоъгълно огледало отдолу. Началото е в центъра на задната (огледалната) страна."""
    def drop(z, w, d):
        pts = []
        for k in range(16):
            a = 2 * math.pi * k / 16
            x = math.cos(a) * w / 2
            y = math.sin(a) * d
            if y > 0:
                y *= 0.12               # задната страна е почти плоска (там е стъклото)
            pts.append((x, -y - 0.005, z))
        return pts
    secs = [drop(-0.31, 0.12, 0.08), drop(-0.29, 0.19, 0.12), drop(-0.1, 0.205, 0.135), drop(0.15, 0.205, 0.135),
            drop(0.29, 0.19, 0.12), drop(0.31, 0.12, 0.08)]
    loft(secs, MATS["Paint"], subdiv=2, inset=0.0, name="mirror_house")
    box(-0.088, 0.088, -0.006, 0.0, -0.265, 0.265, MATS["Plastic"])          # рамка около стъклото
    # широкоъгълно огледало
    secs2 = [drop(-0.6, 0.1, 0.07), drop(-0.58, 0.16, 0.1), drop(-0.4, 0.16, 0.1), drop(-0.38, 0.1, 0.07)]
    loft(secs2, MATS["Paint"], subdiv=2, inset=0.0, name="mirror2")
    box(-0.07, 0.07, -0.004, 0.003, -0.57, -0.41, MATS["Mirror"])
    # рамене от вратата
    for z0, z1 in ((0.28, 0.24), (-0.25, -0.2), (-0.5, -0.47)):
        tube([(-0.33, -0.09, z0 - 0.02), (-0.2, -0.11, z0 + 0.02), (-0.08, -0.08, z1)], 0.017, MATS["Plastic"])
    box(-0.36, -0.3, -0.13, -0.04, -0.3, 0.32, MATS["Plastic"], bevel=0.02)     # основа на вратата


def part_bumper():
    """Броня: извита, обгръща ъглите; въздухозаборник, табела, фарове за мъгла, стъпала.
    Началото е в центъра на задната горна страна (там, където се допира до кабината)."""
    def sec(x, yf, top=1.34):
        prof = [(0.0, top), (yf + 0.05, top), (yf, top - 0.06), (yf - 0.012, top - 0.35), (yf + 0.0, top - 0.58),
                (yf + 0.05, top - 0.72), (yf + 0.12, top - 0.78), (0.0, top - 0.78)]
        return [(x, y, z - top) for (y, z) in prof]
    xs = [-1.25, -1.2, -1.1, -0.8, -0.4, 0.0, 0.4, 0.8, 1.1, 1.2, 1.25]
    secs = []
    for x in xs:
        t = abs(x) / 1.25
        yf = -0.3 + 0.2 * max(0.0, (t - 0.75) / 0.25) ** 2      # отстрани завива назад
        secs.append(sec(x, yf))
    loft(secs, MATS["Plastic"], subdiv=2, inset=0.0, name="bumper")
    # въздухозаборник с ламели
    box(-0.78, 0.78, -0.33, -0.29, -0.32, -0.12, MATS["DarkMetal"], bevel=0.02)
    for k in range(5):
        box(-0.74, 0.74, -0.335, -0.32, -0.3 + k * 0.038, -0.288 + k * 0.038, MATS["Plastic"])
    box(-0.26, 0.26, -0.33, -0.31, -0.6, -0.48, MATS["Plate"], bevel=0.008)       # табела
    for s in (-1, 1):
        # фар за мъгла в ниша
        cyl(0.085, 0.03, (s * 0.95, -0.305, -0.56), "Y", MATS["DarkMetal"], verts=28)
        lathe([(0.0, 0.0), (0.03, 0.006), (0.055, 0.02), (0.065, 0.03)], MATS["Chrome"], segs=24, name="fogrefl")
        rot_apply(PARTS[-1], rz=-math.pi / 2)
        PARTS[-1].location = (s * 0.95, -0.33, -0.56)
        bpy.ops.object.transform_apply(location=True)
        cyl(0.062, 0.01, (s * 0.95, -0.335, -0.56), "Y", MATS["HeadLight"], verts=24)
        # стъпала в ъглите (рифелова ламарина)
        for z in (-0.68, -0.36):
            box(*sorted((s * 1.02, s * 1.22)), -0.27, -0.05, z, z + 0.035, MATS["Checker"], bevel=0.008)


def part_visor():
    """Сенник над предното стъкло: тънък, извит профил. Началото е в средата на предния ръб."""
    xs = [-1.14, -1.1, -0.6, 0.0, 0.6, 1.1, 1.14]
    secs = []
    for x in xs:
        drop = 0.02 * (abs(x) / 1.14) ** 2
        prof = [(0.0, 0.0), (0.06, 0.03), (0.2, 0.05), (0.22, 0.02), (0.2, 0.025), (0.06, 0.008)]
        secs.append([(x, y, z - drop) for (y, z) in prof])
    loft(secs, MATS["Plastic"], subdiv=2, inset=0.0, name="visor")
    for x in (-0.7, 0.7):
        box(x - 0.03, x + 0.03, 0.12, 0.22, 0.03, 0.12, MATS["Plastic"], bevel=0.01)


def part_grille_frame():
    """Хромирана рамка на решетката: заоблен трапец от тръба. Началото е в центъра."""
    pts = []
    for (x, z) in ((-0.9, 0.38), (0.9, 0.38), (0.92, 0.33), (0.86, -0.36), (0.8, -0.4), (-0.8, -0.4), (-0.86, -0.36), (-0.92, 0.33), (-0.9, 0.38)):
        pts.append((x, 0.0, z))
    tube(pts, 0.022, MATS["Chrome"], sides=12)


def part_front_fender():
    """Преден калник: арка с извит профил и ръб, който обгръща колелото; калобран отзад.
    Началото е в центъра на колелото, външният ръб на калника е при x = 0."""
    R = 0.6
    secs = []
    for k in range(25):
        a = math.radians(-12 + 204 * k / 24)        # от отпред-долу, през горе, до отзад-долу
        ca, sa = math.cos(a), math.sin(a)
        prof = [(-0.3, 0.0), (-0.02, 0.0), (0.0, 0.015), (0.012, 0.055), (0.0, 0.1), (-0.04, 0.11), (-0.3, 0.1)]
        secs.append([(x, -ca * (R + dr), sa * (R + dr)) for (x, dr) in prof])
    loft(secs, MATS["Plastic"], subdiv=1, inset=0.0, name="fender")
    # калобран с релефни ребра
    box(-0.3, 0.0, 0.62, 0.64, -0.55, 0.05, MATS["Rubber"], bevel=0.008)
    for k in range(6):
        box(-0.28, -0.02, 0.638, 0.648, -0.5 + k * 0.09, -0.47 + k * 0.09, MATS["Rubber"])


def part_steps():
    """Стъпала под вратата: заоблена кутия, две стъпала от рифелова ламарина с хромиран ръб,
    вертикална дръжка. Началото е в предния горен външен ъгъл (x = 0 е външната страна)."""
    L, H = 0.44, 0.78
    secs = []
    for y in (0.0, 0.02, L - 0.02, L):
        inset = 0.015 if y in (0.0, L) else 0.0
        secs.append([(x, y, z) for (x, z) in [(-0.25, -H), (-0.03 - inset, -H), (-inset, -H + 0.04), (-inset, -0.03),
                                              (-0.03 - inset, 0.0), (-0.25, 0.0)]])
    loft(secs, MATS["Plastic"], subdiv=1, inset=0.0, name="stepbox")
    for z in (-0.68, -0.36):
        box(-0.24, 0.0, 0.04, L - 0.04, z - 0.06, z, MATS["DarkMetal"])            # ниша
        box(-0.235, -0.01, 0.05, L - 0.05, z - 0.065, z - 0.04, MATS["Checker"])    # стъпало
        box(-0.02, 0.008, 0.04, L - 0.04, z - 0.042, z - 0.03, MATS["Chrome"])      # ръб
    tube([(0.02, L - 0.03, -0.2), (0.05, L - 0.03, -0.1), (0.05, L - 0.03, 0.45), (0.02, L - 0.03, 0.55)], 0.016, MATS["Chrome"])


def part_fuel_tank():
    """Резервоар в D-форма (плоската страна към рамата), алуминий, два колана, капачка и стъпало.
    Началото е в центъра; дължина по Y 1.5 м."""
    def d_sec(y, s=1.0):
        pts = []
        for k in range(13):
            a = math.radians(-90 + 180 * k / 12)
            pts.append((0.06 + math.cos(a) * 0.3 * s, y, math.sin(a) * 0.32 * s))
        pts.append((-0.12, y, 0.3 * s))
        pts.append((-0.12, y, -0.3 * s))
        return pts
    secs = [d_sec(-0.75, 0.94), d_sec(-0.73, 1.0), d_sec(0.73, 1.0), d_sec(0.75, 0.94)]
    loft(secs, MATS["Alu"], subdiv=1, inset=0.0, name="tank")
    for y in (-0.45, 0.45):
        secs = [[(x * 1.03, y + dy, z * 1.03) for (x, _, z) in d_sec(0)] for dy in (-0.035, 0.035)]
        loft(secs, MATS["Plastic"], subdiv=1, inset=0.0, name="strap")
        box(-0.2, -0.12, y - 0.03, y + 0.03, -0.38, 0.38, MATS["DarkMetal"])
    cyl(0.055, 0.04, (0.1, -0.15, 0.33), "Z", MATS["Chrome"], verts=20)
    cyl(0.04, 0.02, (0.1, -0.15, 0.355), "Z", MATS["DarkMetal"], verts=16)
    box(0.0, 0.34, -0.25, 0.25, 0.322, 0.34, MATS["Checker"])                    # стъпало отгоре


def part_tail_light():
    """Задна светлинна група: корпус с 4 секции (габарит, мигач, стоп, заден ход) и катафот.
    Началото е в центъра на гърба (+Y е назад)."""
    W, H = 0.5, 0.17
    secs = [rrect(0, 0, W, H, 0.03, -0.05), rrect(0, 0, W, H, 0.03, 0.0), rrect(0, 0, W - 0.006, H - 0.006, 0.028, 0.006)]
    for s in secs:
        s.reverse()
    loft(secs, MATS["Plastic"], subdiv=1, inset=0.0, name="tl_house")
    xs = [(-0.23, -0.13, "TailLight"), (-0.12, -0.02, "TailLight"), (-0.01, 0.09, "Amber"), (0.1, 0.22, "HeadLight")]
    for (x0, x1, m) in xs:
        box(x0, x1, 0.004, 0.012, -0.065, 0.065, MATS[m], bevel=0.006)
    cyl(0.03, 0.01, (0.17, 0.014, -0.11), "Y", MATS["Reflex"], verts=16)


def build_library():
    make_part("headlight", part_headlight)
    make_part("mirror", part_mirror)
    make_part("bumper", part_bumper)
    make_part("visor", part_visor)
    make_part("grille_frame", part_grille_frame)
    make_part("front_fender", part_front_fender)
    make_part("steps", part_steps)
    make_part("fuel_tank", part_fuel_tank)
    make_part("tail_light", part_tail_light)


# ------------------------------------------------------------------ влекач
# Габарити (съвпадат с физиката в truck.gd): колела x ±1.1, предна ос y=-2.5,
# задни оси y=1.6 и 2.9, радиус 0.55; седло y=2.2, горна част z=1.235.

RAKE = 0.065                       # наклон на предната стена назад

def front_y(z):
    return -3.62 + (z - 1.3) * RAKE

FRONT_TILT = math.atan(RAKE)

def on_front(x0, x1, z0, z1, depth, out, m, bevel=0.0, name="front", segs=2):
    """Детайл, легнал върху наклонената предна стена (out: колко излиза пред нея)."""
    zc = (z0 + z1) / 2
    yc = front_y(zc) - out + depth / 2
    b = box(x0, x1, yc - depth / 2, yc + depth / 2, z0, z1, m, bevel=bevel, name=name, segs=segs)
    return rot_apply(b, rx=-FRONT_TILT, pivot=(0, yc, zc))

def cab_section(y_at, w, wt, z0, z1, r=0.2):
    """Напречно сечение на кабината (затворен контур), y_at(z) дава y за всяка височина."""
    pts2 = [(-w, z0), (w, z0), (w, z0 + 0.08), (w, z0 + (z1 - z0) * 0.55), (wt, z1 - r),
            (wt - r * 0.9, z1), (-(wt - r * 0.9), z1), (-wt, z1 - r), (-w, z0 + (z1 - z0) * 0.55), (-w, z0 + 0.08)]
    return [(x, y_at(z), z) for (x, z) in pts2]

def build_cab():
    P = MATS["Paint"]
    secs = [
        cab_section(lambda z: front_y(z), 1.17, 1.1, 1.32, 3.12, 0.16),
        cab_section(lambda z: front_y(z) + 0.05, 1.215, 1.15, 1.3, 3.2, 0.2),
        cab_section(lambda z: -3.3, 1.225, 1.16, 1.3, 3.78, 0.25),
        cab_section(lambda z: -2.95, 1.225, 1.16, 1.3, 3.97, 0.25),
        cab_section(lambda z: -1.32, 1.225, 1.16, 1.3, 3.97, 0.25),
        cab_section(lambda z: -1.22, 1.2, 1.14, 1.32, 3.94, 0.22),
    ]
    cab = loft(secs, P, subdiv=2, inset=0.05, name="cab")
    # дебелина на ламарината: вътрешната повърхност е облицовка – отвътре няма дупки
    cab.data.materials.append(MATS["Liner"])
    sol = cab.modifiers.new("shell", "SOLIDIFY")
    sol.thickness = 0.04
    sol.offset = -1.0
    sol.use_even_offset = True
    sol.material_offset = 1
    sol.material_offset_rim = 1
    bpy.context.view_layer.objects.active = cab
    bpy.ops.object.modifier_apply(modifier=sol.name)
    # отпред (около стъклото и под него) облицовката е тъмна като таблото
    cab.data.materials.append(MATS["Interior"])
    dark = len(cab.data.materials) - 1
    for f in cab.data.polygons:
        c = f.center
        if f.material_index == 1 and c.y < -3.15 and c.z < 3.15:
            f.material_index = dark
    # отвори за стъклата (минават през двете стени; ръбовете стават рамки)
    cutters = []
    zc = (2.28 + 3.06) / 2
    yc = front_y(zc)
    c = _cutter(-1.03, 1.03, yc - 0.3, yc + 0.12, 2.28, 3.06)
    rot_apply(c, rx=-FRONT_TILT, pivot=(0, yc, zc))
    cutters.append(c)
    for s in (-1, 1):
        cutters.append(_cutter(*sorted((s * 1.1, s * 1.5)), -3.4, -2.47, 2.26, 3.09))
    for c in cutters:
        mod = cab.modifiers.new("cut", "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.object = c
        mod.solver = "EXACT"
        mod.material_mode = "TRANSFER"
        bpy.context.view_layer.objects.active = cab
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for c in cutters:
        bpy.data.objects.remove(c, do_unlink=True)
    return cab


def _cutter(x0, x1, y0, y1, z0, z1):
    """Кутия за изрязване (не влиза в модела)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(x1 - x0, y1 - y0, z1 - z0), verts=bm.verts)
    bmesh.ops.translate(bm, vec=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), verts=bm.verts)
    ob = _obj("cutter", bm)
    ob.data.materials.append(MATS["Interior"])      # ръбовете на отвора са тъмни, не с боята
    return ob

def roof_z(cab, y, x=0.0):
    """Височината на покрива на кабината (след заглаждането) около точка y."""
    best = 0.0
    for v in cab.data.vertices:
        if abs(v.co.y - y) < 0.08 and abs(v.co.x - x) < 0.3:
            best = max(best, v.co.z)
    return best

def build_tractor():
    global PARTS
    reset_scene()
    PARTS = []
    MIRRORS.clear()
    P, W = MATS["Paint"], MATS["PaintWhite"]
    PL, CH, DM = MATS["Plastic"], MATS["Chrome"], MATS["DarkMetal"]
    cab = build_cab()
    RZ = roof_z(cab, -3.0)
    build_library()
    # странични удължители зад кабината и бели декоративни панели
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.14, s * 1.19))
        box(x0, x1, -1.25, -0.9, 1.6, 3.88, P, bevel=0.02)
        wx0, wx1 = sorted((s * 1.215, s * 1.245))
        box(wx0, wx1, -3.0, -1.35, 3.25, 3.4, W, bevel=0.015)                  # горна лента
        box(wx0, wx1, -2.2, -1.35, 2.0, 2.12, W, bevel=0.015)                  # лента по вратата
    # --- отпред: рамка на стъклото, стъкло, сенник, чистачки
    # рамка на предното стъкло: 4 летви (вътре е празно, за да се вижда от кабината)
    on_front(-1.1, 1.1, 2.2, 2.27, 0.04, 0.006, PL, name="wsframe")
    on_front(-1.1, 1.1, 3.05, 3.12, 0.04, 0.006, PL, name="wsframe")
    on_front(-1.1, -1.03, 2.2, 3.12, 0.04, 0.006, PL, name="wsframe")
    on_front(1.03, 1.1, 2.2, 3.12, 0.04, 0.006, PL, name="wsframe")
    on_front(-1.03, 1.03, 2.26, 3.06, 0.02, 0.02, MATS["Glass"], bevel=0.02, name="windshield")
    place("visor", (0, front_y(3.14) - 0.2, 3.14), rx=-FRONT_TILT)
    for x in (-0.5, 0.42):
        on_front(x - 0.45, x + 0.35, 2.29, 2.31, 0.02, 0.035, PL, name="wiper")
    # решетка: трапец от хоризонтални ламели + рамка
    on_front(-0.92, 0.92, 1.4, 2.16, 0.04, 0.012, PL, bevel=0.03, name="grille_base")
    for i in range(6):
        z = 1.47 + i * 0.115
        w = 0.88 - i * 0.025
        on_front(-w, w, z, z + 0.055, 0.04, 0.05, CH if i in (0, 3, 5) else MATS["Alu"], bevel=0.015, name="slat")
    place("grille_frame", (0, front_y(1.78) - 0.035, 1.78), rx=-FRONT_TILT)
    on_front(-0.16, 0.16, 1.96, 2.1, 0.03, 0.065, CH, bevel=0.02, name="badge")
    on_front(-0.11, 0.11, 1.99, 2.07, 0.02, 0.08, PL, name="badge_in")
    # фарове (част от библиотеката)
    for s in (-1, 1):
        place("headlight", (s * 1.06, front_y(1.52) - 0.028, 1.52), rx=-FRONT_TILT, mirror=(s < 0))
        # тъмни ъглови панели (A-колони) към страничните стъкла
        on_front(*sorted((s * 1.1, s * 1.19)), 2.2, 3.1, 0.03, 0.005, PL, name="apillar")
    # броня (част от библиотеката)
    place("bumper", (0, -3.5, 1.34))
    # --- отстрани: стъкла на вратите, рамки, процепи, дръжки, огледала
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.19, s * 1.232))
        win = [(-3.42, 2.25), (-2.45, 2.25), (-2.45, 3.1), (-3.3, 3.1)]
        for (ya, yb, za, zb) in ((-3.44, -2.43, 2.22, 2.27), (-3.44, -2.43, 3.08, 3.13),
                                 (-3.44, -3.39, 2.22, 3.13), (-2.48, -2.43, 2.22, 3.13)):
            box(x0, x1, ya, yb, za, zb, PL)                                       # гумена рамка
        gx0, gx1 = sorted((s * 1.2, s * 1.238))
        box(gx0, gx1, -3.4, -2.47, 2.26, 3.09, MATS["Glass"], bevel=0.015)
        # процепи на вратата (вертикален отпред и отзад, хоризонтален долу)
        sx0, sx1 = sorted((s * 1.222, s * 1.234))
        box(sx0, sx1, -2.43, -2.41, 1.32, 3.13, PL)
        box(sx0, sx1, -3.5, -3.48, 1.32, 2.2, PL)
        box(sx0, sx1, -3.5, -2.41, 1.32, 1.34, PL)
        hx0, hx1 = sorted((s * 1.225, s * 1.26))
        box(hx0, hx1, -2.68, -2.5, 1.98, 2.03, CH, bevel=0.01)
        # огледало (част от библиотеката); стъклото с картина отзад е отделно (MIRRORS)
        place("mirror", (s * 1.58, -3.376, 2.72), mirror=(s < 0))
        MIRRORS.append(("MirrorL" if s > 0 else "MirrorR", s * 1.58, -3.372, 2.72, 0.17, 0.52))
        # предни калници, калобран и стъпала
        place("front_fender", (s * 1.235, -2.5, 0.55), mirror=(s < 0))
        place("steps", (s * 1.21, -1.86, 1.32), mirror=(s < 0))
        # габаритни светлини отстрани
        box(*sorted((s * 1.236, s * 1.25)), -3.5, -3.42, 1.45, 1.52, MATS["Amber"])
    # покрив: светлини, антени, клаксони
    LZ = RZ + 0.09
    cyl(0.028, 1.95, (0, -3.02, LZ), "X", CH, verts=12)
    for s in (-1, 1):
        tube([(s * 0.97, -3.02, LZ), (s * 0.97, -2.8, roof_z(cab, -2.8, s * 0.9) - 0.02)], 0.022, CH)
    for i in range(6):
        x = -0.75 + i * 0.3
        cyl(0.075, 0.12, (x, -3.08, LZ), "Y", CH, verts=20, bevel=0.01)
        cyl(0.063, 0.02, (x, -3.15, LZ), "Y", MATS["HeadLight"], verts=20)
    for s in (-1, 1):
        rz = roof_z(cab, -1.6, s * 0.9)
        cyl(0.012, 0.55, (s * 0.9, -1.6, rz + 0.26), "Z", PL, verts=6)
        cyl(0.045, 0.35, (s * 0.35, -1.7, roof_z(cab, -1.7, s * 0.35) + 0.03), "Y", CH, verts=12, r2=0.07)
    # --- интериор (по-подробен): табло, уреди, конзола, волан, седалки, врати, таван
    IN, TR, LI, FA, LE = MATS["Interior"], MATS["Trim"], MATS["Liner"], MATS["Fabric"], MATS["Leather"]
    # под със стелки, таван, задна стена
    box(-1.16, 1.16, -3.5, -1.3, 1.31, 1.35, MATS["Floor"])
    box(-0.98, 0.98, -3.05, -1.3, 3.68, 3.72, LI)
    box(-1.14, 1.14, -1.34, -1.3, 1.35, 3.76, TR)
    for s in (-1, 1):
        box(s * 0.55 - 0.3, s * 0.55 + 0.3, -3.25, -2.55, 1.35, 1.365, MATS["Rubber"], bevel=0.01)
    # странична облицовка: врата (под прозореца), над прозореца, спалня
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.12, s * 1.165))
        box(x0, x1, -3.52, -1.3, 1.35, 2.27, TR)
        box(*sorted((s * 1.06, s * 1.12)), -3.3, -1.3, 3.08, 3.5, LI)
        box(x0, x1, -2.46, -1.3, 2.2, 3.15, FA)
        # подлакътник, дръжка, бутони за стъклата, високоговорител, джоб
        ax0, ax1 = sorted((s * 0.98, s * 1.125))
        box(ax0, ax1, -3.2, -2.55, 1.92, 2.02, LE, bevel=0.03, segs=3)
        box(*sorted((s * 1.02, s * 1.125)), -3.15, -2.6, 1.84, 1.92, IN, bevel=0.02)
        box(*sorted((s * 1.06, s * 1.12)), -2.9, -2.72, 2.06, 2.12, MATS["Chrome"], bevel=0.01)
        tex_quad("SwitchTex", (s * 1.0, -2.85, 2.025), 0.12, 0.07, yaw=0, pitch=-math.pi / 2, face="up")
        cyl(0.085, 0.015, (s * 1.115, -3.25, 1.6), "X", MATS["Chrome"], verts=24)
        cyl(0.075, 0.02, (s * 1.115, -3.25, 1.6), "X", IN, verts=24)
        for k in range(5):
            cyl(0.012, 0.025, (s * 1.11, -3.25 + (k - 2) * 0.03, 1.6), "X", MATS["Plastic"], verts=6)
        box(*sorted((s * 1.08, s * 1.125)), -3.3, -2.7, 1.45, 1.58, IN, bevel=0.02)
        box(*sorted((s * 1.0, s * 1.17)), -3.6, -3.44, 1.35, 2.32, IN)          # ъгълът до таблото
        # облицовка на предните колони (до стъклото)
        b = box(*sorted((s * 1.04, s * 1.13)), -3.52, -3.38, 2.2, 3.12, IN, bevel=0.02)
    # таван над стъклото, таванна конзола с отделения, тахограф и лампи
    box(-1.0, 1.0, -3.32, -3.05, 3.1, 3.48, LI)
    box(-1.0, 1.0, -3.1, -2.85, 3.48, 3.7, TR, bevel=0.05, segs=3)
    for x in (-0.74, -0.25, 0.25, 0.74):
        box(x - 0.22, x + 0.22, -2.86, -2.84, 3.51, 3.67, IN, bevel=0.01)
        box(x - 0.05, x + 0.05, -2.84, -2.83, 3.55, 3.57, MATS["Chrome"])
    tex_quad("TachoTex", (0.0, -2.835, 3.6), 0.36, 0.09, yaw=0, pitch=0)
    for x in (-0.5, 0.5):
        cyl(0.03, 0.01, (x, -2.5, 3.715), "Z", MATS["Gauge"], verts=16)
    # сенници
    for s in (-1, 1):
        b = box(s * 0.52 - 0.33, s * 0.52 + 0.33, -3.33, -3.3, 2.94, 3.2, FA, bevel=0.02)
        rot_apply(b, rx=0.55, pivot=(0, -3.32, 3.18))

    # табло: извита форма, по-дълбока откъм шофьора
    def dash_sec(x, yf, ztop):
        prof = [(-3.5, 1.36), (-3.5, 2.0), (-3.42, ztop), (yf - 0.12, ztop + 0.02), (yf - 0.02, ztop - 0.05),
                (yf, ztop - 0.18), (yf + 0.01, 1.75), (yf - 0.06, 1.5), (yf - 0.18, 1.37)]
        return [(x, y, z) for (y, z) in prof]
    secs = []
    for (x, yf, zt) in ((-1.12, -3.12, 2.06), (-0.75, -3.1, 2.07), (-0.4, -3.04, 2.08), (-0.1, -2.98, 2.07),
                        (0.2, -3.0, 2.0), (0.55, -3.02, 1.98), (0.9, -3.0, 2.0), (1.12, -3.04, 2.04)):
        secs.append(dash_sec(x, yf, zt))
    loft(secs, IN, subdiv=2, inset=0.03, name="dash")
    # корпус над уредите
    hood = []
    for x in (0.2, 0.3, 0.55, 0.8, 0.9):
        e = 0.0 if 0.25 < x < 0.85 else -0.05
        prof = [(-3.24, 2.27 + e), (-3.22, 2.33 + e), (-3.1, 2.37 + e), (-2.98, 2.34 + e), (-2.95, 2.3 + e), (-2.99, 2.29 + e), (-3.12, 2.31 + e)]
        hood.append([(x, y, z) for (y, z) in prof])
    loft(hood, IN, subdiv=2, inset=0.01, name="hood")
    box(0.22, 0.88, -3.22, -3.08, 1.98, 2.3, IN)                                          # фон зад уредите
    tex_quad("ClusterTex", (0.55, -3.06, 2.13), 0.6, 0.234, yaw=0, pitch=math.radians(-12))
    # гланцова рамка около уредите и алуминиева лайсна по цялото табло
    for (x0, x1, z0, z1) in ((0.23, 0.87, 2.0, 2.015), (0.23, 0.87, 2.247, 2.262), (0.23, 0.245, 2.0, 2.262), (0.855, 0.87, 2.0, 2.262)):
        b = box(x0, x1, -3.07, -3.055, z0, z1, MATS["Plastic"])
    secs = []
    for (x, yf) in ((-1.1, -3.13), (-0.6, -3.07), (-0.1, -3.0), (0.2, -3.02), (0.55, -3.04), (0.9, -3.02), (1.1, -3.06)):
        secs.append([(x, yf + dy, z) for (dy, z) in ((0.0, 1.9), (0.012, 1.9), (0.012, 1.925), (0.0, 1.925))])
    loft(secs, MATS["Alu"], subdiv=1, inset=0.0, name="dash_trim")
    # дюзи и декоративна лайсна по таблото
    # кръгли дюзи с хромиран пръстен в краищата на таблото
    for vx in (-1.0, 1.02):
        cyl(0.07, 0.03, (vx, -3.06 if vx < 0 else -3.02, 1.96), "Y", MATS["Plastic"], verts=28)
        lathe([(0.064, -0.006), (0.075, 0.0), (0.064, 0.008)], MATS["Chrome"], segs=28, name="vent_ring")
        rot_apply(PARTS[-1], rz=-math.pi / 2)
        PARTS[-1].location = (vx, (-3.06 if vx < 0 else -3.02) - 0.016, 1.96)
        bpy.ops.object.transform_apply(location=True)
        for k in range(4):
            box(vx - 0.055, vx + 0.055, (-3.075 if vx < 0 else -3.035), (-3.07 if vx < 0 else -3.03), 1.925 + k * 0.022, 1.93 + k * 0.022, MATS["Alu"])
    for vx in (-0.62, 0.12):
        box(vx - 0.09, vx + 0.09, -3.04 if vx < 0 else -2.96, -3.0 if vx < 0 else -2.92, 1.93, 2.0, MATS["Plastic"], bevel=0.008)
        for k in range(4):
            box(vx - 0.08, vx + 0.08, -3.005 if vx < 0 else -2.925, -2.995 if vx < 0 else -2.915, 1.94 + k * 0.016, 1.946 + k * 0.016, MATS["Alu"])
    box(-1.1, 1.1, -3.08, -3.06, 1.86, 1.875, MATS["Alu"])
    # жабка
    box(-0.95, -0.45, -3.11, -3.09, 1.55, 1.75, TR, bevel=0.01)
    box(-0.75, -0.65, -3.09, -3.08, 1.72, 1.74, MATS["Chrome"])
    # централна конзола: наклонена към шофьора, с екран и бутони
    cons = box(-0.36, 0.2, -3.08, -2.98, 1.45, 2.1, TR, bevel=0.03, segs=3)
    rot_apply(cons, rz=-0.28, pivot=(-0.08, -3.03, 1.75))         # обърната към шофьора
    tex_quad("NavScreen", (-0.08, -2.965, 1.94), 0.42, 0.235, yaw=-0.28, pitch=math.radians(-6))
    tex_quad("SwitchTex", (-0.08, -2.962, 1.66), 0.34, 0.2, yaw=-0.28, pitch=math.radians(-4))
    # долна конзола между седалките, скоростен лост с маншон, поставки за чаши
    box(-0.28, 0.12, -3.0, -2.3, 1.35, 1.62, IN, bevel=0.04, segs=3)
    lathe([(0.0, 0.0), (0.06, 0.0), (0.035, 0.12), (0.012, 0.2)], LE, segs=16, loc=(0, 0, 0), name="boot")
    rot_apply(PARTS[-1], ry=-math.pi / 2)
    PARTS[-1].location = (0.1, -2.7, 1.62)
    bpy.ops.object.transform_apply(location=True)
    tube([(0.1, -2.7, 1.7), (0.11, -2.68, 1.88)], 0.012, MATS["Chrome"])
    lathe([(0.0, -0.05), (0.035, -0.04), (0.04, 0.0), (0.032, 0.04), (0.0, 0.05)], LE, segs=16, loc=(0, 0, 0), name="knob")
    rot_apply(PARTS[-1], ry=-math.pi / 2)
    PARTS[-1].location = (0.11, -2.68, 1.92)
    bpy.ops.object.transform_apply(location=True)
    for cx in (-0.2, -0.08):
        cyl(0.04, 0.02, (cx, -2.45, 1.615), "Z", MATS["Plastic"], verts=16)
    # педали
    for px in (0.38, 0.55, 0.72):
        b = box(px - 0.05, px + 0.05, -3.32, -3.3, 1.4, 1.6, MATS["Alu"], bevel=0.01)
        rot_apply(b, rx=0.4, pivot=(px, -3.31, 1.5))
    # кормилна колона с лостчета
    tube([(0.55, -3.0, 1.78), (0.55, -2.85, 2.06), (0.55, -2.76, 2.16)], 0.055, IN)     # кормилна колона до волана
    box(0.48, 0.62, -3.04, -2.9, 1.82, 1.94, IN, bevel=0.03)
    for s in (-1, 1):
        tube([(0.55 + s * 0.06, -2.93, 1.9), (0.55 + s * 0.2, -2.91, 1.91)], 0.008, IN)

    # седалки: ергономична облегалка със странични опори, седалка, глава, подлакътници, колан
    def seat(cx):
        prof = [(-0.27, 0.07), (0.27, 0.07), (0.29, -0.03), (0.25, -0.11), (0.19, -0.07), (0.12, -0.03),
                (-0.12, -0.03), (-0.19, -0.07), (-0.25, -0.11), (-0.29, -0.03)]
        back = []
        for (z, w) in ((1.72, 1.0), (1.95, 1.0), (2.2, 0.96), (2.42, 0.9), (2.55, 0.82)):
            back.append([(cx + x * w, -1.98 + y, z) for (x, y) in prof])
        ob = loft(back, FA, subdiv=2, inset=0.03, name="seatback")
        rot_apply(ob, rx=-0.16, pivot=(cx, -1.98, 1.72))
        cprof = [(-0.27, 0.0), (0.27, 0.0), (0.285, 0.1), (0.23, 0.17), (0.16, 0.12), (-0.16, 0.12), (-0.23, 0.17), (-0.285, 0.1)]
        cush = []
        for (y, w) in ((-2.6, 0.94), (-2.5, 1.0), (-2.25, 1.0), (-2.05, 0.98)):
            cush.append([(cx + x * w, y, 1.56 + z) for (x, z) in cprof])
        loft(cush, FA, subdiv=2, inset=0.03, name="cushion")
        box(cx - 0.17, cx + 0.17, -2.42, -2.18, 1.36, 1.56, DM, bevel=0.02)            # окачване
        box(cx - 0.19, cx + 0.19, -2.45, -2.15, 1.38, 1.43, MATS["Rubber"])           # маншон
        b = box(cx - 0.15, cx + 0.15, -1.98, -1.86, 2.6, 2.84, LE, bevel=0.05, segs=3)
        rot_apply(b, rx=-0.16, pivot=(cx, -1.98, 1.72))
        for a in (-1, 1):
            box(cx + a * 0.31 - 0.035, cx + a * 0.31 + 0.035, -2.4, -2.02, 1.88, 1.95, LE, bevel=0.02)
        tube([(cx - 0.22, -1.92, 2.55), (cx - 0.05, -2.07, 2.1), (cx + 0.2, -2.12, 1.7)], 0.012, MATS["Plastic"])
    seat(0.55)
    seat(-0.55)
    # спалня и набрана завеса
    box(-1.1, 1.1, -1.95, -1.36, 1.35, 1.9, IN)
    box(-1.08, 1.08, -1.93, -1.38, 1.9, 2.0, FA, bevel=0.03)
    cur = []
    for z in (2.05, 2.9, 3.78):
        loop = []
        xs = [(-1.12 + 2.24 * i / 40) for i in range(41)]
        for x in xs:
            loop.append((x, -1.58 + 0.035 * math.sin(x * 16.0), z))
        for x in reversed(xs):
            loop.append((x, -1.565 + 0.035 * math.sin(x * 16.0), z))
        cur.append(loop)
    loft(cur, MATS["Curtain"], subdiv=0, inset=0.0, name="curtain")
    box(-1.12, 1.12, -1.6, -1.55, 3.78, 3.82, MATS["Chrome"])

    # волан – отделен възел, върти се с кормилото (оста е Z на обекта, горе е +Y)
    n0 = len(PARTS)
    RW = 0.3                                                   # радиус до средата на гривната (Ø ~66 см)
    ring = [(RW + 0.026 * math.cos(a), 0.034 * math.sin(a)) for a in [i * math.pi * 2 / 16 for i in range(17)]]
    lathe([(r, x) for (r, x) in ring], LE, segs=64, name="w_ring")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    # хромирана вътрешна лайсна на гривната
    lathe([(RW - 0.028, -0.006), (RW - 0.031, 0.0), (RW - 0.028, 0.006)], MATS["Chrome"], segs=64, name="w_trim")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    # спици: широки при главината, стесняват се към гривната, леко вдлъбнати
    for ang in (0.28, math.pi - 0.28, math.pi / 2):          # две странични (леко надолу) и долна
        ca, sa = math.cos(ang), math.sin(ang)
        secs = []
        for (t, w, h) in ((0.07, 0.075, 0.03), (0.15, 0.06, 0.026), (0.23, 0.045, 0.022), (RW - 0.015, 0.038, 0.02)):
            cx, cy = ca * t, sa * t
            px, py = -sa, ca
            secs.append([(cx + px * w / 2 * u, cy + py * w / 2 * u, h / 2 * v - 0.01)
                         for (u, v) in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        loft(secs, TR, subdiv=1, inset=0.0, name="spoke")
        tube([(ca * 0.08, sa * 0.08, 0.008), (ca * (RW - 0.03), sa * (RW - 0.03), 0.006)], 0.005, MATS["Alu"])
    # централна възглавница (въздушна): заоблен купол
    pad = [rrect(0, 0, 0.17, 0.14, 0.05, 0.0), rrect(0, 0, 0.175, 0.145, 0.05, 0.02),
           rrect(0, 0, 0.16, 0.13, 0.045, 0.04), rrect(0, 0, 0.12, 0.09, 0.035, 0.05)]
    pad = [[(x, z, y - 0.015) for (x, y, z) in sec] for sec in pad]
    loft(pad, LE, subdiv=2, inset=0.0, name="pad")
    lathe([(0.03, -0.003), (0.034, 0.0), (0.03, 0.003)], MATS["Chrome"], segs=24, name="logo")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    PARTS[-1].location = (0, 0, 0.038)
    bpy.ops.object.transform_apply(location=True)
    cyl(0.028, 0.004, (0, 0, 0.037), "Z", MATS["Screen"], verts=24)
    # бутони на лявата и дясната спица
    for s in (-1, 1):
        tex_quad("WheelBtnTex", (s * 0.15, 0.03, 0.012), 0.08, 0.04, yaw=0, pitch=0, face="z", angle=0.0)
    wparts = PARTS[n0:]
    del PARTS[n0:]
    sw = join("SteeringWheel", wparts)
    sw.location = (0.55, -2.72, 2.2)                         # ~45 см под очите и ~45 см пред тях (като в ETS2)
    sw.rotation_euler = (math.radians(-46), 0, 0)

    # стрелки на уредите (отделни възли)
    for (nname, nx) in (("NeedleSpeed", 0.55 + 0.145), ("NeedleRPM", 0.55 - 0.145)):
        n0 = len(PARTS)
        box(-0.004, 0.004, -0.004, 0.0, -0.014, 0.08, MATS["Needle"])
        cyl(0.012, 0.008, (0, -0.004, 0), "Y", MATS["Plastic"], verts=12)
        nparts = PARTS[n0:]
        del PARTS[n0:]
        nd = join(nname, nparts)
        nd.location = (nx, -3.055, 2.14)
        nd.rotation_euler = (math.radians(-12), 0, 0)
    # --- шаси: греди, траверси, мостове, окачване
    for s in (-1, 1):
        box(*sorted((s * 0.36, s * 0.48)), -3.4, 3.55, 0.78, 1.08, DM, bevel=0.01)
    for y in (-0.8, 0.9, 2.25, 3.3):
        box(-0.48, 0.48, y - 0.05, y + 0.05, 0.8, 1.05, DM)
    for y in (-2.5, 1.6, 2.9):
        cyl(0.07, 1.9, (0, y, 0.55), "X", DM, verts=12)                               # ос / мост
        if y > 0:
            lathe([(0.0, -0.16), (0.2, -0.14), (0.24, 0.0), (0.2, 0.14), (0.0, 0.16)], DM, segs=20,
                  loc=(0, y, 0.55), name="diff")
            for s in (-1, 1):
                cyl(0.12, 0.25, (s * 0.62, y, 0.9), "Z", MATS["Rubber"], verts=20, bevel=0.03)   # въздушна възглавница
                tube([(s * 0.62, y + 0.2, 0.6), (s * 0.55, y + 0.25, 1.0)], 0.03, MATS["Alu"])  # амортисьор
    tube([(0, -1.4, 0.7), (0, 1.3, 0.62)], 0.045, DM)                                     # кардан
    tube([(0, 1.9, 0.62), (0, 2.75, 0.6)], 0.04, DM)
    # дясно: резервоар с колани и капачка; AdBlue
    place("fuel_tank", (0.86, -0.45, 0.78))
    box(0.7, 1.12, 0.4, 0.75, 0.55, 0.98, MATS["PaintWhite"], bevel=0.05)
    cyl(0.045, 0.04, (0.95, 0.58, 1.0), "Z", MATS["Blue"], verts=12)
    # ляво: акумулатори, ауспух (шумозаглушител), въздушни балони
    box(-1.18, -0.6, -1.25, -0.25, 0.48, 1.05, PL, bevel=0.04)
    box(-1.19, -0.62, -1.2, -0.3, 1.02, 1.07, MATS["Checker"], bevel=0.01)
    box(-1.15, -0.55, -0.2, 0.75, 0.48, 1.08, MATS["Alu"], bevel=0.06, segs=3)          # шумозаглушител
    tube([(-0.85, 0.75, 0.7), (-0.85, 1.05, 0.55), (-0.85, 1.25, 0.42)], 0.05, DM)
    for y in (0.95, 3.25):
        cyl(0.13, 0.7, (-0.7, y, 0.62), "X", MATS["Alu"], verts=20, bevel=0.03)
    # мостик зад кабината, спирални маркучи
    box(-0.5, 0.5, -1.0, -0.5, 1.12, 1.16, MATS["Checker"], bevel=0.01)
    tube(helix((0.25, -0.95, 2.6), (0.25, 1.4, 1.5), 0.07, 9), 0.014, MATS["HoseRed"])
    tube(helix((0.1, -0.95, 2.55), (0.1, 1.4, 1.45), 0.07, 9), 0.014, MATS["HoseYellow"])
    tube([(-0.05, -0.95, 2.5), (-0.05, -0.3, 2.0), (-0.05, 1.4, 1.5)], 0.018, PL)
    box(-0.4, 0.4, -1.05, -0.95, 2.35, 2.75, DM, bevel=0.01)
    # седло: плоча с рампи и челюсти
    lathe([(0.0, -0.06), (0.68, -0.06), (0.7, -0.03), (0.7, 0.03), (0.0, 0.03)], DM, segs=36, name="fw")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    PARTS[-1].location = (0, 2.2, 1.2)
    bpy.ops.object.transform_apply(location=True)
    box(-0.09, 0.09, 2.2, 2.92, 1.21, 1.245, PL)
    for s in (-1, 1):
        b = box(*sorted((s * 0.25, s * 0.6)), 2.75, 3.15, 1.12, 1.16, DM)
        rot_apply(b, rx=0.35, pivot=(0, 2.75, 1.16))
        box(*sorted((s * 0.3, s * 0.44)), 1.9, 2.5, 1.0, 1.16, DM)
    cyl(0.03, 0.4, (0.55, 2.2, 1.15), "X", MATS["HoseRed"], verts=8)                       # лост
    # задни калници с конзоли, калобрани, светлинна греда
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.8, s * 1.45))
        box(x0, x1, 0.95, 3.55, 1.17, 1.21, PL, bevel=0.015)
        box(x0, x1, 0.95, 1.0, 0.95, 1.2, PL)
        box(x0, x1, 3.52, 3.56, 0.28, 1.17, MATS["Rubber"])
        tube([(s * 0.48, 2.25, 1.0), (s * 1.0, 2.25, 1.17)], 0.025, DM)
    box(-1.2, 1.2, 3.5, 3.62, 0.72, 0.95, DM, bevel=0.01)
    for s in (-1, 1):
        place("tail_light", (s * 0.9, 3.62, 0.835), mirror=(s < 0))
    box(-0.27, 0.27, 3.6, 3.63, 0.53, 0.68, MATS["Plate"])
    join("Body", PARTS)

    names = ["Body", "WheelFront", "WheelRear", "SteeringWheel", "NeedleSpeed", "NeedleRPM"]
    for (mname, mx, my, mz, mw, mh) in MIRRORS:
        bm = bmesh.new()
        uv = bm.loops.layers.uv.new("UVMap")
        v = [bm.verts.new((mx - mw / 2, my, mz - mh / 2)), bm.verts.new((mx + mw / 2, my, mz - mh / 2)),
             bm.verts.new((mx + mw / 2, my, mz + mh / 2)), bm.verts.new((mx - mw / 2, my, mz + mh / 2))]
        f = bm.faces.new(v)
        f.normal_update()
        if f.normal.y < 0:                      # огледалото гледа назад (+Y в Blender)
            f.normal_flip()
        for loop in f.loops:
            co = loop.vert.co
            loop[uv].uv = ((co.x - (mx - mw / 2)) / mw, (co.z - (mz - mh / 2)) / mh)
        ob = _obj(mname, bm)
        ob.data.materials.append(MATS["Mirror"])
        names.append(mname)

    wheel("WheelFront", 0.32, dish=0.1)
    wheel("WheelRear", 0.28, dual=True, dish=0.06)
    export(os.path.join(OUT, "tractor.glb"), names)
    export_library()

# ------------------------------------------------------------------ полуремарке
# Физиката в trailer.gd: шворц на y=-5.0 (напред) и z=1.235, дъно на рамата z=1.24,
# оси на y = 2.1, 3.4, 4.7, колела x ±1.05, радиус 0.55; опорни крака на y=-2.4.

def build_trailer():
    global PARTS
    reset_scene()
    PARTS = []
    L0, L1 = -6.0, 6.0
    C, A, DM, PL = MATS["Cargo"], MATS["Alu"], MATS["DarkMetal"], MATS["Plastic"]
    # рама и под: главни греди, напречни, странична греда
    box(-1.27, 1.27, L0, L1, 1.24, 1.44, DM, bevel=0.02)
    for s in (-1, 1):
        box(*sorted((s * 0.42, s * 0.55)), L0 + 0.3, L1 - 0.2, 0.9, 1.24, DM)
        box(*sorted((s * 0.42, s * 0.55)), L0 + 0.3, -3.0, 1.1, 1.24, DM)
    for y in range(-5, 6):
        box(-1.2, 1.2, y - 0.04, y + 0.04, 1.1, 1.24, DM)
    box(-0.25, 0.25, -5.3, -4.7, 1.2, 1.24, DM)
    cyl(0.045, 0.08, (0, -5.0, 1.16), "Z", MATS["Chrome"], verts=12)                       # шворц
    # кутия
    box(-1.27, 1.27, L0 + 0.06, L1 - 0.06, 1.44, 4.0, C, bevel=0.02)
    box(-1.29, 1.29, L0, L1, 3.98, 4.04, MATS["Roof"], bevel=0.015)
    for i in range(25):
        y = L0 + 0.06 + i * (L1 - L0 - 0.12) / 24
        for s in (-1, 1):
            box(*sorted((s * 1.27, s * 1.295)), y - 0.025, y + 0.025, 1.46, 3.97, A)
    for s in (-1, 1):
        box(*sorted((s * 1.27, s * 1.31)), L0, L1, 1.4, 1.52, A, bevel=0.01)
        box(*sorted((s * 1.27, s * 1.31)), L0, L1, 3.9, 4.0, A, bevel=0.01)
        # контурна маркировка: червено-бели сегменти долу и по ъглите
        for k in range(24):
            y = L0 + 0.15 + k * 0.49
            box(*sorted((s * 1.31, s * 1.315)), y, y + 0.24, 1.43, 1.49, MATS["Reflex"] if k % 2 == 0 else MATS["ReflexWhite"])
        for k in range(10):
            z = 1.55 + k * 0.24
            box(*sorted((s * 1.31, s * 1.315)), L1 - 0.18, L1 - 0.12, z, z + 0.12, MATS["Reflex"] if k % 2 == 0 else MATS["ReflexWhite"])
        # ъглови елементи
        for (y, z) in ((L0, 1.42), (L0, 3.94), (L1, 1.42), (L1, 3.94)):
            box(*sorted((s * 1.2, s * 1.32)), y - 0.06, y + 0.06, z, z + 0.1, DM, bevel=0.01)
        # габаритни светлини горе отпред/отзад
        box(*sorted((s * 1.1, s * 1.2)), L0 - 0.06, L0 - 0.02, 4.0, 4.06, MATS["HeadLight"])
        box(*sorted((s * 1.1, s * 1.2)), L1 + 0.02, L1 + 0.06, 4.0, 4.06, MATS["TailLight"])
    box(-1.3, 1.3, L0 - 0.04, L0 + 0.02, 1.44, 4.02, A, bevel=0.01)
    box(-1.22, 1.22, L0 - 0.05, L0 - 0.03, 1.5, 3.95, C)
    # отпред: конектори и кутия
    for i, c in enumerate(("HoseRed", "HoseYellow", "Plastic")):
        cyl(0.055, 0.1, (-0.35 + i * 0.25, L0 - 0.1, 1.75), "Y", MATS[c], verts=16)
    box(-0.5, 0.5, L0 - 0.07, L0 - 0.04, 1.6, 1.95, DM)
    # задни врати: рамка, панели, панти, брави, уплътнение
    box(-1.3, 1.3, L1 - 0.02, L1 + 0.06, 1.4, 4.02, A, bevel=0.01)
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.02, s * 1.22))
        box(x0, x1, L1 + 0.06, L1 + 0.09, 1.5, 3.95, MATS["Roof"], bevel=0.01)
        box(*sorted((s * 0.0, s * 0.03)), L1 + 0.06, L1 + 0.1, 1.5, 3.95, PL)
        for z in (1.75, 2.45, 3.15, 3.8):
            box(*sorted((s * 1.08, s * 1.3)), L1 + 0.09, L1 + 0.12, z - 0.05, z + 0.05, MATS["Chrome"], bevel=0.008)
        for xr in (0.3, 0.8):
            cyl(0.024, 2.45, (s * xr, L1 + 0.14, 2.72), "Z", MATS["Chrome"], verts=10)
            for z in (1.52, 3.92):
                box(*sorted((s * (xr - 0.05), s * (xr + 0.05))), L1 + 0.09, L1 + 0.17, z - 0.03, z + 0.03, DM)
            box(*sorted((s * (xr - 0.02), s * (xr + 0.2))), L1 + 0.12, L1 + 0.17, 2.0, 2.05, MATS["Chrome"])
    # светлини отзад: греда, групи, табела, катафоти
    box(-1.25, 1.25, L1 - 0.1, L1 + 0.05, 0.98, 1.24, DM)
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.6, s * 1.2))
        box(x0, x1, L1 + 0.05, L1 + 0.08, 1.0, 1.22, PL, bevel=0.01)
        box(*sorted((s * 1.02, s * 1.17)), L1 + 0.08, L1 + 0.1, 1.04, 1.18, MATS["TailLight"], bevel=0.01)
        box(*sorted((s * 0.86, s * 1.0)), L1 + 0.08, L1 + 0.1, 1.04, 1.18, MATS["Amber"], bevel=0.01)
        box(*sorted((s * 0.64, s * 0.84)), L1 + 0.08, L1 + 0.1, 1.04, 1.18, MATS["HeadLight"], bevel=0.01)
        box(*sorted((s * 0.75, s * 1.15)), L1 + 0.05, L1 + 0.08, 0.9, 0.96, MATS["Reflex"])
    box(-0.27, 0.27, L1 + 0.05, L1 + 0.08, 1.02, 1.17, MATS["Plate"])
    box(-1.15, 1.15, L1 - 0.15, L1 - 0.02, 0.45, 0.6, A, bevel=0.02)
    for s in (-1, 1):
        box(*sorted((s * 0.6, s * 0.7)), L1 - 0.15, L1 - 0.05, 0.6, 1.0, DM)
    # странична защита, кутия за инструменти, резервна гума, палетник
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.2, s * 1.26))
        for z in (0.62, 0.92):
            box(x0, x1, -2.0, 1.35, z, z + 0.1, A, bevel=0.01)
        for y in (-1.9, -0.6, 0.7):
            box(x0, x1, y, y + 0.08, 0.62, 1.24, DM)
        for y in (-5.5, -3.0, -0.5, 1.7, 5.4):
            box(*sorted((s * 1.3, s * 1.33)), y, y + 0.1, 1.45, 1.52, MATS["Amber"])
        fx0, fx1 = sorted((s * 0.8, s * 1.33))
        box(fx0, fx1, 1.45, 5.35, 1.15, 1.2, PL, bevel=0.01)
        box(fx0, fx1, 5.3, 5.34, 0.3, 1.15, MATS["Rubber"])
        box(fx0, fx1, 1.42, 1.46, 0.55, 1.15, MATS["Rubber"])
    box(-1.15, -0.55, -1.7, -0.9, 0.7, 1.15, PL, bevel=0.03)                               # инструменти
    box(0.3, 1.15, -1.8, -0.2, 0.65, 1.12, MATS["Alu"], bevel=0.02)                         # палетник
    for k in range(6):
        box(0.3, 1.16, -1.8 + k * 0.3, -1.78 + k * 0.3, 0.66, 1.11, DM)
    n0 = len(PARTS)
    tire(0.0, 0.3, 0.5, MATS["Rubber"], lugs=False)                                        # резервна гума
    cyl(0.33, 0.25, (0, 0, 0), "X", MATS["DarkMetal"], verts=24)
    for o in PARTS[n0:]:
        rot_apply(o, ry=math.pi / 2)
        o.location = (0, 0.6, 0.85)
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True)
    # оси с въздушно окачване
    for y in (2.1, 3.4, 4.7):
        cyl(0.065, 2.0, (0, y, 0.55), "X", DM, verts=12)
        for s in (-1, 1):
            cyl(0.13, 0.28, (s * 0.5, y + 0.25, 0.92), "Z", MATS["Rubber"], verts=20, bevel=0.03)
            box(*sorted((s * 0.42, s * 0.58)), y - 0.5, y + 0.3, 0.6, 0.7, DM, bevel=0.01)
            tube([(s * 0.62, y - 0.15, 0.62), (s * 0.55, y - 0.3, 1.05)], 0.028, MATS["Alu"])
    join("Body", PARTS)

    # опорни крака с манивела
    PARTS = []
    for s in (-1, 1):
        box(s * 0.85 - 0.08, s * 0.85 + 0.08, -2.48, -2.32, 0.55, 1.24, DM, bevel=0.01)
        box(s * 0.85 - 0.06, s * 0.85 + 0.06, -2.46, -2.34, 0.08, 0.7, MATS["Alu"])
        box(s * 0.85 - 0.18, s * 0.85 + 0.18, -2.58, -2.22, 0.0, 0.06, DM, bevel=0.01)
        tube([(s * 0.85, -2.4, 1.15), (s * 0.3, -1.6, 1.22)], 0.025, DM)
    cyl(0.03, 1.7, (0, -2.4, 0.95), "X", DM, verts=8)
    box(0.93, 1.05, -2.45, -2.35, 0.9, 1.0, DM)
    tube([(1.05, -2.4, 0.95), (1.12, -2.4, 0.95), (1.12, -2.4, 0.7), (1.18, -2.4, 0.7)], 0.02, DM)
    join("Legs", PARTS)

    wheel("WheelTrailer", 0.4, rim_color="Alu", dish=0.08)
    export(os.path.join(OUT, "trailer.glb"), ["Body", "Legs", "WheelTrailer"])


build_tractor()
build_trailer()
print("ГОТОВО:", OUT)
