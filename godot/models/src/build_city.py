"""CARGO STATE – комплект сгради за градовете и селата, изграден в Blender.

    blender --background --python build_city.py -- <изходна папка>

Всеки вид е city_<вид>.glb с един възел „Building“ (земята е y=0, центърът на основата е в 0,
лицето – към +Z в Godot, т.е. към улицата). Материалите са по име – играта ги заменя с истински
(мазилка, бетон, керемиди…), фасадата се оцветява различно за всяка сграда, а прозорците светят
нощем на случаен принцип (виж world/window.gdshader).

Координатите в кода са като в Godot: x – надясно, y – нагоре, z – напред (към улицата).
"""
import bpy, bmesh, math, os, sys
import random

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(OUT, exist_ok=True)

MAT_COLORS = {
    "BFacade": (0.86, 0.85, 0.82),     # оцветява се за всяка сграда
    "BTrim": (0.93, 0.93, 0.91),       # корнизи, рамки, балкони
    "BBase": (0.42, 0.42, 0.42),       # цокъл
    "BGlass": (0.12, 0.16, 0.2),       # прозорци (светят нощем)
    "BFrame": (0.2, 0.21, 0.22),       # тъмни профили, врати
    "BRoof": (0.22, 0.22, 0.23),       # плосък покрив
    "BTiles": (0.62, 0.25, 0.15),      # керемиди
    "BMetal": (0.55, 0.57, 0.6),       # ламарина
    "BConcrete": (0.6, 0.6, 0.58),
    "BStone": (0.55, 0.5, 0.44),       # каменен цокъл (Пловдив)
    "BWood": (0.36, 0.22, 0.12),
    "BSign": (0.9, 0.35, 0.1),         # табели и сенници (оцветяват се)
    "BCopper": (0.35, 0.6, 0.5),       # куполи
    "BGold": (0.85, 0.65, 0.2),
    "BBrick": (0.55, 0.25, 0.18),
}


class Geo:
    """Натрупва геометрия по материали и прави един обект накрая (бързо – без стотици обекти)."""

    def __init__(self):
        self.verts = []
        self.faces = []       # (индекси, материал)

    def _v(self, x, y, z):
        # Godot (x, y нагоре, z напред) -> Blender (x, -z, y)
        self.verts.append((x, -z, y))
        return len(self.verts) - 1

    def poly(self, pts, mat):
        idx = [self._v(*p) for p in pts]
        self.faces.append((idx, mat))

    def box(self, x0, x1, y0, y1, z0, z1, mat, skip=()):
        if y0 <= 0.001 and "bottom" not in skip:
            skip = tuple(skip) + ("bottom",)          # на земята – дъното не се вижда
        x0, x1 = min(x0, x1), max(x0, x1)
        y0, y1 = min(y0, y1), max(y0, y1)
        z0, z1 = min(z0, z1), max(z0, z1)
        P = lambda x, y, z: (x, y, z)
        f = {
            "front": [P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1)],
            "back": [P(x1, y0, z0), P(x0, y0, z0), P(x0, y1, z0), P(x1, y1, z0)],
            "right": [P(x1, y0, z1), P(x1, y0, z0), P(x1, y1, z0), P(x1, y1, z1)],
            "left": [P(x0, y0, z0), P(x0, y0, z1), P(x0, y1, z1), P(x0, y1, z0)],
            "top": [P(x0, y1, z1), P(x1, y1, z1), P(x1, y1, z0), P(x0, y1, z0)],
            "bottom": [P(x0, y0, z0), P(x1, y0, z0), P(x1, y0, z1), P(x0, y0, z1)],
        }
        for k, q in f.items():
            if k not in skip:
                self.poly(q, mat)

    def face_z(self, x0, x1, y0, y1, z, side, mat):
        if side > 0:
            self.poly([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], mat)
        else:
            self.poly([(x1, y0, z), (x0, y0, z), (x0, y1, z), (x1, y1, z)], mat)

    def face_x(self, z0, z1, y0, y1, x, side, mat):
        if side > 0:
            self.poly([(x, y0, z1), (x, y0, z0), (x, y1, z0), (x, y1, z1)], mat)
        else:
            self.poly([(x, y0, z0), (x, y0, z1), (x, y1, z1), (x, y1, z0)], mat)

    def cyl(self, cx, cz, r, y0, y1, mat, seg=16, r2=None, cap=True):
        r2 = r if r2 is None else r2
        ring0 = [(cx + r * math.cos(2 * math.pi * i / seg), y0, cz + r * math.sin(2 * math.pi * i / seg)) for i in range(seg)]
        ring1 = [(cx + r2 * math.cos(2 * math.pi * i / seg), y1, cz + r2 * math.sin(2 * math.pi * i / seg)) for i in range(seg)]
        for i in range(seg):
            j = (i + 1) % seg
            self.poly([ring0[j], ring0[i], ring1[i], ring1[j]], mat)
        if cap and r2 > 0.001:
            self.poly(list(ring1), mat)

    def dome(self, cx, cy, cz, r, mat, seg=16, rings=6, onion=False):
        pts = []
        for k in range(rings + 1):
            a = (math.pi / 2) * k / rings
            rr = r * math.cos(a)
            yy = r * math.sin(a)
            if onion:                                     # луковичен купол
                rr *= 1.0 + 0.35 * math.sin(a * 2.0) * (1 - k / rings)
                yy *= 1.35
            pts.append([(cx + rr * math.cos(2 * math.pi * i / seg), cy + yy, cz + rr * math.sin(2 * math.pi * i / seg)) for i in range(seg)])
        for k in range(rings):
            for i in range(seg):
                j = (i + 1) % seg
                self.poly([pts[k][j], pts[k][i], pts[k + 1][i], pts[k + 1][j]], mat)

    def gable(self, x0, x1, z0, z1, y0, h, mat, over=0.5, along_x=True, wall=None):
        """Двускатен покрив; along_x – билото е по X. wall – материал за фронтоните."""
        x0 -= over; x1 += over; z0 -= over; z1 += over
        if along_x:
            zm = (z0 + z1) / 2
            self.poly([(x0, y0, z1), (x1, y0, z1), (x1, y0 + h, zm), (x0, y0 + h, zm)], mat)
            self.poly([(x1, y0, z0), (x0, y0, z0), (x0, y0 + h, zm), (x1, y0 + h, zm)], mat)
            if wall:
                o = over
                self.poly([(x0 + o, y0, z0 + o), (x0 + o, y0, z1 - o), (x0 + o, y0 + h * (1 - o / ((z1 - z0) / 2)), zm)], wall)
                self.poly([(x1 - o, y0, z1 - o), (x1 - o, y0, z0 + o), (x1 - o, y0 + h * (1 - o / ((z1 - z0) / 2)), zm)], wall)
        else:
            xm = (x0 + x1) / 2
            self.poly([(x1, y0, z1), (x1, y0, z0), (xm, y0 + h, z0), (xm, y0 + h, z1)], mat)
            self.poly([(x0, y0, z0), (x0, y0, z1), (xm, y0 + h, z1), (xm, y0 + h, z0)], mat)
            if wall:
                o = over
                self.poly([(x0 + o, y0, z1 - o), (x1 - o, y0, z1 - o), (xm, y0 + h * (1 - o / ((x1 - x0) / 2)), z1 - o)], wall)
                self.poly([(x1 - o, y0, z0 + o), (x0 + o, y0, z0 + o), (xm, y0 + h * (1 - o / ((x1 - x0) / 2)), z0 + o)], wall)

    def hip(self, x0, x1, z0, z1, y0, h, mat, over=0.6):
        """Четирискатен покрив."""
        x0 -= over; x1 += over; z0 -= over; z1 += over
        w, d = x1 - x0, z1 - z0
        if w >= d:
            a = (x0 + d / 2, y0 + h, (z0 + z1) / 2)
            b = (x1 - d / 2, y0 + h, (z0 + z1) / 2)
        else:
            a = ((x0 + x1) / 2, y0 + h, z0 + w / 2)
            b = ((x0 + x1) / 2, y0 + h, z1 - w / 2)
        c00, c10, c11, c01 = (x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)
        if w >= d:
            self.poly([c01, c11, b, a], mat)
            self.poly([c10, c00, a, b], mat)
            self.poly([c00, c01, a], mat)
            self.poly([c11, c10, b], mat)
        else:
            self.poly([c11, c10, a, b], mat)
            self.poly([c00, c01, b, a], mat)
            self.poly([c10, c00, a], mat)
            self.poly([c01, c11, b], mat)

    def build(self, name):
        me = bpy.data.meshes.new(name)
        mats = sorted({m for _, m in self.faces})
        me.from_pydata(self.verts, [], [f for f, _ in self.faces])
        for m in mats:
            me.materials.append(get_mat(m))
        for i, (_, m) in enumerate(self.faces):
            me.polygons[i].material_index = mats.index(m)
        me.validate()
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        for p in me.polygons:
            p.use_smooth = False
        return ob


_mats = {}


def get_mat(name):
    if name not in _mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*MAT_COLORS[name], 1.0)
        b.inputs["Roughness"].default_value = 0.2 if name == "BGlass" else 0.8
        b.inputs["Metallic"].default_value = 0.6 if name in ("BGlass", "BMetal", "BGold") else 0.0
        _mats[name] = m
    return _mats[name]


# ------------------------------------------------------------ части на фасади

def windows_front(g, x0, x1, z, floors, win_w, win_h, step, sill=True, side=1, frame=False, skip_x=()):
    """Прозорци на стена с нормала +Z (side=1) или -Z (side=-1) на дълбочина z.
    floors: списък от височини на долния ръб на прозорците."""
    n = max(1, int((x1 - x0) // step))
    off = (x1 - x0 - n * step) / 2 + step / 2
    for y in floors:
        for i in range(n):
            cx = x0 + off + i * step
            if any(abs(cx - s) < step * 0.5 for s in skip_x):
                continue
            zz = z + 0.02 * side
            g.face_z(cx - win_w / 2, cx + win_w / 2, y, y + win_h, zz, side, "BGlass")
            if sill:
                g.box(cx - win_w / 2 - 0.08, cx + win_w / 2 + 0.08, y - 0.1, y, z, z + 0.14 * side, "BTrim",
                      skip=("back", "bottom", "left", "right") if side > 0 else ("front", "bottom", "left", "right"))
            if frame:
                g.box(cx - win_w / 2 - 0.1, cx + win_w / 2 + 0.1, y + win_h, y + win_h + 0.12, z, z + 0.07 * side, "BTrim",
                      skip=("back", "left", "right") if side > 0 else ("front", "left", "right"))


def windows_side(g, z0, z1, x, floors, win_w, win_h, step, side=1, sill=True):
    """Прозорци на стена с нормала +X (side=1) или -X (side=-1)."""
    n = max(1, int((z1 - z0) // step))
    off = (z1 - z0 - n * step) / 2 + step / 2
    for y in floors:
        for i in range(n):
            cz = z0 + off + i * step
            xx = x + 0.02 * side
            g.face_x(cz - win_w / 2, cz + win_w / 2, y, y + win_h, xx, side, "BGlass")
            if sill:
                g.box(x, x + 0.14 * side, y - 0.1, y, cz - win_w / 2 - 0.08, cz + win_w / 2 + 0.08, "BTrim",
                      skip=("left", "bottom", "front", "back") if side > 0 else ("right", "bottom", "front", "back"))


def roof_stuff(g, x0, x1, z0, z1, y, rnd, n=3):
    """Неща по плоския покрив: вентилации, климатици, антени."""
    for _ in range(n):
        cx = rnd.uniform(x0 + 2, x1 - 2)
        cz = rnd.uniform(z0 + 2, z1 - 2)
        k = rnd.random()
        if k < 0.4:
            g.box(cx - 0.8, cx + 0.8, y, y + 1.0, cz - 0.6, cz + 0.6, "BMetal")
        elif k < 0.7:
            g.box(cx - 0.3, cx + 0.3, y, y + 1.4, cz - 0.3, cz + 0.3, "BConcrete")
        else:
            g.cyl(cx, cz, 0.05, y, y + 3.0, "BMetal", seg=6)


def parapet(g, x0, x1, z0, z1, y, h=0.9, t=0.25, mat="BTrim"):
    g.box(x0, x1, y, y + h, z1 - t, z1, mat)
    g.box(x0, x1, y, y + h, z0, z0 + t, mat)
    g.box(x0, x0 + t, y, y + h, z0, z1, mat)
    g.box(x1 - t, x1, y, y + h, z0, z1, mat)


# ------------------------------------------------------------ видове сгради

def panel_block(floors, w, rnd):
    """Панелен блок (типичната българска „панелка“): ивици лоджии, входове, фуги."""
    g = Geo()
    d = 12.0
    fh = 2.8
    base = 1.2
    H = base + floors * fh
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, base, z0, z1, "BBase")
    g.box(x0, x1, base, H, z0, z1, "BFacade", skip=("bottom",))
    # фуги между панелите (тънки тъмни линии) – хоризонтални по етажите
    for f in range(1, floors):
        y = base + f * fh
        g.face_z(x0, x1, y - 0.03, y + 0.03, z1 + 0.012, 1, "BBase")
        g.face_z(x0, x1, y - 0.03, y + 0.03, z0 - 0.012, -1, "BBase")
    panel = 3.6
    for k in range(1, int(w / panel)):
        x = x0 + k * panel
        g.face_z(x - 0.03, x + 0.03, base, H, z1 + 0.012, 1, "BBase")
        g.face_z(x - 0.03, x + 0.03, base, H, z0 - 0.012, -1, "BBase")
    ys = [base + f * fh + 0.85 for f in range(floors)]
    # лоджии: на всеки 2-ри панел отзад, затворени някъде (различни)
    for k in range(int(w / panel)):
        cx = x0 + panel * (k + 0.5)
        if k % 3 == 1:
            for f in range(floors):
                y = base + f * fh
                g.box(cx - 1.6, cx + 1.6, y + 0.05, y + 0.2, z0 - 1.2, z0, "BTrim")           # плоча
                closed = rnd.random() < 0.35
                g.box(cx - 1.6, cx + 1.6, y + 0.2, y + 1.15, z0 - 1.2, z0 - 1.1, "BTrim" if not closed else "BFacade")
                if closed:
                    g.box(cx - 1.5, cx + 1.5, y + 1.15, y + 2.4, z0 - 1.16, z0 - 1.12, "BGlass")
        else:
            pass
    windows_front(g, x0 + 0.6, x1 - 0.6, z1, ys, 1.4, 1.35, panel / 2)
    windows_front(g, x0 + 0.6, x1 - 0.6, z0, ys, 1.4, 1.35, panel / 2, side=-1, skip_x=[x0 + panel * (k + 0.5) for k in range(int(w / panel)) if k % 3 == 1])
    windows_side(g, z0 + 1, z1 - 1, x1, ys, 0.9, 1.2, 4.0)
    windows_side(g, z0 + 1, z1 - 1, x0, ys, 0.9, 1.2, 4.0, side=-1)
    # входове (отпред): козирка, врата, стълбищни прозорци
    n_ent = max(1, int(w // 18))
    for e in range(n_ent):
        cx = x0 + w * (e + 0.5) / n_ent
        g.box(cx - 0.9, cx + 0.9, 0, 2.3, z1, z1 + 0.05, "BFrame")
        g.box(cx - 1.8, cx + 1.8, 2.6, 2.8, z1, z1 + 1.6, "BTrim")
        g.box(cx - 1.6, cx + 1.6, 0, 0.3, z1, z1 + 1.8, "BConcrete")
    # покрив: борд, машинно помещение на асансьора, антени
    parapet(g, x0, x1, z0, z1, H, 0.6, 0.2, "BBase")
    g.box(x0, x1, H, H + 0.05, z0, z1, "BRoof")
    for e in range(n_ent):
        cx = x0 + w * (e + 0.5) / n_ent
        g.box(cx - 1.8, cx + 1.8, H, H + 2.6, -2.0, 1.5, "BFacade")
    roof_stuff(g, x0, x1, z0, z1, H, rnd, 4)
    return g


def tower(rnd):
    """Офис кула със стъклена фасада и вертикални ребра."""
    g = Geo()
    w, d, floors, fh = 24.0, 24.0, 16, 3.6
    H = floors * fh + 1.0
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, H, z0, z1, "BGlass", skip=("bottom",))
    # хоризонтални пояси на всеки етаж и вертикални ребра
    for f in range(floors + 1):
        y = f * fh + 1.0
        g.box(x0 - 0.06, x1 + 0.06, y - 0.18, y + 0.18, z0 - 0.06, z1 + 0.06, "BFrame")
    for k in range(13):
        t = -w / 2 + k * w / 12
        for (a, b) in ((z1, z1 + 0.35), (z0 - 0.35, z0)):
            g.box(t - 0.07, t + 0.07, 1.0, H, a, b, "BTrim")
        for (a, b) in ((x1, x1 + 0.35), (x0 - 0.35, x0)):
            g.box(a, b, 1.0, H, t - 0.07, t + 0.07, "BTrim")
    # фоайе, козирка
    g.box(x0 - 0.3, x1 + 0.3, 0, 1.0, z0 - 0.3, z1 + 0.3, "BBase")
    g.box(-6, 6, 4.2, 4.5, z1, z1 + 4, "BTrim")
    # корона и техника
    g.box(x0 + 2, x1 - 2, H, H + 4.0, z0 + 2, z1 - 2, "BFacade")
    g.box(x0 - 0.1, x1 + 0.1, H, H + 1.2, z0 - 0.1, z1 + 0.1, "BTrim")
    roof_stuff(g, x0 + 2, x1 - 2, z0 + 2, z1 - 2, H + 4.0, rnd, 3)
    return g


def office(rnd):
    """Офис сграда с ивични прозорци."""
    g = Geo()
    w, d, floors, fh = 30.0, 16.0, 5, 3.6
    H = floors * fh + 0.8
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, H, z0, z1, "BFacade", skip=("bottom",))
    for f in range(floors):
        y = f * fh + 1.4
        for (z, s) in ((z1, 1), (z0, -1)):
            g.box(x0 + 0.5, x1 - 0.5, y, y + 1.9, z + 0.02 * s - 0.03, z + 0.02 * s + 0.03, "BGlass")
            g.box(x0, x1, y - 0.2, y - 0.05, z, z + 0.35 * s, "BTrim")              # слънцезащитна козирка
        for (x, s) in ((x1, 1), (x0, -1)):
            g.box(x + 0.02 * s - 0.03, x + 0.02 * s + 0.03, y, y + 1.9, z0 + 0.5, z1 - 0.5, "BGlass")
    g.box(-5, 5, 0, 3.2, z1, z1 + 0.06, "BGlass")
    g.box(-6, 6, 3.4, 3.7, z1, z1 + 3.0, "BFrame")
    g.box(-5.6, -5.4, 0, 3.4, z1 + 2.7, z1 + 2.9, "BFrame")
    g.box(5.4, 5.6, 0, 3.4, z1 + 2.7, z1 + 2.9, "BFrame")
    parapet(g, x0, x1, z0, z1, H, 0.8, 0.25)
    g.box(x0, x1, H, H + 0.05, z0, z1, "BRoof")
    roof_stuff(g, x0, x1, z0, z1, H, rnd, 5)
    return g


def shop_row(rnd):
    """Жилищна сграда с магазини на партера: витрини, сенници, табели, балкони, корниз."""
    g = Geo()
    w, d = 22.0, 13.0
    gh, floors, fh = 4.4, 3, 3.1
    H = gh + floors * fh
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, gh, z0, z1, "BBase", skip=("bottom",))
    g.box(x0, x1, gh, H, z0, z1, "BFacade")
    # витрини на 3 магазина
    for k in range(3):
        cx = x0 + w * (k + 0.5) / 3
        g.box(cx - 2.8, cx + 2.8, 0.4, 3.3, z1 + 0.01, z1 + 0.06, "BGlass")
        g.box(cx - 2.9, cx + 2.9, 3.45, 4.15, z1, z1 + 0.18, "BSign")                  # табела
        # сенник (наклонен)
        g.poly([(cx - 2.9, 3.35, z1), (cx + 2.9, 3.35, z1), (cx + 2.9, 2.75, z1 + 1.6), (cx - 2.9, 2.75, z1 + 1.6)], "BSign")
        g.poly([(cx - 2.9, 2.75, z1 + 1.6), (cx + 2.9, 2.75, z1 + 1.6), (cx + 2.9, 2.45, z1 + 1.6), (cx - 2.9, 2.45, z1 + 1.6)], "BSign")
    g.box(x0, x1, gh - 0.1, gh + 0.25, z0 - 0.1, z1 + 0.3, "BTrim")                    # пояс над партера
    ys = [gh + f * fh + 0.8 for f in range(floors)]
    windows_front(g, x0 + 0.5, x1 - 0.5, z1, ys, 1.2, 1.6, 3.0, frame=True)
    windows_front(g, x0 + 0.5, x1 - 0.5, z0, ys, 1.2, 1.5, 3.0, side=-1)
    windows_side(g, z0 + 1, z1 - 1, x1, ys, 1.0, 1.4, 3.5)
    windows_side(g, z0 + 1, z1 - 1, x0, ys, 1.0, 1.4, 3.5, side=-1)
    # балкони с парапети
    for f in range(floors):
        y = gh + f * fh
        for cx in (x0 + 4.5, x1 - 4.5):
            g.box(cx - 2.0, cx + 2.0, y + 0.0, y + 0.15, z1, z1 + 1.2, "BTrim")
            g.box(cx - 2.0, cx + 2.0, y + 0.15, y + 1.1, z1 + 1.12, z1 + 1.2, "BFrame")
    # корниз и покрив с керемиди
    g.box(x0 - 0.3, x1 + 0.3, H, H + 0.4, z0 - 0.3, z1 + 0.5, "BTrim")
    g.hip(x0, x1, z0, z1, H + 0.4, 3.0, "BTiles", over=0.4)
    g.box(x1 - 4, x1 - 3.2, H + 1.5, H + 3.8, -1, -0.2, "BBrick")                      # комин
    return g


def old_house(rnd):
    """Възрожденска къща (Пловдив): каменен партер, издаден етаж с еркер, широка стреха."""
    g = Geo()
    w, d = 10.0, 9.0
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, 3.0, z0, z1, "BStone", skip=("bottom",))
    # етажът е издаден напред (еркер) с дървени конзоли
    g.box(x0 - 0.2, x1 + 0.2, 3.0, 6.2, z0, z1 + 0.9, "BFacade")
    for k in range(6):
        x = x0 + 0.6 + k * (w - 1.2) / 5
        g.poly([(x - 0.08, 2.4, z1), (x + 0.08, 2.4, z1), (x + 0.08, 3.0, z1 + 0.9), (x - 0.08, 3.0, z1 + 0.9)], "BWood")
    g.box(x0 - 0.25, x1 + 0.25, 2.95, 3.05, z0, z1 + 0.95, "BWood")
    windows_front(g, x0 + 0.6, x1 - 0.6, z1 + 0.9, [3.9], 0.9, 1.5, 1.6, sill=False, frame=True)
    windows_front(g, x0 + 1.5, x1 - 1.5, z1, [0.9], 0.7, 1.0, 3.0, sill=True)
    windows_side(g, z0 + 1, z1, x1 + 0.2, [3.9], 0.9, 1.5, 2.2)
    windows_side(g, z0 + 1, z1, x0 - 0.2, [3.9], 0.9, 1.5, 2.2, side=-1)
    windows_front(g, x0 + 1, x1 - 1, z0, [3.9], 0.9, 1.4, 2.2, side=-1)
    g.box(-0.6, 0.6, 0, 2.2, z1, z1 + 0.06, "BWood")                                    # порта
    # дървени рамки около прозорците на етажа
    g.box(x0 - 0.2, x1 + 0.2, 5.9, 6.2, z1 + 0.9, z1 + 0.95, "BWood")
    g.hip(x0 - 0.2, x1 + 0.2, z0, z1 + 0.9, 6.2, 2.4, "BTiles", over=1.1)
    g.box(1.8, 2.5, 7.0, 9.2, -1.2, -0.5, "BTiles")
    return g


def house_gable(rnd):
    """Едноетажна/двуетажна къща с двускатен покрив, комин и веранда."""
    g = Geo()
    w, d = 9.0, 8.0
    two = rnd.random() < 0.6
    H = 5.8 if two else 3.1
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, 0.5, z0, z1, "BBase")
    g.box(x0, x1, 0.5, H, z0, z1, "BFacade")
    ys = [1.4] + ([4.0] if two else [])
    windows_front(g, x0 + 0.5, x1 - 0.5, z1, ys, 1.1, 1.3, 2.6, skip_x=[0.0] if True else [])
    windows_front(g, x0 + 0.5, x1 - 0.5, z0, ys, 1.1, 1.3, 2.6, side=-1)
    windows_side(g, z0 + 0.5, z1 - 0.5, x1, ys, 1.0, 1.2, 3.5)
    windows_side(g, z0 + 0.5, z1 - 0.5, x0, ys, 1.0, 1.2, 3.5, side=-1)
    g.box(-0.55, 0.55, 0.5, 2.6, z1, z1 + 0.06, "BFrame")
    # веранда с покривче на 2 колони
    g.box(-2.2, 2.2, 0, 0.4, z1, z1 + 2.2, "BBase")
    g.poly([(-2.4, 2.9, z1), (2.4, 2.9, z1), (2.4, 2.5, z1 + 2.4), (-2.4, 2.5, z1 + 2.4)], "BTiles")
    for x in (-2.0, 2.0):
        g.box(x - 0.1, x + 0.1, 0.4, 2.5, z1 + 2.0, z1 + 2.2, "BFrame")
    g.gable(x0, x1, z0, z1, H, 2.8, "BTiles", over=0.5, along_x=True, wall="BFacade")
    g.box(2.0, 2.7, H + 1.0, H + 3.6, -1.6, -0.9, "BTiles")
    return g


def house_hip(rnd):
    """Квадратна двуетажна къща с четирискатен покрив и балкон."""
    g = Geo()
    w, d = 10.0, 10.0
    H = 6.0
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, 0.6, z0, z1, "BBase")
    g.box(x0, x1, 0.6, H, z0, z1, "BFacade")
    ys = [1.5, 4.1]
    windows_front(g, x0 + 0.5, x1 - 0.5, z1, ys, 1.2, 1.3, 2.5)
    windows_front(g, x0 + 0.5, x1 - 0.5, z0, ys, 1.2, 1.3, 2.5, side=-1)
    windows_side(g, z0 + 0.5, z1 - 0.5, x1, ys, 1.2, 1.3, 3.0)
    windows_side(g, z0 + 0.5, z1 - 0.5, x0, ys, 1.2, 1.3, 3.0, side=-1)
    g.box(-2.5, 2.5, 3.2, 3.4, z1, z1 + 1.4, "BTrim")
    g.box(-2.5, 2.5, 3.4, 4.3, z1 + 1.3, z1 + 1.4, "BFrame")
    g.box(-0.6, 0.6, 0.6, 2.8, z1, z1 + 0.06, "BFrame")
    g.hip(x0, x1, z0, z1, H, 2.6, "BTiles", over=0.6)
    g.box(-3.0, -2.3, H + 1.0, H + 3.4, -1.0, -0.3, "BTiles")
    return g


def villa(rnd):
    """Модерна вила: плоски покриви на две нива, големи стъкла, тераса."""
    g = Geo()
    g.box(-7, 7, 0, 3.4, -5, 5, "BFacade")
    g.box(-7, 1, 3.4, 6.6, -5, 3, "BFacade")
    g.box(-6.5, 6.5, 0.4, 3.0, 5.0, 5.05, "BGlass")
    g.box(-6.5, 0.5, 3.8, 6.2, 3.0, 3.05, "BGlass")
    g.box(1, 7, 3.4, 3.55, -5, 5, "BRoof")
    g.box(1, 7, 3.55, 4.5, 4.9, 5, "BGlass")                     # стъклен парапет
    g.box(-7.3, 1.3, 6.6, 6.9, -5.3, 3.6, "BTrim")
    g.box(-7.3, 7.3, 3.3, 3.45, -5.3, 5.6, "BTrim")
    windows_side(g, -4.5, 4.5, 7, [0.6], 1.5, 2.2, 3.0)
    windows_side(g, -4.5, 4.5, -7, [0.6, 3.9], 1.5, 2.0, 3.0, side=-1)
    g.box(-6, 6, 0, 0.3, 5, 8, "BBase")                       # тераса
    return g


def supermarket(rnd):
    g = Geo()
    w, d, H = 44.0, 30.0, 7.0
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, H, z0, z1, "BMetal", skip=("bottom",))
    g.box(x0, x1, H - 1.6, H + 0.6, z1, z1 + 0.3, "BSign")                               # лента с цвета на веригата
    g.box(-9, 9, 0, 4.4, z1, z1 + 0.08, "BGlass")
    g.box(-10, 10, 4.4, 4.8, z1, z1 + 4.5, "BTrim")
    for x in (-9.5, 9.5):
        g.box(x - 0.2, x + 0.2, 0, 4.4, z1 + 4.1, z1 + 4.5, "BFrame")
    g.box(x0, x1, H, H + 0.05, z0, z1, "BRoof")
    roof_stuff(g, x0, x1, z0, z1, H, rnd, 8)
    # рампа за зареждане отстрани
    g.box(x1, x1 + 3, 0, 1.2, -8, 4, "BConcrete")
    g.box(x1 - 0.02, x1 + 0.02, 1.2, 4.6, -6, -1, "BFrame")
    # навес за колички
    g.box(-18, -12, 2.4, 2.6, z1 + 6, z1 + 9, "BTrim")
    return g


def factory(rnd):
    """Завод: трионообразен покрив (северни светлини), висок комин, резервоари."""
    g = Geo()
    w, d, H = 50.0, 28.0, 9.0
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, H, z0, z1, "BBrick", skip=("bottom", "top"))
    teeth = 6
    for k in range(teeth):
        a = x0 + w * k / teeth
        b = x0 + w * (k + 1) / teeth
        g.poly([(a, H, z1), (b, H, z1), (b, H + 4, z1), ], "BBrick")
        g.poly([(b, H, z0), (a, H, z0), (b, H + 4, z0)], "BBrick")
        g.poly([(a, H, z0), (a, H, z1), (b, H + 4, z1), (b, H + 4, z0)], "BMetal")
        g.poly([(b, H + 4, z0), (b, H + 4, z1), (b, H, z1), (b, H, z0)], "BGlass")
    windows_front(g, x0 + 1, x1 - 1, z1, [3.0], 2.6, 3.4, 4.2, sill=False)
    windows_front(g, x0 + 1, x1 - 1, z0, [3.0], 2.6, 3.4, 4.2, sill=False, side=-1)
    g.box(-3, 3, 0, 5.0, z1, z1 + 0.1, "BMetal")
    g.cyl(x1 + 6, z0 + 5, 1.6, 0, 32, "BBrick", seg=14, r2=1.1)
    for k in range(4):
        g.cyl(x1 + 6, z0 + 5, 1.5 - k * 0.08, 6 + k * 7, 6.5 + k * 7, "BTrim", seg=14)
    for k in range(2):
        g.cyl(x1 + 6, z1 - 4 - k * 7, 3.0, 0, 9, "BMetal", seg=16)
        g.dome(x1 + 6, 9, z1 - 4 - k * 7, 3.0, "BMetal", seg=16, rings=3)
    return g


def barn(rnd):
    """Плевня с ламаринен покрив и силоз."""
    g = Geo()
    w, d, H = 18.0, 11.0, 5.5
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, H, z0, z1, "BFacade", skip=("bottom",))
    g.gable(x0, x1, z0, z1, H, 3.2, "BMetal", over=0.4, along_x=True, wall="BFacade")
    g.box(-2.5, 2.5, 0, 4.2, z1, z1 + 0.08, "BFrame")
    for x in (x0 + 3, x1 - 3):
        g.box(x - 0.6, x + 0.6, 3.0, 3.8, z1, z1 + 0.05, "BGlass")
    g.cyl(x1 + 4.5, 0, 3.2, 0, 13, "BMetal", seg=18)
    g.cyl(x1 + 4.5, 0, 3.3, 13, 15.5, "BMetal", seg=18, r2=0.4)
    return g


def church(rnd):
    """Селска църква: кораб, апсида, камбанария с купол и кръст."""
    g = Geo()
    g.box(-4, 4, 0, 7, -7, 7, "BFacade", skip=("bottom",))
    g.gable(-4, 4, -7, 7, 7, 3.2, "BTiles", over=0.4, along_x=False, wall="BFacade")
    g.cyl(0, -7, 3.0, 0, 6.0, "BFacade", seg=14, cap=False)
    g.dome(0, 6.0, -7, 3.2, "BTiles", seg=14, rings=4)
    windows_side(g, -6, 6, 4, [3.0], 0.8, 2.0, 3.2, sill=False)
    windows_side(g, -6, 6, -4, [3.0], 0.8, 2.0, 3.2, side=-1, sill=False)
    # камбанария отпред
    g.box(-2, 2, 0, 15, 6.5, 10.5, "BFacade")
    for (a, b, c, e) in ((-1.0, 1.0, 10.5, 10.56), (-1.0, 1.0, 6.44, 6.5)):
        g.box(a, b, 11, 13.5, c, e, "BFrame")
    g.box(-2.3, 2.3, 15, 15.4, 6.2, 10.8, "BTrim")
    g.cyl(0, 8.5, 1.6, 15.4, 16.6, "BFacade", seg=12, cap=False)
    g.dome(0, 16.6, 8.5, 1.7, "BCopper", seg=12, rings=5, onion=True)
    g.box(-0.08, 0.08, 18.6, 20.6, 8.42, 8.58, "BGold")
    g.box(-0.6, 0.6, 19.8, 19.95, 8.42, 8.58, "BGold")
    g.box(-1.0, 1.0, 0, 2.6, 10.5, 10.56, "BFrame")
    return g


def hotel(rnd):
    """Морски хотел: ленти балкони на всеки етаж, стъклени парапети, покривна тераса."""
    g = Geo()
    w, d, floors, fh = 36.0, 14.0, 11, 3.1
    H = 4.0 + floors * fh
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, 4.0, z0, z1, "BGlass", skip=("bottom",))
    g.box(x0, x1, 4.0, H, z0, z1, "BFacade")
    for f in range(floors):
        y = 4.0 + f * fh
        g.box(x0 + 0.5, x1 - 0.5, y + 0.4, y + 2.6, z1 + 0.01, z1 + 0.05, "BGlass")
        g.box(x0, x1, y, y + 0.18, z1, z1 + 1.8, "BTrim")
        g.box(x0, x1, y + 0.18, y + 1.1, z1 + 1.74, z1 + 1.8, "BTrim")
        for k in range(10):
            x = x0 + w * k / 9
            g.box(x - 0.08, x + 0.08, y, y + fh, z1 + 0.01, z1 + 1.8, "BTrim")
    windows_front(g, x0 + 1, x1 - 1, z0, [4.0 + f * fh + 0.8 for f in range(floors)], 1.2, 1.3, 3.0, side=-1)
    g.box(x0 - 0.3, x1 + 0.3, H, H + 0.5, z0 - 0.3, z1 + 2.1, "BTrim")
    g.box(-6, 6, H + 0.5, H + 3.5, -4, 2, "BFacade")
    g.box(x0, x1, 3.6, 4.0, z1, z1 + 4.0, "BTrim")                                    # козирка над входа
    g.box(-4, 4, 4.3, 5.3, z1 + 3.0, z1 + 3.2, "BSign")
    return g


def warehouse(rnd):
    g = Geo()
    w, d, H = 26.0, 16.0, 7.0
    x0, x1, z0, z1 = -w / 2, w / 2, -d / 2, d / 2
    g.box(x0, x1, 0, H, z0, z1, "BMetal", skip=("bottom",))
    for k in range(27):
        x = x0 + k
        g.box(x - 0.05, x + 0.05, 0.2, H - 0.2, z1, z1 + 0.06, "BTrim")
    g.gable(x0, x1, z0, z1, H, 1.6, "BMetal", over=0.3, along_x=True, wall="BMetal")
    for x in (-7, 0, 7):
        g.box(x - 2, x + 2, 0, 4.2, z1 + 0.06, z1 + 0.12, "BFrame")
    return g


BUILDINGS = {
    "panel9": lambda r: panel_block(9, 36.0, r),
    "panel6": lambda r: panel_block(6, 28.8, r),
    "panel12": lambda r: panel_block(12, 21.6, r),
    "tower": tower,
    "office": office,
    "shoprow": shop_row,
    "oldhouse": old_house,
    "house_gable": house_gable,
    "house_hip": house_hip,
    "villa": villa,
    "supermarket": supermarket,
    "factory": factory,
    "barn": barn,
    "church": church,
    "hotel": hotel,
    "warehouse": warehouse,
}


def export(path, ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)


if __name__ == "__main__":
    for name, fn in BUILDINGS.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        _mats.clear()
        g = fn(random.Random(sum(map(ord, name))))
        ob = g.build("Building")
        export(os.path.join(OUT, "city_%s.glb" % name), ob)
        print("сграда: %-12s %6d стени" % (name, len(ob.data.polygons)))
    print("ГОТОВО")
