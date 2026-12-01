"""CARGO STATE – декор (улично обзавеждане, растителност, далекопровод, ветрогенератори) в Blender.

    blender --background --python build_props.py -- <изходна папка>

Ползва Geo от build_city.py. Всеки предмет е prop_<вид>.glb с възел „Prop“
(ветрогенераторът има и „Rotor“ – върти се в играта).
"""
import bpy, bmesh, math, os, sys, random

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_city.py"), encoding="utf-8").read()
exec(_src.split('if __name__ == "__main__":')[0])

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)

MAT_COLORS.update({
    "PLeaf": (0.2, 0.38, 0.14),
    "PLeafDark": (0.11, 0.25, 0.12),
    "PBark": (0.3, 0.22, 0.15),
    "PSteel": (0.5, 0.52, 0.55),
    "PDark": (0.08, 0.08, 0.09),
    "PWhite": (0.92, 0.93, 0.94),
    "PLamp": (1.0, 0.95, 0.8),
    "PRed": (0.85, 0.1, 0.08),
    "PAmber": (1.0, 0.6, 0.05),
    "PGreenL": (0.1, 0.9, 0.3),
    "PHay": (0.78, 0.65, 0.3),
    "PBillboard": (0.9, 0.9, 0.9),
})


def blob(g, cx, cy, cz, r, mat, rnd, sub=1, squash=1.0, jitter=0.18):
    """Неправилна топка (корона на дърво): икосфера с разместени върхове."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    for v in bm.verts:
        k = 1.0 + rnd.uniform(-jitter, jitter)
        v.co.x *= k
        v.co.y *= k
        v.co.z *= k * squash
    for f in bm.faces:
        pts = [(v.co.x + cx, v.co.z + cy, -v.co.y + cz) for v in f.verts]   # Blender->„Godot“ ред (x, y, z)
        g.poly(pts, mat)
    bm.free()


def tree_round(rnd):
    g = Geo()
    g.cyl(0, 0, 0.22, 0, 3.0, "PBark", seg=7, r2=0.15)
    for (dx, dy, dz, r) in ((0, 4.6, 0, 2.4), (1.1, 4.0, 0.6, 1.7), (-1.0, 4.2, -0.5, 1.8), (0.2, 5.7, -0.3, 1.6), (-0.6, 3.6, 0.9, 1.4)):
        blob(g, dx, dy, dz, r, "PLeaf", rnd, sub=1, squash=0.85)
    return g


def tree_poplar(rnd):
    """Топола: висока и тясна – типична покрай пътищата."""
    g = Geo()
    g.cyl(0, 0, 0.2, 0, 2.0, "PBark", seg=6, r2=0.16)
    for k in range(4):
        blob(g, rnd.uniform(-0.2, 0.2), 4.0 + k * 3.0, rnd.uniform(-0.2, 0.2), 1.5 - k * 0.15, "PLeaf", rnd, sub=1, squash=1.9)
    return g


def tree_pine(rnd):
    g = Geo()
    g.cyl(0, 0, 0.2, 0, 2.5, "PBark", seg=6, r2=0.14)
    for k in range(5):
        y = 1.8 + k * 1.6
        r = 2.4 - k * 0.42
        g.cyl(0, 0, r, y, y + 2.4, "PLeafDark", seg=9, r2=0.15, cap=False)
        g.poly([(r * math.cos(2 * math.pi * i / 9), y, r * math.sin(2 * math.pi * i / 9)) for i in range(9)][::-1], "PLeafDark")
    return g


def bush(rnd):
    g = Geo()
    for k in range(3):
        blob(g, rnd.uniform(-0.7, 0.7), 0.6, rnd.uniform(-0.7, 0.7), rnd.uniform(0.6, 0.9), "PLeaf", rnd, sub=1, squash=0.8)
    return g


def street_lamp(rnd):
    """Улична лампа: тръбен стълб, извита конзола, LED глава."""
    g = Geo()
    g.cyl(0, 0, 0.14, 0, 0.6, "PDark", seg=8)
    g.cyl(0, 0, 0.09, 0.6, 8.0, "PSteel", seg=8, r2=0.06)
    pts = [(0, 8.0), (0.3, 8.35), (0.9, 8.55), (1.6, 8.6)]
    for (a, b) in zip(pts, pts[1:]):
        g.box(min(a[0], b[0]) - 0.04, max(a[0], b[0]) + 0.04, min(a[1], b[1]) - 0.04, max(a[1], b[1]) + 0.04, -0.04, 0.04, "PSteel")
    g.box(1.3, 2.3, 8.45, 8.62, -0.2, 0.2, "PSteel")
    g.box(1.35, 2.25, 8.42, 8.45, -0.16, 0.16, "PLamp")
    return g


def traffic_light(rnd):
    g = Geo()
    g.cyl(0, 0, 0.1, 0, 3.2, "PDark", seg=8)
    g.box(-0.22, 0.22, 2.0, 3.2, -0.12, 0.18, "PDark")
    for k, m in enumerate(("PRed", "PAmber", "PGreenL")):
        y = 2.95 - k * 0.38
        g.box(-0.12, 0.12, y - 0.12, y + 0.12, 0.18, 0.2, m)
        g.box(-0.16, 0.16, y + 0.13, y + 0.16, 0.18, 0.34, "PDark")
    return g


def bus_stop(rnd):
    g = Geo()
    g.box(-2.5, 2.5, 0, 0.15, -1.0, 1.0, "BConcrete")
    for x in (-2.3, 2.3):
        g.box(x - 0.05, x + 0.05, 0.15, 2.6, -0.9, -0.8, "PSteel")
        g.box(x - 0.05, x + 0.05, 0.15, 2.6, 0.7, 0.8, "PSteel")
    g.box(-2.4, 2.4, 0.4, 2.4, -0.9, -0.85, "BGlass")
    g.box(-2.6, 2.6, 2.6, 2.75, -1.1, 1.1, "PSteel")
    g.box(-1.5, 1.5, 0.5, 0.58, -0.75, -0.4, "PWhite")
    g.box(2.35, 2.45, 2.75, 3.2, 0.6, 1.1, "PWhite")
    return g


def billboard(rnd):
    """Голям билборд на два крака (рекламата се слага от играта като картинка/цвят)."""
    g = Geo()
    for x in (-3.5, 3.5):
        g.cyl(x, 0, 0.18, 0, 6.0, "PSteel", seg=8)
    g.box(-6.2, 6.2, 5.6, 9.4, -0.25, 0.0, "PSteel")
    g.box(-6.0, 6.0, 5.8, 9.2, 0.0, 0.05, "PBillboard")
    g.box(-6.2, 6.2, 5.45, 5.6, -0.25, 1.0, "PSteel")
    for x in (-4, 0, 4):
        g.box(x - 0.05, x + 0.05, 9.4, 9.9, 0.4, 0.5, "PSteel")
    return g


def pylon(rnd):
    """Стълб на далекопровод (решетъчна кула)."""
    g = Geo()
    H = 26.0
    base, top = 3.2, 0.8
    legs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    def at(y):
        s = base + (top - base) * (y / H)
        return s
    # 4 крака
    for (sx, sz) in legs:
        a = (sx * base, 0, sz * base)
        b = (sx * top, H, sz * top)
        _beam(g, a, b, 0.12)
    # хоризонтални пояси и диагонали
    for k in range(7):
        y0 = k * H / 7
        y1 = (k + 1) * H / 7
        for i in range(4):
            sx0, sz0 = legs[i]
            sx1, sz1 = legs[(i + 1) % 4]
            s0, s1 = at(y0), at(y1)
            _beam(g, (sx0 * s0, y0, sz0 * s0), (sx1 * s0, y0, sz1 * s0), 0.06)
            _beam(g, (sx0 * s0, y0, sz0 * s0), (sx1 * s1, y1, sz1 * s1), 0.05)
    # траверси за проводниците
    for (y, w) in ((H - 6, 6.5), (H - 1.5, 4.5)):
        _beam(g, (-w, y, 0), (w, y, 0), 0.14)
        _beam(g, (-w, y, 0), (-top * 1.2, y + 2.2, 0), 0.07)
        _beam(g, (w, y, 0), (top * 1.2, y + 2.2, 0), 0.07)
        for x in (-w + 0.3, w - 0.3):
            g.cyl(x, 0, 0.12, y - 1.6, y, "BGlass", seg=6)
    return g


def _beam(g, a, b, r):
    """Тънка греда между две точки (4-стенна)."""
    ax, ay, az = a
    bx, by, bz = b
    dx, dy, dz = bx - ax, by - ay, bz - az
    L = math.sqrt(dx * dx + dy * dy + dz * dz) or 1.0
    d = (dx / L, dy / L, dz / L)
    up = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
    u = (d[1] * up[2] - d[2] * up[1], d[2] * up[0] - d[0] * up[2], d[0] * up[1] - d[1] * up[0])
    ul = math.sqrt(sum(c * c for c in u)) or 1.0
    u = tuple(c / ul * r for c in u)
    v = (d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0])
    corners = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
    ra = [(ax + u[0] * p + v[0] * q, ay + u[1] * p + v[1] * q, az + u[2] * p + v[2] * q) for p, q in corners]
    rb = [(bx + u[0] * p + v[0] * q, by + u[1] * p + v[1] * q, bz + u[2] * p + v[2] * q) for p, q in corners]
    for i in range(4):
        j = (i + 1) % 4
        g.poly([ra[i], ra[j], rb[j], rb[i]], "PSteel")


def turbine_tower(rnd):
    g = Geo()
    g.cyl(0, 0, 2.2, 0, 78, "PWhite", seg=16, r2=1.3)
    g.box(-1.6, 1.6, 78, 81, -4.5, 2.0, "PWhite")              # гондола (насочена към +Z)
    return g


def turbine_rotor(rnd):
    """Роторът е отделно – центърът му е на оста (играта го върти около Z)."""
    g = Geo()
    g.dome(0, 0, 0, 1.3, "PWhite", seg=12, rings=4)
    for k in range(3):
        a = 2 * math.pi * k / 3
        ca, sa = math.cos(a), math.sin(a)
        pts = [(0.0, 0.5, 0.3), (0.0, 38.0, 0.05), (1.6, 6.0, 0.0), (1.9, 2.0, 0.1)]
        rot = lambda p: (p[0] * ca - p[1] * sa, p[0] * sa + p[1] * ca, p[2])
        q = [rot(p) for p in pts]
        # лопатка в равнината XY (Godot), лицето към +Z
        g.poly([(q[0][0], q[0][1], 0.15), (q[3][0], q[3][1], 0.15), (q[2][0], q[2][1], 0.1), (q[1][0], q[1][1], 0.05)], "PWhite")
        g.poly([(q[1][0], q[1][1], -0.05), (q[2][0], q[2][1], -0.1), (q[3][0], q[3][1], -0.15), (q[0][0], q[0][1], -0.15)], "PWhite")
    return g


def hay_bale(rnd):
    g = Geo()
    # цилиндър легнал по X
    seg = 12
    r, L = 0.75, 1.2
    ring = lambda x: [(x, r + r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg)) for i in range(seg)]
    a, b = ring(-L / 2), ring(L / 2)
    for i in range(seg):
        j = (i + 1) % seg
        g.poly([a[i], a[j], b[j], b[i]], "PHay")
    g.poly(a[::-1], "PHay")
    g.poly(b, "PHay")
    return g


def fence(rnd):
    """4 м дървена ограда (за дворове)."""
    g = Geo()
    for x in (-2.0, 0.0, 2.0):
        g.box(x - 0.06, x + 0.06, 0, 1.2, -0.06, 0.06, "PBark")
    for y in (0.35, 0.9):
        g.box(-2.0, 2.0, y, y + 0.12, -0.04, 0.04, "BWood")
    return g


def kiosk(rnd):
    g = Geo()
    g.box(-1.5, 1.5, 0, 2.6, -1.2, 1.2, "BFacade")
    g.box(-1.3, 1.3, 1.0, 2.2, 1.2, 1.25, "BGlass")
    g.box(-1.7, 1.7, 2.6, 2.8, -1.4, 1.6, "BSign")
    return g


PROPS = {
    "tree_round": tree_round, "tree_poplar": tree_poplar, "tree_pine": tree_pine, "bush": bush,
    "lamp": street_lamp, "traffic_light": traffic_light, "bus_stop": bus_stop, "billboard": billboard,
    "pylon": pylon, "turbine_tower": turbine_tower, "turbine_rotor": turbine_rotor,
    "hay_bale": hay_bale, "fence": fence, "kiosk": kiosk,
}

if __name__ == "__main__":
    for name, fn in PROPS.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        _mats.clear()
        g = fn(random.Random(sum(map(ord, name))))
        ob = g.build("Prop")
        if name.startswith("tree") or name == "bush":
            for p in ob.data.polygons:
                p.use_smooth = True
        export(os.path.join(OUT, "prop_%s.glb" % name), ob)
        print("предмет: %-14s %5d стени" % (name, len(ob.data.polygons)))
    print("ГОТОВО")
