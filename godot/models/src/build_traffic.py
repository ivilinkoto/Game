"""CARGO STATE – превозни средства за движението по пътищата (трафик), изградени в Blender.

    blender --background --python build_traffic.py -- <изходна папка>

Ползва помощните функции от build_models.py (материали, loft, колела…).
Всеки модел е traffic_<вид>.glb с възли:
  Body                         – каросерията (материалът Paint се оцветява от играта)
  Wheel_FL, Wheel_FR, Wheel_RL, Wheel_RR (+ Wheel_RL2/RR2) – колела с център в оста си
Напред е -Y (в Godot +Z), земята е Z = 0.

Каросерията е гладка: напречни сечения по дължината (с „раменна линия“ и стеснен покрив),
заглаждане, изрязани калници; стъклата са част от същата повърхност (по положение и нормала).
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector

_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_models.py"), encoding="utf-8").read()
exec(_src.split("build_tractor()\nbuild_trailer()")[0])

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
# „--parked“: много опростени коли за паркингите (стотици наведнъж, гледат се отдалеч)
PARKED = "--parked" in sys.argv
os.makedirs(OUT, exist_ok=True)


def car_materials():
    mat("Paint", (0.6, 0.6, 0.62), 0.5, 0.25, coat=0.9)
    mat("CarTrim", (0.018, 0.018, 0.02), 0.0, 0.5)
    mat("CarReflector", (0.85, 0.86, 0.88), 1.0, 0.08)
    mat("CarBulb", (1.0, 0.98, 0.9), 0.0, 0.2, emission=(1.0, 0.96, 0.85), strength=0.6)
    mat("CarTail", (0.45, 0.02, 0.02), 0.2, 0.1, emission=(1.0, 0.04, 0.02), strength=0.4)
    mat("CarGlass", (0.04, 0.05, 0.06), 0.4, 0.05)
    mat("RimAlu", (0.78, 0.8, 0.83), 0.95, 0.22)
    mat("RimDark", (0.12, 0.12, 0.13), 0.9, 0.3)
    mat("Brake", (0.25, 0.24, 0.23), 0.8, 0.5)
    ll = mat("LampLens", (0.85, 0.88, 0.9), 0.3, 0.05)
    ll.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.18
    try:
        ll.blend_method = "BLEND"
    except Exception:
        pass
    try:
        ll.surface_render_method = "BLENDED"
    except Exception:
        pass
    mat("Reverse", (0.95, 0.95, 0.95), 0.0, 0.1)
    mat("CarInterior", (0.05, 0.05, 0.055), 0.0, 0.8)


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def interp(keys, y):
    """Плавна интерполация през (y, стойност) точки (косинусова между съседни)."""
    if y <= keys[0][0]:
        return keys[0][1]
    for (y0, v0), (y1, v1) in zip(keys, keys[1:]):
        if y <= y1:
            t = (y - y0) / max(y1 - y0, 1e-6)
            t = (1 - math.cos(t * math.pi)) / 2
            return v0 + (v1 - v0) * t
    return keys[-1][1]


def section(y, half, zb, zs, zt, roof_frac, crown):
    """Напречно сечение: дъно, страни с лека издутина, „рамо“, стеснен към покрива горен дял."""
    pts = [(0.0, zb), (half * 0.55, zb), (half - 0.05, zb + 0.025), (half - 0.005, zb + 0.1),
           (half, zb + (zs - zb) * 0.45), (half * 0.985, zs)]
    for k in range(1, 5):
        t = k / 5.0
        x = half * 0.965 + (half * roof_frac - half * 0.965) * (t ** 0.85)
        z = zs + (zt - crown - zs) * t
        pts.append((x, z))
    pts.append((half * roof_frac * 0.55, zt - crown * 0.25))
    right = pts[1:]
    ring = [pts[0]] + right + [(0.0, zt)] + [(-x, z) for (x, z) in reversed(right)]
    return [(x, y, z) for (x, z) in ring]


def body_shell(spec):
    """Каросерия по спецификация. Връща обекта."""
    L, W = spec["L"], spec["W"]
    yf, yr = -L / 2, L / 2
    ys = []
    n = 34
    for i in range(n + 1):
        t = i / n
        t = 0.5 - 0.5 * math.cos(t * math.pi)        # по-гъсто в краищата
        ys.append(yf + (yr - yf) * t)
    secs = []
    for y in ys:
        zt = interp(spec["top"], y)
        belt = interp(spec["belt"], y)
        zs = min(belt, zt - 0.04)
        zb = interp(spec["bottom"], y)
        # план: заоблени предница и задница
        e = min(y - yf, yr - y)
        k = spec.get("plan_round", 0.32)
        wf = 0.8 + 0.2 * smoothstep(0.0, k, e)
        half = W / 2 * wf
        roof_frac = interp(spec["roof_w"], y)
        crown = spec.get("crown", 0.04) if zt - zs > 0.12 else 0.03
        secs.append(section(y, half, zb, zs, zt, roof_frac, crown))
    ob = loft(secs, MATS["Paint"], subdiv=2, inset=0.03, name="shell")
    ob.data.materials.append(MATS["CarGlass"])
    ob.data.materials.append(MATS["CarTrim"])
    # стъкла: горната част между двете стъклени граници, без покрива и колоните
    g0, g1 = spec["glass_y"]
    pillars = spec.get("pillars", [])
    for f in ob.data.polygons:
        c, nrm = f.center, f.normal
        zt = interp(spec["top"], c.y)
        belt = interp(spec["belt"], c.y)
        if not (g0 <= c.y <= g1) or c.z < belt + 0.035:
            continue
        roof_top = nrm.z > 0.8 and c.z > zt - spec.get("roof_band", 0.09)
        if roof_top:
            continue
        side = abs(nrm.x) > 0.55
        if side and any(p0 <= c.y <= p1 for (p0, p1) in pillars):
            continue
        if side and c.z > zt - spec.get("side_top", 0.07):
            continue                                            # тънка ивица боя над страничните стъкла
        f.material_index = 1
    # изрязани калници
    for (wy, wr) in spec["wheels"]:
        cut = bpy.data.objects.new("arch", bpy.data.meshes.new("arch"))
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=40, radius1=wr + 0.055, radius2=wr + 0.055, depth=W + 0.4)
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=__import__("mathutils").Matrix.Rotation(math.pi / 2, 3, "Y"), verts=bm.verts)
        bmesh.ops.translate(bm, vec=(0, wy, wr), verts=bm.verts)
        bm.to_mesh(cut.data)
        bm.free()
        bpy.context.collection.objects.link(cut)
        cut.data.materials.append(MATS["CarTrim"])
        mod = ob.modifiers.new("arch", "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.object = cut
        mod.solver = "EXACT"
        mod.material_mode = "TRANSFER"
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.data.objects.remove(cut, do_unlink=True)
        # тъмна вътрешност на калника
        for s in (-1, 1):
            arc(*sorted((s * (W / 2 - 0.22), s * (W / 2 - 0.02))), wy, wr, wr + 0.04, wr + 0.06,
                math.radians(-5), math.radians(185), MATS["CarTrim"], segs=24)
    PARTS.append(ob)
    return ob


def lamp(center, w, h, depth, yaw, m, frame="CarTrim"):
    """Фар/стоп: тъмен корпус, хромиран рефлектор, крушки/LED, стъкло; завъртян по каросерията."""
    n0 = len(PARTS)
    sec = [rrect(0, 0, w, h, min(w, h) * 0.4, 0.0), rrect(0, 0, w * 0.97, h * 0.94, min(w, h) * 0.38, -depth)]
    loft(sec, MATS[frame], subdiv=1, inset=0.0, name="lampbody")
    if m == "HeadLight":
        box(-w * 0.44, w * 0.44, -depth - 0.002, -depth + 0.004, -h * 0.4, h * 0.4, MATS["CarReflector"])
        for k, fx in enumerate((-0.22, 0.2)):
            r = h * (0.32 if k == 0 else 0.26)
            cyl(r, 0.01, (w * fx, -depth - 0.006, 0.0), "Y", MATS["CarReflector"], verts=20, r2=r * 0.7)
            cyl(r * 0.35, 0.012, (w * fx, -depth - 0.012, 0.0), "Y", MATS["CarBulb"], verts=12)
        box(-w * 0.42, w * 0.42, -depth - 0.008, -depth - 0.004, -h * 0.44, -h * 0.34, MATS["DRL"])
        glass = "LampLens"
    else:
        box(-w * 0.44, w * 0.44, -depth - 0.006, -depth, -h * 0.4, h * 0.4, MATS["CarTail"])
        box(w * 0.05, w * 0.4, -depth - 0.008, -depth - 0.004, -h * 0.35, -h * 0.05, MATS["Reverse"])
        glass = "CarTail"
    lens = [rrect(0, 0, w * 0.94, h * 0.88, min(w, h) * 0.36, -depth - 0.014), rrect(0, 0, w * 0.9, h * 0.82, min(w, h) * 0.33, -depth - 0.024)]
    loft(lens, MATS[glass], subdiv=1, inset=0.0, name="lens")
    for o in PARTS[n0:]:
        rot_apply(o, rz=yaw)
        o.location = center
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True)


def car_wheel(name, radius, width, style=0, x=0.0, y=0.0, mirror=False):
    """Колело: гума с профил, джанта с N спици, спирачен диск. Ос по X, център в (0,0,0)."""
    global PARTS
    saved = PARTS
    PARTS = []
    tire(0.0, width, radius, MATS["Rubber"], lugs=True)
    rr = radius * 0.68
    cyl(rr, width * 0.6, (-width * 0.1, 0, 0), "X", MATS["RimDark"], verts=32)                 # бъчва
    cyl(rr * 0.78, 0.02, (width * 0.12, 0, 0), "X", MATS["Brake"], verts=32)                     # диск
    face = width * 0.42
    rim_mat = MATS["RimAlu"] if style != 2 else MATS["RimDark"]
    lathe([(rr - 0.012, face - 0.02), (rr + 0.004, face), (rr - 0.004, face + 0.006), (rr - 0.02, face)], rim_mat, segs=40, name="lip")
    spokes = [5, 10, 6, 7][style % 4]
    for k in range(spokes):
        a = 2 * math.pi * k / spokes
        w = (0.055 if spokes <= 6 else 0.03) * radius / 0.33
        b = box(face - 0.03, face + 0.004, -w / 2, w / 2, rr * 0.2, rr - 0.01, rim_mat, bevel=0.006)
        rot_apply(b, rx=a)
    cyl(rr * 0.24, 0.05, (face - 0.01, 0, 0), "X", rim_mat, verts=24, r2=rr * 0.18)
    for k in range(5):
        a = 2 * math.pi * k / 5
        cyl(0.009, 0.02, (face + 0.012, math.cos(a) * rr * 0.15, math.sin(a) * rr * 0.15), "X", MATS["Chrome"], verts=6)
    ob = join(name, PARTS)
    PARTS = saved
    if mirror:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        for v in bm.verts:
            v.co.x = -v.co.x
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(ob.data)
        bm.free()
    ob.location = (x, y, radius)
    return ob


def wheels_for(spec, style):
    names = []
    for i, (wy, wr) in enumerate(spec["wheels"]):
        tag = "F" if i == 0 else ("R" if i == 1 else "R%d" % i)
        for s, side in ((1, "L"), (-1, "R")):
            n = "Wheel_%s%s" % (side, tag)
            car_wheel(n, wr, spec.get("tire_w", 0.22), style, x=s * (spec["W"] / 2 - spec.get("tire_w", 0.22) / 2 - 0.02), y=wy, mirror=(s < 0))
            names.append(n)
    return names


def common_details(spec):
    """Огледала, дръжки, табели, чистачки, броня-дифузьор."""
    W, L = spec["W"], spec["L"]
    half = W / 2
    # огледала на вратите (форма на капка)
    my, mz = spec["mirror"]
    for s in (-1, 1):
        secs = []
        for (dx, sc) in ((0.0, 0.6), (0.04, 1.0), (0.14, 1.0), (0.18, 0.7)):
            secs.append([(s * (half - 0.02 + dx), my + 0.06 * sc * math.sin(a) * (0.4 if math.sin(a) > 0 else 1.0),
                          mz + 0.055 * sc * math.cos(a)) for a in [k * 2 * math.pi / 12 for k in range(12)]])
        if s < 0:
            secs = [list(reversed(sc)) for sc in secs]
        loft(secs, MATS["Paint"], subdiv=1, inset=0.0, name="mirror")
        box(*sorted((s * (half + 0.02), s * (half + 0.16))), my + 0.03, my + 0.035, mz - 0.045, mz + 0.045, MATS["Mirror"])
    # дръжки на вратите
    for (hy, hz) in spec.get("handles", []):
        for s in (-1, 1):
            x0, x1 = sorted((s * (half - 0.004), s * (half + 0.012)))
            box(x0, x1, hy - 0.07, hy + 0.07, hz - 0.012, hz + 0.012, MATS["Chrome"] if spec.get("chrome") else MATS["CarTrim"], bevel=0.008)
    # регистрационни табели
    fy = -L / 2 + spec.get("plate_in", 0.03)
    pz = spec.get("plate_z", (0.45, 0.62))
    box(-0.26, 0.26, fy - 0.01, fy + 0.005, pz[0] - 0.055, pz[0] + 0.055, MATS["Plate"], bevel=0.005)
    ry = L / 2 - spec.get("plate_in", 0.03)
    box(-0.26, 0.26, ry - 0.005, ry + 0.01, pz[1] - 0.055, pz[1] + 0.055, MATS["Plate"], bevel=0.005)


# ------------------------------------------------------------------ видове

def spec_sedan():
    L, W = 4.75, 1.84
    yf = -L / 2
    return dict(name="sedan", L=L, W=W,
        top=[(yf, 0.66), (yf + 0.12, 0.76), (yf + 0.9, 0.82), (-0.62, 0.92), (0.05, 1.43), (1.0, 1.44), (1.62, 1.04), (2.15, 0.99), (L / 2, 0.9)],
        belt=[(yf, 0.6), (-0.6, 0.91), (1.6, 0.98), (L / 2, 0.9)],
        bottom=[(yf, 0.32), (yf + 0.4, 0.19), (L / 2 - 0.5, 0.19), (L / 2, 0.36)],
        roof_w=[(yf, 0.9), (-0.6, 0.86), (0.3, 0.75), (1.2, 0.75), (1.7, 0.86), (L / 2, 0.9)],
        glass_y=(-0.6, 1.66), pillars=[(0.48, 0.62), (1.3, 1.66)],
        wheels=[(-1.43, 0.33), (1.42, 0.33)], mirror=(-0.42, 1.02),
        handles=[(-0.05, 0.98), (0.95, 0.99)], plate_z=(0.45, 0.66), chrome=True)


def spec_hatch():
    L, W = 4.12, 1.78
    yf = -L / 2
    return dict(name="hatch", L=L, W=W,
        top=[(yf, 0.66), (yf + 0.1, 0.78), (yf + 0.72, 0.86), (-0.5, 0.95), (0.15, 1.46), (1.3, 1.44), (1.84, 1.3), (L / 2, 0.98)],
        belt=[(yf, 0.62), (-0.5, 0.93), (1.5, 1.0), (L / 2, 0.95)],
        bottom=[(yf, 0.32), (yf + 0.35, 0.18), (L / 2 - 0.35, 0.18), (L / 2, 0.36)],
        roof_w=[(yf, 0.9), (-0.5, 0.86), (0.3, 0.76), (1.5, 0.78), (L / 2, 0.86)],
        glass_y=(-0.48, 1.98), pillars=[(0.55, 0.68), (1.35, 1.98)],
        wheels=[(-1.28, 0.31), (1.28, 0.31)], mirror=(-0.32, 1.03), tire_w=0.2,
        handles=[(0.1, 1.0), (1.0, 1.01)], plate_z=(0.45, 0.74))


def spec_estate():
    s = spec_sedan()
    L = 4.85
    yf = -L / 2
    s.update(name="estate", L=L,
        top=[(yf, 0.66), (yf + 0.12, 0.76), (yf + 0.9, 0.82), (-0.65, 0.92), (0.05, 1.45), (1.9, 1.43), (2.3, 1.3), (L / 2, 1.0)],
        belt=[(yf, 0.6), (-0.6, 0.91), (2.1, 0.99), (L / 2, 0.95)],
        bottom=[(yf, 0.32), (yf + 0.4, 0.19), (L / 2 - 0.45, 0.19), (L / 2, 0.38)],
        roof_w=[(yf, 0.9), (-0.6, 0.86), (0.3, 0.76), (2.0, 0.77), (L / 2, 0.86)],
        glass_y=(-0.62, 2.36), pillars=[(0.48, 0.62), (1.35, 1.5), (2.05, 2.36)],
        wheels=[(-1.45, 0.33), (1.42, 0.33)], plate_z=(0.45, 0.72))
    return s


def spec_suv():
    L, W = 4.7, 1.92
    yf = -L / 2
    return dict(name="suv", L=L, W=W,
        top=[(yf, 0.78), (yf + 0.12, 0.92), (yf + 0.9, 1.02), (-0.55, 1.1), (0.1, 1.72), (1.9, 1.7), (2.2, 1.55), (L / 2, 1.1)],
        belt=[(yf, 0.75), (-0.55, 1.08), (2.0, 1.14), (L / 2, 1.08)],
        bottom=[(yf, 0.45), (yf + 0.35, 0.26), (L / 2 - 0.35, 0.26), (L / 2, 0.5)],
        roof_w=[(yf, 0.9), (-0.5, 0.88), (0.3, 0.8), (2.0, 0.8), (L / 2, 0.88)],
        glass_y=(-0.52, 2.25), pillars=[(0.55, 0.7), (1.45, 1.58), (2.0, 2.25)],
        wheels=[(-1.4, 0.37), (1.42, 0.37)], mirror=(-0.36, 1.2), tire_w=0.25, crown=0.05,
        handles=[(0.1, 1.16), (1.15, 1.17)], plate_z=(0.55, 0.85), chrome=True, plan_round=0.28)


def spec_van():
    L, W = 5.9, 2.0
    yf = -L / 2
    return dict(name="van", L=L, W=W,
        top=[(yf, 0.8), (yf + 0.1, 0.95), (yf + 0.6, 1.08), (yf + 0.95, 1.2), (yf + 1.75, 2.45), (L / 2 - 0.1, 2.48), (L / 2, 2.3)],
        belt=[(yf, 0.78), (yf + 0.95, 1.18), (L / 2, 1.25)],
        bottom=[(yf, 0.45), (yf + 0.3, 0.3), (L / 2 - 0.25, 0.32), (L / 2, 0.42)],
        roof_w=[(yf, 0.9), (yf + 1.0, 0.86), (yf + 1.8, 0.92), (L / 2, 0.93)],
        glass_y=(yf + 0.95, yf + 2.35), pillars=[], side_top=0.35, roof_band=0.35,
        wheels=[(yf + 1.0, 0.36), (yf + 1.0 + 3.66, 0.36)], mirror=(yf + 1.15, 1.45), tire_w=0.24,
        handles=[(yf + 2.0, 1.25), (0.4, 1.25)], plate_z=(0.5, 0.6), crown=0.05, plan_round=0.2)


def spec_coach():
    L, W = 12.0, 2.55
    yf = -L / 2
    return dict(name="coach", L=L, W=W,
        top=[(yf, 1.0), (yf + 0.05, 2.6), (yf + 0.4, 3.45), (yf + 1.0, 3.6), (L / 2 - 0.4, 3.6), (L / 2, 3.3)],
        belt=[(yf, 1.05), (yf + 0.3, 1.25), (L / 2, 1.6)],
        bottom=[(yf, 0.45), (yf + 0.4, 0.35), (L / 2 - 0.5, 0.35), (L / 2, 0.45)],
        roof_w=[(yf, 0.93), (yf + 0.8, 0.94), (L / 2, 0.94)],
        glass_y=(yf - 0.1, L / 2 - 0.6), pillars=[(yf + 3.0 + k * 1.6, yf + 3.08 + k * 1.6) for k in range(6)],
        side_top=0.62, roof_band=0.5,
        wheels=[(yf + 2.6, 0.5), (L / 2 - 3.0, 0.5)], mirror=(yf + 0.2, 2.6), tire_w=0.3,
        handles=[], plate_z=(0.5, 0.75), crown=0.06, plan_round=0.25)


def build_vehicle(spec, style):
    global PARTS
    reset_scene()
    car_materials()
    PARTS = []
    L, W = spec["L"], spec["W"]
    yf, yr = -L / 2, L / 2
    body_shell(spec)
    half = W / 2
    name = spec["name"]
    big = name in ("van", "coach")
    # фарове и стопове
    hz = interp(spec["top"], yf + 0.08) - 0.12
    if name == "coach":
        hz = 0.95
    for s in (-1, 1):
        x = s * (half * 0.66)
        lamp((x, yf + 0.02, hz), 0.42 if big else 0.36, 0.14 if not big else 0.18, 0.05, s * 0.18, "HeadLight")
        tb = interp(spec["top"], yr - 0.05) - (0.18 if not big else 0.35)
        if name == "coach":
            tb = 1.3
        lamp((x * 1.08, yr - 0.02, tb), 0.32, 0.13 if not big else 0.32, 0.04, math.pi - s * 0.18, "TailLight")
        # LED дневна светлина и габарити
        box(x - 0.15, x + 0.15, yf + 0.0, yf + 0.02, hz - 0.1, hz - 0.085, MATS["DRL"])
    # решетка и долен въздухозаборник
    gz = hz - (0.02 if not big else 0.0)
    gw = W * (0.38 if name != "coach" else 0.6)
    box(-gw / 2, gw / 2, yf + 0.02, yf + 0.05, gz - 0.07, gz + 0.07, MATS["CarTrim"], bevel=0.02)
    for k in range(3):
        box(-gw / 2 + 0.02, gw / 2 - 0.02, yf + 0.01, yf + 0.025, gz - 0.05 + k * 0.045, gz - 0.04 + k * 0.045,
            MATS["Chrome"] if spec.get("chrome") else MATS["CarTrim"])
    # ауспух под задната броня
    rb = interp(spec["bottom"], yr - 0.35)
    cyl(0.035, 0.3, (W * 0.3, yr - 0.32, rb - 0.03), "Y", MATS["Chrome"], verts=16)
    # чистачки
    wsy = spec["glass_y"][0] + 0.06
    wsz = interp(spec["belt"], wsy) + 0.05
    for k in (-1, 1):
        b = box(k * 0.25 - 0.28, k * 0.25 + 0.28, wsy - 0.005, wsy + 0.005, wsz, wsz + 0.012, MATS["CarTrim"])
    common_details(spec)
    join("Body", PARTS)
    names = ["Body"] + wheels_for(spec, style)
    export(os.path.join(OUT, "traffic_%s.glb" % name), names)


def build_box_truck():
    """Малък камион (7.5 т): кабина като на бус + фургон."""
    global PARTS
    reset_scene()
    car_materials()
    PARTS = []
    L, W = 7.6, 2.3
    yf = -L / 2
    cab = dict(name="boxtruck", L=2.2, W=W,
        top=[(-1.1, 0.95), (-1.05, 1.3), (-0.8, 2.5), (0.9, 2.65), (1.1, 2.6)],
        belt=[(-1.1, 1.1), (-0.85, 1.6), (1.1, 1.65)],
        bottom=[(-1.1, 0.55), (-0.9, 0.5), (1.1, 0.55)],
        roof_w=[(-1.1, 0.9), (1.1, 0.9)],
        glass_y=(-0.95, 0.35), pillars=[], side_top=0.25, roof_band=0.3,
        wheels=[], mirror=(-0.7, 1.95), crown=0.05, plan_round=0.18)
    body_shell(cab)
    for o in PARTS:
        o.location = (0, yf + 1.1, 0)
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=True)
    half = W / 2
    # фургон с ребра
    by0, by1 = yf + 2.35, L / 2
    box(-half - 0.02, half + 0.02, by0, by1, 0.95, 3.4, MATS["Roof"], bevel=0.03)
    for k in range(9):
        y = by0 + 0.1 + k * (by1 - by0 - 0.2) / 8
        for s in (-1, 1):
            box(*sorted((s * half, s * (half + 0.035))), y - 0.025, y + 0.025, 1.0, 3.35, MATS["Alu"])
    box(-half - 0.03, half + 0.03, by1 - 0.02, by1 + 0.03, 0.95, 3.42, MATS["Alu"], bevel=0.01)
    box(-0.01, 0.01, by1 + 0.03, by1 + 0.04, 1.0, 3.35, MATS["CarTrim"])
    # рама, калници, светлини
    box(-0.45, 0.45, yf + 0.5, L / 2 - 0.1, 0.55, 0.85, MATS["DarkMetal"])
    for s in (-1, 1):
        x = s * 0.85
        lamp((x, yf - 0.0, 0.95), 0.32, 0.16, 0.05, s * 0.1, "HeadLight")
        lamp((s * 0.9, L / 2 + 0.03, 0.75), 0.36, 0.14, 0.04, math.pi, "TailLight")
        box(*sorted((s * (half - 0.5), s * (half + 0.02))), L / 2 - 1.2, L / 2 - 0.4, 1.0, 1.04, MATS["Plastic"])
    box(-0.55, 0.55, yf - 0.01, yf + 0.02, 1.05, 1.3, MATS["CarTrim"], bevel=0.02)
    for k in range(3):
        box(-0.52, 0.52, yf - 0.02, yf - 0.005, 1.08 + k * 0.07, 1.11 + k * 0.07, MATS["Chrome"])
    box(-half, half, yf - 0.03, yf + 0.12, 0.5, 0.75, MATS["Plastic"], bevel=0.04)
    for s in (-1, 1):
        x0 = s * (half - 0.02)
        secs = []
        for (dx, sc) in ((0.0, 0.6), (0.05, 1.0), (0.2, 1.0), (0.25, 0.7)):
            secs.append([(s * (half - 0.02 + dx), yf + 0.35 + 0.06 * sc * math.sin(a), 2.0 + 0.2 * sc * math.cos(a)) for a in [k * 2 * math.pi / 12 for k in range(12)]])
        if s < 0:
            secs = [list(reversed(sc)) for sc in secs]
        loft(secs, MATS["CarTrim"], subdiv=1, inset=0.0, name="mirror")
    box(-0.26, 0.26, L / 2 + 0.03, L / 2 + 0.045, 0.58, 0.7, MATS["Plate"])
    box(-0.26, 0.26, yf - 0.045, yf - 0.03, 0.58, 0.7, MATS["Plate"])
    join("Body", PARTS)
    spec = dict(W=W, wheels=[(yf + 1.1, 0.45), (yf + 1.1 + 4.2, 0.45)], tire_w=0.26)
    names = ["Body"] + wheels_for(spec, 2)
    export(os.path.join(OUT, "traffic_boxtruck.glb"), names)


_export_full = export


def export(path, names):
    """Олекотяване за телефона: колелата и купето се опростяват (Decimate), формата остава."""
    for n in names:
        ob = bpy.data.objects[n]
        m = ob.modifiers.new("lite", "DECIMATE")
        if PARKED:
            m.ratio = 0.06 if n.startswith("Wheel_") else 0.08
        else:
            m.ratio = 0.3 if n.startswith("Wheel_") else 0.55
        m.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="lite")
    if PARKED:
        path = os.path.join(os.path.dirname(path), os.path.basename(path).replace("traffic_", "parked_"))
    _export_full(path, names)


for spec, style in ((spec_sedan(), 1), (spec_hatch(), 0), (spec_estate(), 3), (spec_suv(), 2), (spec_van(), 0), (spec_coach(), 1)):
    build_vehicle(spec, style)
    print("готов:", spec["name"])
build_box_truck()
print("готов: boxtruck")
print("ГОТОВО")
