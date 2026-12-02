"""CARGO STATE – шест различни влекача (за автосалона), изградени със скрипт в Blender.

    blender --background --python build_trucks.py -- <models/trucks> <scripts/truck_models.gd>

Използва помощните функции и библиотеката от части на build_models.py. Кабината (вътрешността,
волана, уредите, огледалата) е на едно и също място във всички модели, за да работят
изгледът от кабината, вратата и камерата; всичко останало се сменя според спецификацията:
покрив, лице (решетка, фарове, броня), тип (кабина над двигателя / дълъг преден капак),
оси (6x4 / 4x2), ауспух, резервоари, обтекатели, огледала, джанти, декор и покривни екстри.
Освен .glb файловете пише и scripts/truck_models.gd – геометрията за физиката в Godot
(колела, колизии, фарове, мигачи) в координатите на камиона.
"""
import os, sys, math

_here = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
_args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
_src = open(os.path.join(_here, "build_models.py"), encoding="utf-8").read()
_src = _src.split("\nbuild_tractor()\n")[0]
exec(compile(_src, "build_models.py", "exec"), globals())
OUT = _args[0] if _args else "."
GD_OUT = _args[1] if len(_args) > 1 else os.path.join(OUT, "truck_models.gd")
os.makedirs(OUT, exist_ok=True)

BODY_Y = -0.785


def extra_mats(S):
    mat("Paint2", S["paint2"], 0.35, 0.28, coat=0.6)
    mat("RimPaint", S.get("rim_paint", (0.6, 0.05, 0.04)), 0.3, 0.35, coat=0.5)
    mat("BlackGloss", (0.012, 0.013, 0.015), 0.6, 0.12, coat=1.0)
    mat("LEDBlue", (0.1, 0.45, 1.0), 0.0, 0.1, emission=(0.15, 0.55, 1.0), strength=3.0)
    mat("Beacon", (1.0, 0.5, 0.05), 0.0, 0.08, emission=(1.0, 0.45, 0.03), strength=0.8)
    mat("Solar", (0.03, 0.06, 0.16), 0.8, 0.12, coat=1.0)
    mat("HoseOrange", (0.95, 0.38, 0.05), 0.0, 0.45)
    mat("Cream", (0.93, 0.88, 0.74), 0.1, 0.35, coat=0.5)


def recolor(ob, src, dst):
    for i, m in enumerate(ob.data.materials):
        if m is not None and m.name == src:
            ob.data.materials[i] = MATS[dst]
    return ob


def group(fn):
    """Изгражда няколко части с fn() и ги връща като един обект (в текущия модел)."""
    n0 = len(PARTS)
    fn()
    objs = PARTS[n0:]
    del PARTS[n0:]
    ob = join("grp", objs)
    PARTS.append(ob)
    return ob


def on_plane(zc, fn):
    """Части, построени спрямо вертикална равнина y = front_y(zc), се накланят като предната стена."""
    yp = front_y(zc)
    ob = group(lambda: fn(yp))
    return rot_apply(ob, rx=-FRONT_TILT, pivot=(0, yp, zc))


# ================================================================== кабина

ROOFS = {
    "high": [3.12, 3.2, 3.78, 3.97, 3.97, 3.94],
    "mid": [3.12, 3.2, 3.46, 3.58, 3.58, 3.55],
    "low": [3.12, 3.2, 3.3, 3.36, 3.36, 3.33],
}
CEIL = {"high": 3.68, "mid": 3.38, "low": 3.2}


def build_cab_v(S):
    P = MATS["Paint"]
    tops = ROOFS[S["roof"]]
    boxy = S.get("boxy", False)
    r = 0.08 if boxy else 0.25
    tw = 0.0 if boxy else 0.065            # стесняване нагоре (tumblehome)
    secs = [
        cab_section(lambda z: front_y(z), 1.17, 1.17 - tw, 1.32, tops[0], min(r, 0.16)),
        cab_section(lambda z: front_y(z) + 0.05, 1.215, 1.215 - tw, 1.3, tops[1], min(r, 0.2)),
        cab_section(lambda z: -3.3, 1.225, 1.225 - tw, 1.3, tops[2], r),
        cab_section(lambda z: -2.95, 1.225, 1.225 - tw, 1.3, tops[3], r),
        cab_section(lambda z: -1.32, 1.225, 1.225 - tw, 1.3, tops[4], r),
        cab_section(lambda z: -1.22, 1.2, 1.2 - tw, 1.32, tops[5], r * 0.9),
    ]
    cab = loft(secs, P, subdiv=1 if boxy else 2, inset=0.05, name="cab")
    cab.data.materials.append(MATS["Liner"])
    sol = cab.modifiers.new("shell", "SOLIDIFY")
    sol.thickness = 0.04
    sol.offset = -1.0
    sol.use_even_offset = True
    sol.material_offset = 1
    sol.material_offset_rim = 1
    bpy.context.view_layer.objects.active = cab
    bpy.ops.object.modifier_apply(modifier=sol.name)
    cab.data.materials.append(MATS["Interior"])
    dark = len(cab.data.materials) - 1
    for f in cab.data.polygons:
        c = f.center
        if f.material_index == 1 and c.y < -3.15 and c.z < 3.15:
            f.material_index = dark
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


def windshield(S):
    PL = MATS["Plastic"]
    on_front(-1.1, 1.1, 2.2, 2.27, 0.04, 0.006, PL, name="wsframe")
    on_front(-1.1, 1.1, 3.05, 3.12, 0.04, 0.006, PL, name="wsframe")
    on_front(-1.1, -1.03, 2.2, 3.12, 0.04, 0.006, PL, name="wsframe")
    on_front(1.03, 1.1, 2.2, 3.12, 0.04, 0.006, PL, name="wsframe")
    if S.get("split"):
        # разделено стъкло: колонка по средата с хромирана лайсна, две отделни стъкла
        on_front(-0.035, 0.035, 2.22, 3.1, 0.05, 0.01, PL, bevel=0.01, name="wspost")
        on_front(-0.012, 0.012, 2.24, 3.08, 0.02, 0.03, MATS["Chrome"], name="wspost")
        for (a, b) in ((-1.03, -0.03), (0.03, 1.03)):
            on_front(a, b, 2.26, 3.06, 0.02, 0.02, MATS["Glass"], bevel=0.015, name="windshield")
        for x in (-0.52, 0.52):
            on_front(x - 0.3, x + 0.3, 2.29, 2.31, 0.02, 0.035, PL, name="wiper")
            cyl(0.02, 0.04, (x - 0.3, front_y(2.3) - 0.04, 2.3), "Y", MATS["Chrome"], verts=10)
    else:
        on_front(-1.03, 1.03, 2.26, 3.06, 0.02, 0.02, MATS["Glass"], bevel=0.02, name="windshield")
        for x in (-0.5, 0.42):
            on_front(x - 0.45, x + 0.35, 2.29, 2.31, 0.02, 0.035, PL, name="wiper")
    v = S.get("visor", "plastic")
    if v:
        ob = place("visor", (0, front_y(3.14) - 0.2, 3.14), rx=-FRONT_TILT)
        if v == "chrome":
            recolor(ob, "Plastic", "Chrome")
        elif v == "paint":
            recolor(ob, "Plastic", "Paint")
    for s in (-1, 1):
        on_front(*sorted((s * 1.1, s * 1.19)), 2.2, 3.1, 0.03, 0.005, PL, name="apillar")


def cab_sides(S):
    PL, CH = MATS["Plastic"], MATS["Chrome"]
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.19, s * 1.232))
        for (ya, yb, za, zb) in ((-3.44, -2.43, 2.22, 2.27), (-3.44, -2.43, 3.08, 3.13),
                                 (-3.44, -3.39, 2.22, 3.13), (-2.48, -2.43, 2.22, 3.13)):
            box(x0, x1, ya, yb, za, zb, PL)
        gx0, gx1 = sorted((s * 1.2, s * 1.238))
        if S.get("quarter"):
            # ретро: отделно триъгълно (въртящо се) стъкълце отпред с хромирана рамка
            box(gx0, gx1, -3.4, -3.14, 2.26, 3.09, MATS["Glass"], bevel=0.01)
            box(gx0, gx1, -3.1, -2.47, 2.26, 3.09, MATS["Glass"], bevel=0.01)
            box(*sorted((s * 1.2, s * 1.245)), -3.14, -3.1, 2.24, 3.1, CH)
        else:
            box(gx0, gx1, -3.4, -2.47, 2.26, 3.09, MATS["Glass"], bevel=0.015)
        sx0, sx1 = sorted((s * 1.222, s * 1.234))
        box(sx0, sx1, -2.43, -2.41, 1.32, 3.13, PL)
        box(sx0, sx1, -3.5, -3.48, 1.32, 2.2, PL)
        box(sx0, sx1, -3.5, -2.41, 1.32, 1.34, PL)
        hx0, hx1 = sorted((s * 1.225, s * 1.26))
        box(hx0, hx1, -2.68, -2.5, 1.98, 2.03, CH, bevel=0.01)
        if S["front"] != "conv":
            box(*sorted((s * 1.236, s * 1.25)), -3.5, -3.42, 1.45, 1.52, MATS["Amber"])
        if S.get("extenders", True):
            box(*sorted((s * 1.14, s * 1.19)), -1.25, -0.9, 1.6, ROOFS[S["roof"]][4] - 0.09,
                MATS["Paint2"] if S.get("ext_paint2") else MATS["Paint"], bevel=0.02)


# ================================================================== декор

def deco(S):
    d = S.get("deco")
    top = ROOFS[S["roof"]][4]
    for s in (-1, 1):
        wx0, wx1 = sorted((s * 1.215, s * 1.245))
        if d == "bands":
            box(wx0, wx1, -3.0, -1.35, min(3.25, top - 0.6), min(3.4, top - 0.45), MATS["PaintWhite"], bevel=0.015)
            box(wx0, wx1, -2.2, -1.35, 2.0, 2.12, MATS["PaintWhite"], bevel=0.015)
        elif d == "sweep":
            # две диагонални ленти – от вратата нагоре назад
            for (z0, z1, m) in ((1.55, 1.7, "Paint2"), (1.76, 1.8, "Paint2")):
                b = box(wx0, wx1, -3.3, -1.2, z0, z1, MATS[m], bevel=0.01)
                rot_apply(b, rx=0.16, pivot=(0, -2.3, (z0 + z1) / 2))
        elif d == "twotone":
            box(*sorted((s * 1.224, s * 1.232)), -3.52, -1.24, 1.32, 1.86, MATS["Paint2"], bevel=0.005)
            box(*sorted((s * 1.226, s * 1.24)), -3.52, -1.24, 1.86, 1.885, MATS["Chrome"])
        elif d == "beltline":
            # светеща синя линия по колана на кабината (електрическия)
            box(*sorted((s * 1.226, s * 1.236)), -3.45, -1.3, 2.17, 2.2, MATS["LEDBlue"])
            box(*sorted((s * 1.215, s * 1.24)), -2.0, -1.35, 2.6, top - 0.35, MATS["Paint2"], bevel=0.02)
        elif d == "heavy":
            box(*sorted((s * 1.224, s * 1.232)), -3.52, -1.24, 1.32, 1.7, MATS["Paint2"], bevel=0.005)
            for k in range(6):                                                 # предупредителни ивици
                b = box(*sorted((s * 1.233, s * 1.238)), -3.3 + k * 0.22, -3.22 + k * 0.22, 1.36, 1.66, MATS["Amber"])
                rot_apply(b, rx=0.5, pivot=(0, -3.26 + k * 0.22, 1.51))
    if d == "twotone":
        on_front(-1.16, 1.16, 1.32, 1.86, 0.01, 0.004, MATS["Paint2"], name="lower")
        on_front(-1.16, 1.16, 1.86, 1.885, 0.012, 0.01, MATS["Chrome"], name="chromeline")


# ================================================================== лица (решетка, фарове, броня)
# Всяко лице връща (фарове, преден мигач): фаровете са [(x, y, z)] в Blender,
# мигачът – (център (x, y, z) за лявата страна, размер (x, y, z) в Blender).

def front_euro(S):
    CH = MATS["Chrome"]
    on_front(-0.92, 0.92, 1.4, 2.16, 0.04, 0.012, MATS["Plastic"], bevel=0.03, name="grille_base")
    for i in range(6):
        z = 1.47 + i * 0.115
        w = 0.88 - i * 0.025
        on_front(-w, w, z, z + 0.055, 0.04, 0.05, CH if i in (0, 3, 5) else MATS["Alu"], bevel=0.015, name="slat")
    place("grille_frame", (0, front_y(1.78) - 0.035, 1.78), rx=-FRONT_TILT)
    on_front(-0.16, 0.16, 1.96, 2.1, 0.03, 0.065, CH, bevel=0.02, name="badge")
    on_front(-0.11, 0.11, 1.99, 2.07, 0.02, 0.08, MATS["Plastic"], name="badge_in")
    for s in (-1, 1):
        place("headlight", (s * 1.06, front_y(1.52) - 0.028, 1.52), rx=-FRONT_TILT, mirror=(s < 0))
    place("bumper", (0, -3.5, 1.34))
    return [(s * 0.95, -3.8, 1.53) for s in (-1, 1)], ((1.2075, -3.532, 1.5225), (0.11, 0.25, 0.17))


def slim_lights(zc=1.56, x=0.78, w=0.5, h=0.095):
    """Тесни LED фарове: корпус, три прожекторни лещи, LED дъга отгоре, мигач в края."""
    def fn(yp):
        for s in (-1, 1):
            cx = s * x
            box(cx - w / 2, cx + w / 2, yp - 0.03, yp + 0.08, zc - h / 2, zc + h / 2, MATS["BlackGloss"], bevel=0.025, segs=3)
            for k in range(3):
                lx = cx + s * (-0.15 + k * 0.1)
                cyl(0.032, 0.03, (lx, yp - 0.03, zc - 0.008), "Y", MATS["Chrome"], verts=20)
                cyl(0.022, 0.034, (lx, yp - 0.033, zc - 0.008), "Y", MATS["HeadLight"], verts=20)
            tube([(cx - s * w * 0.47, yp - 0.036, zc + h * 0.32), (cx + s * w * 0.2, yp - 0.036, zc + h * 0.36),
                  (cx + s * w * 0.42, yp - 0.036, zc + h * 0.1)], 0.008, MATS["DRL"])
            box(*sorted((cx + s * w * 0.34, cx + s * w * 0.49)), yp - 0.036, yp - 0.02, zc - h * 0.38, zc + h * 0.05, MATS["Amber"])
            box(cx - w / 2 + 0.01, cx + w / 2 - 0.01, yp - 0.045, yp - 0.035, zc - h / 2 + 0.01, zc + h / 2 - 0.01, MATS["Glass"])
    on_plane(zc, fn)
    return [(s * x, front_y(zc) - 0.1, zc) for s in (-1, 1)], ((x + w * 0.42, front_y(zc) - 0.04, zc - 0.015), (0.09, 0.04, 0.06))


def bumper_painted(lip=True):
    ob = place("bumper", (0, -3.5, 1.34))
    recolor(ob, "Plastic", "Paint")
    if lip:
        b = box(-1.15, 1.15, -3.86, -3.66, 0.54, 0.575, MATS["Plastic"], bevel=0.012)    # аеро устна
        box(-0.78, 0.78, -3.84, -3.8, 0.575, 0.6, MATS["DarkMetal"])
    return ob


def front_aero(S):
    # голяма лъскаво-черна решетка с пчелна пита, сребърна хоризонтална лента и емблема-крило
    on_front(-0.95, 0.95, 1.4, 2.17, 0.04, 0.012, MATS["BlackGloss"], bevel=0.04, name="grille_base")

    def comb(yp):
        for r in range(7):
            z = 1.47 + r * 0.1
            off = 0.05 if r % 2 else 0.0
            for c in range(-8, 9):
                x = c * 0.1 + off
                if abs(x) > 0.86 - r * 0.012:
                    continue
                if abs(z - 1.8) < 0.06:
                    continue
                cyl(0.045, 0.025, (x, yp - 0.02, z), "Y", MATS["Plastic"], verts=6)
        box(-0.9, 0.9, yp - 0.055, yp - 0.02, 1.775, 1.825, MATS["Alu"], bevel=0.012)
        # емблема-крило
        for s in (-1, 1):
            b = box(*sorted((s * 0.02, s * 0.2)), yp - 0.075, yp - 0.05, 1.79, 1.81, MATS["Chrome"], bevel=0.008)
            rot_apply(b, ry=s * 0.25, pivot=(0, yp, 1.8))
        cyl(0.045, 0.03, (0, yp - 0.07, 1.8), "Y", MATS["Chrome"], verts=20)
        cyl(0.032, 0.033, (0, yp - 0.072, 1.8), "Y", MATS["Paint2"], verts=20)
    on_plane(1.8, comb)
    lights = slim_lights(1.52, 0.8, 0.5, 0.1)
    bumper_painted()
    return lights


def front_vintage(S):
    CH = MATS["Chrome"]

    def fn(yp):
        # хромирана рамка, вертикални пръти, голяма кръгла емблема
        box(-0.62, 0.62, yp - 0.03, yp + 0.02, 1.42, 2.1, MATS["DarkMetal"])
        tube([(-0.64, yp - 0.04, 1.4), (0.64, yp - 0.04, 1.4), (0.64, yp - 0.04, 2.12), (-0.64, yp - 0.04, 2.12),
              (-0.64, yp - 0.04, 1.4)], 0.022, CH, sides=12)
        for k in range(13):
            x = -0.57 + k * 0.095
            box(x - 0.012, x + 0.012, yp - 0.05, yp - 0.03, 1.43, 2.09, CH)
        cyl(0.11, 0.03, (0, yp - 0.07, 2.22), "Y", CH, verts=32)
        cyl(0.085, 0.034, (0, yp - 0.072, 2.22), "Y", MATS["Paint2"], verts=32)
        for (dx, dz) in ((0.0, 0.03), (-0.03, -0.02), (0.03, -0.02)):
            cyl(0.022, 0.04, (dx, yp - 0.08, 2.22 + dz), "Y", CH, verts=16)
        # двойни кръгли фарове с хромирани чаши
        for s in (-1, 1):
            for lx in (0.78, 1.0):
                x = s * lx
                cyl(0.1, 0.06, (x, yp - 0.03, 1.6), "Y", CH, verts=32, r2=0.085)
                cyl(0.083, 0.03, (x, yp - 0.065, 1.6), "Y", MATS["HeadLight"], verts=32)
                cyl(0.03, 0.035, (x, yp - 0.075, 1.6), "Y", CH, verts=16)
                box(x - 0.09, x + 0.09, yp - 0.085, yp - 0.075, 1.598, 1.602, MATS["Glass"])
            box(*sorted((s * 0.82, s * 0.98)), yp - 0.04, yp + 0.01, 1.76, 1.84, CH, bevel=0.01)
            box(*sorted((s * 0.835, s * 0.965)), yp - 0.05, yp - 0.035, 1.77, 1.83, MATS["Amber"])
    on_plane(1.75, fn)
    # хромирана броня с гумена ивица и „зъби“
    box(-1.27, 1.27, -3.84, -3.62, 0.98, 1.22, CH, bevel=0.05, segs=3)
    box(-1.26, 1.26, -3.86, -3.83, 1.06, 1.12, MATS["Rubber"])
    for s in (-1, 1):
        box(*sorted((s * 0.5, s * 0.62)), -3.9, -3.66, 0.95, 1.3, CH, bevel=0.04, segs=3)
        cyl(0.06, 0.03, (s * 0.95, -3.86, 1.1), "Y", MATS["Amber"], verts=20)
    box(-0.26, 0.26, -3.86, -3.84, 1.25, 1.36, MATS["Plate"], bevel=0.008)
    box(-1.2, 1.2, -3.66, -3.6, 1.2, 1.33, MATS["Plastic"])
    tube([(-0.1, -3.85, 0.95), (-0.1, -3.95, 0.92), (0.1, -3.95, 0.92), (0.1, -3.85, 0.95)], 0.02, MATS["HoseRed"])
    return [(s * 0.89, -3.82, 1.6) for s in (-1, 1)], ((0.9, front_y(1.8) - 0.06, 1.8), (0.16, 0.04, 0.08))


def front_heavy(S):
    DM = MATS["DarkMetal"]

    def fn(yp):
        box(-0.92, 0.92, yp - 0.02, yp + 0.03, 1.4, 2.16, MATS["Plastic"], bevel=0.02)
        for k in range(8):                                     # мрежа от стоманени пръти
            z = 1.45 + k * 0.095
            box(-0.88, 0.88, yp - 0.05, yp - 0.025, z, z + 0.03, DM)
        for k in range(11):
            x = -0.8 + k * 0.16
            box(x - 0.015, x + 0.015, yp - 0.065, yp - 0.04, 1.42, 2.14, DM)
        box(-0.96, 0.96, yp - 0.07, yp - 0.02, 2.13, 2.2, MATS["Paint2"], bevel=0.015)
        box(-0.96, 0.96, yp - 0.07, yp - 0.02, 1.36, 1.43, MATS["Paint2"], bevel=0.015)
        # триъгълна емблема
        for (a, b) in (((-0.12, 1.95), (0.0, 2.1)), ((0.0, 2.1), (0.12, 1.95)), ((-0.12, 1.95), (0.12, 1.95))):
            tube([(a[0], yp - 0.08, a[1]), (b[0], yp - 0.08, b[1])], 0.014, MATS["Chrome"])
    on_plane(1.78, fn)
    for s in (-1, 1):
        place("headlight", (s * 1.06, front_y(1.52) - 0.028, 1.52), rx=-FRONT_TILT, mirror=(s < 0))
        # предпазна решетка на фаровете
        y = front_y(1.52) - 0.1
        for k in range(4):
            x = s * (0.94 + k * 0.075)
            tube([(x, y + 0.02, 1.4), (x, y - 0.005, 1.64)], 0.008, DM, sides=6)
        tube([(s * 0.9, y + 0.02, 1.4), (s * 1.2, y + 0.02, 1.4)], 0.01, DM, sides=6)
        tube([(s * 0.9, y - 0.005, 1.64), (s * 1.2, y - 0.005, 1.64)], 0.01, DM, sides=6)
    # стоманена броня с рифелова горна част, тегличи и бул-бар
    box(-1.28, 1.28, -3.95, -3.58, 0.66, 1.3, DM, bevel=0.03)
    box(-1.27, 1.27, -3.95, -3.6, 1.3, 1.335, MATS["Checker"], bevel=0.008)
    for x in (-0.95, -0.35, 0.35, 0.95):
        box(x - 0.02, x + 0.02, -3.97, -3.94, 0.7, 1.26, MATS["Paint2"])
    for s in (-1, 1):
        tube([(s * 0.62, -3.95, 0.82), (s * 0.62, -4.08, 0.86), (s * 0.62, -4.08, 0.98), (s * 0.62, -3.95, 1.02)], 0.025, MATS["HoseRed"])
        box(*sorted((s * 1.0, s * 1.2)), -3.99, -3.95, 0.8, 0.96, DM)
        cyl(0.065, 0.03, (s * 1.1, -4.0, 0.88), "Y", MATS["HeadLight"], verts=20)
    box(-0.26, 0.26, -3.98, -3.95, 0.96, 1.1, MATS["Plate"], bevel=0.008)
    for x in (-1.08, -0.45, 0.45, 1.08):
        tube([(x, -3.92, 1.3), (x, -3.93, 1.75), (x, -3.83, 2.05)], 0.035, DM)
    tube([(-1.08, -3.83, 2.05), (1.08, -3.83, 2.05)], 0.035, DM)
    tube([(-1.08, -3.93, 1.72), (1.08, -3.93, 1.72)], 0.03, DM)
    box(-0.95, 0.95, -3.72, -3.5, 0.5, 0.66, DM)                                  # предпазна плоча
    return [(s * 0.95, -3.85, 1.53) for s in (-1, 1)], ((1.2075, -3.532, 1.5225), (0.11, 0.25, 0.17))


def front_electric(S):
    # затворена гладка маска, светеща лента през цялата ширина, синя емблема „Е“
    on_front(-0.95, 0.95, 1.42, 2.15, 0.03, 0.01, MATS["BlackGloss"], bevel=0.05, name="mask")

    def fn(yp):
        box(-1.0, 1.0, yp - 0.05, yp - 0.025, 2.12, 2.145, MATS["DRL"])
        box(-0.9, 0.9, yp - 0.045, yp - 0.025, 1.46, 1.472, MATS["LEDBlue"])
        for k in range(3):                                     # охлаждащи процепи
            box(-0.55, 0.55, yp - 0.05, yp - 0.02, 1.52 + k * 0.05, 1.54 + k * 0.05, MATS["DarkMetal"])
        # „Е“ от светещи пръчици
        box(-0.07, -0.045, yp - 0.07, yp - 0.04, 1.8, 1.98, MATS["LEDBlue"])
        for z in (1.8, 1.877, 1.955):
            box(-0.07, 0.07, yp - 0.07, yp - 0.04, z, z + 0.025, MATS["LEDBlue"])
        tube([(0.13 * math.cos(a), yp - 0.05, 1.89 + 0.13 * math.sin(a))
              for a in [i * math.pi * 2 / 24 for i in range(25)]], 0.01, MATS["Chrome"])
    on_plane(1.8, fn)
    lights = slim_lights(1.66, 0.82, 0.46, 0.085)
    bumper_painted()
    box(-1.0, 1.0, -3.83, -3.8, 0.62, 0.64, MATS["LEDBlue"])
    return lights


def front_conv(S):
    """Дълъг преден капак (американски тип): капак, калници, голяма хромирана решетка."""
    P, CH, DM = MATS["Paint"], MATS["Chrome"], MATS["DarkMetal"]
    secs = []
    for (y, w, zt, zb) in ((-3.45, 1.1, 2.36, 1.22), (-3.7, 1.1, 2.36, 1.22), (-4.4, 1.07, 2.33, 1.22),
                           (-5.2, 1.0, 2.27, 1.22), (-5.85, 0.93, 2.22, 1.22), (-6.02, 0.88, 2.18, 1.24)):
        pts = [(-w, zb), (w, zb), (w, zt - 0.3), (w - 0.06, zt - 0.06), (w - 0.3, zt), (-(w - 0.3), zt),
               (-(w - 0.06), zt - 0.06), (-w, zt - 0.3)]
        secs.append([(x, y, z) for (x, z) in pts])
    loft(secs, P, subdiv=2, inset=0.04, name="hood")
    box(-0.02, 0.02, -5.95, -3.6, 2.3, 2.36, CH)                                     # лайсна по капака
    # калници с ниша за колелото
    prof = [(-5.95, 0.62), (-5.97, 0.92), (-5.84, 1.16), (-5.58, 1.3), (-4.55, 1.33), (-4.18, 1.22),
            (-3.93, 0.98), (-3.86, 0.72), (-4.3, 0.5)]
    for k in range(13):
        a = -0.1 + (math.pi + 0.2) * k / 12
        prof.append((-5.0 + 0.66 * math.cos(a), 0.55 + 0.66 * math.sin(a)))
    prof.append((-5.93, 0.55))
    for s in (-1, 1):
        prism(prof, *sorted((s * 0.8, s * 1.27)), P, bevel=0.03, name="fender")
        box(*sorted((s * 1.0, s * 1.26)), -5.12, -4.88, 0.38, 0.6, MATS["Rubber"])
        # капакът на калника отдолу (тъмен), за да не се вижда кухо
        box(*sorted((s * 0.82, s * 1.25)), -5.6, -4.4, 1.22, 1.26, MATS["Plastic"])
        # въздушни филтри от двете страни на капака
        cyl(0.2, 0.8, (s * 1.36, -3.85, 1.95), "Z", CH, verts=32, bevel=0.02)
        cyl(0.21, 0.06, (s * 1.36, -3.85, 2.37), "Z", CH, verts=32, r2=0.12)
        for z in (1.7, 2.2):
            cyl(0.205, 0.03, (s * 1.36, -3.85, z), "Z", DM, verts=32)
        box(*sorted((s * 1.1, s * 1.2)), -3.9, -3.8, 1.75, 1.85, DM)
        # вентилационни ламели отстрани на капака
        for k in range(5):
            box(*sorted((s * 1.08, s * 1.11)), -5.55 + k * 0.08, -5.51 + k * 0.08, 1.55, 2.0, MATS["Alu"])
        # правоъгълни фарове върху калниците и габарит отгоре
        box(*sorted((s * 0.88, s * 1.24)), -5.98, -5.72, 1.08, 1.3, CH, bevel=0.03)
        for lx in (0.97, 1.15):
            box(*sorted((s * (lx - 0.075), s * (lx + 0.075))), -5.995, -5.98, 1.12, 1.26, MATS["HeadLight"])
        box(*sorted((s * 1.2, s * 1.272)), -5.8, -5.66, 1.12, 1.22, MATS["Amber"])
        cyl(0.03, 0.04, (s * 1.12, -5.5, 1.335), "Z", MATS["Amber"], verts=12)
        # стъпала под вратата
        place("steps", (s * 1.21, -3.25, 1.32), mirror=(s < 0))
    # голяма хромирана решетка с вертикални пръти, радиатор отзад
    box(-0.8, 0.8, -6.05, -5.6, 0.9, 1.3, DM)
    box(-0.74, 0.74, -6.08, -6.02, 0.98, 2.1, DM)
    tube([(-0.78, -6.1, 0.96), (0.78, -6.1, 0.96), (0.78, -6.1, 2.13), (-0.78, -6.1, 2.13), (-0.78, -6.1, 0.96)], 0.035, CH, sides=12)
    for k in range(15):
        x = -0.665 + k * 0.095
        box(x - 0.016, x + 0.016, -6.13, -6.09, 1.0, 2.1, CH)
    box(-0.7, 0.7, -6.12, -6.09, 1.53, 1.58, CH)
    # емблема и фигура на капака
    cyl(0.1, 0.03, (0, -6.13, 1.8), "Y", CH, verts=32)
    cyl(0.075, 0.035, (0, -6.135, 1.8), "Y", MATS["Paint2"], verts=32)
    b = box(-0.012, 0.012, -6.0, -5.8, 2.2, 2.32, CH, bevel=0.01)
    rot_apply(b, rx=-0.5, pivot=(0, -5.9, 2.25))
    # двигател и рама отпред (виждат се под капака)
    box(-0.45, 0.45, -5.5, -3.7, 0.62, 1.22, DM, bevel=0.03)
    for s in (-1, 1):
        box(*sorted((s * 0.36, s * 0.48)), -6.05, -3.4, 0.6, 0.9, DM, bevel=0.01)
    # хромирана броня
    box(-1.32, 1.32, -6.32, -6.08, 0.62, 1.0, CH, bevel=0.06, segs=3)
    box(-0.26, 0.26, -6.335, -6.31, 0.66, 0.8, MATS["Plate"], bevel=0.008)
    for s in (-1, 1):
        tube([(s * 0.55, -6.3, 0.62), (s * 0.55, -6.42, 0.58), (s * 0.55, -6.42, 0.48), (s * 0.55, -6.3, 0.46)], 0.025, MATS["HoseRed"])
        cyl(0.055, 0.03, (s * 1.05, -6.33, 0.82), "Y", MATS["HeadLight"], verts=20)
    return [(s * 1.06, -6.05, 1.19) for s in (-1, 1)], ((1.236, -5.73, 1.17), (0.06, 0.16, 0.12))


FRONTS = {"euro": front_euro, "aero": front_aero, "vintage": front_vintage, "heavy": front_heavy,
          "electric": front_electric, "conv": front_conv}


# ================================================================== огледала

def mirrors(S):
    kind = S.get("mirror", "lib")
    CH, PL = MATS["Chrome"], MATS["Plastic"]
    for s in (-1, 1):
        nm = "MirrorL" if s > 0 else "MirrorR"
        if kind == "lib":
            ob = place("mirror", (s * 1.58, -3.376, 2.72), mirror=(s < 0))
            if S.get("mirror_paint2"):
                recolor(ob, "Paint", "Paint2")
            MIRRORS.append((nm, s * 1.58, -3.372, 2.72, 0.17, 0.52))
        elif kind == "round":
            mx, mz = s * 1.58, 2.66
            tube([(s * 1.23, -3.3, 2.95), (s * 1.5, -3.45, 3.0), (mx, -3.45, mz + 0.14)], 0.016, CH)
            tube([(s * 1.23, -3.3, 2.32), (s * 1.48, -3.45, 2.4), (mx, -3.45, mz - 0.14)], 0.016, CH)
            cyl(0.135, 0.07, (mx, -3.47, mz), "Y", CH, verts=32)
            cyl(0.14, 0.02, (mx, -3.44, mz), "Y", PL, verts=32)
            MIRRORS.append((nm, mx, -3.428, mz, 0.2, 0.2))
        elif kind == "west":
            mx, mz = s * 1.62, 2.58
            box(mx - 0.13, mx + 0.13, -3.48, -3.4, mz - 0.3, mz + 0.3, PL, bevel=0.025)
            box(mx - 0.135, mx + 0.135, -3.49, -3.47, mz - 0.305, mz + 0.305, CH, bevel=0.01)
            for (za, zb) in ((2.95, mz + 0.25), (2.25, mz - 0.25)):
                tube([(s * 1.23, -3.32, za), (s * 1.45, -3.44, za), (mx - s * 0.13, -3.44, zb)], 0.016, CH)
            tube([(mx, -3.44, mz - 0.3), (mx, -3.44, 2.05)], 0.014, CH)
            cyl(0.11, 0.07, (mx, -3.46, 1.98), "Y", PL, verts=28)
            cyl(0.095, 0.075, (mx, -3.455, 1.98), "Y", MATS["Mirror"], verts=28)
            MIRRORS.append((nm, mx, -3.398, mz, 0.22, 0.54))


# ================================================================== покрив

def roof_extras(S, cab):
    CH, PL, DM = MATS["Chrome"], MATS["Plastic"], MATS["DarkMetal"]
    ex = S.get("roof_extra", [])
    RZ = roof_z(cab, -3.0)
    if "lightbar" in ex:
        LZ = RZ + 0.09
        cyl(0.028, 1.95, (0, -3.02, LZ), "X", CH, verts=12)
        for s in (-1, 1):
            tube([(s * 0.97, -3.02, LZ), (s * 0.97, -2.8, roof_z(cab, -2.8, s * 0.9) - 0.02)], 0.022, CH)
        for i in range(6):
            x = -0.75 + i * 0.3
            cyl(0.075, 0.12, (x, -3.08, LZ), "Y", CH, verts=20, bevel=0.01)
            cyl(0.063, 0.02, (x, -3.15, LZ), "Y", MATS["HeadLight"], verts=20)
    if "antennas" in ex:
        for s in (-1, 1):
            rz = roof_z(cab, -1.6, s * 0.9)
            cyl(0.012, 0.55, (s * 0.9, -1.6, rz + 0.26), "Z", PL, verts=6)
    if "horns" in ex:
        for s in (-1, 1):
            cyl(0.045, 0.35, (s * 0.35, -1.7, roof_z(cab, -1.7, s * 0.35) + 0.03), "Y", CH, verts=12, r2=0.07)
    if "big_horns" in ex:
        for (x, L) in ((0.25, 0.7), (0.5, 0.5)):
            z = roof_z(cab, -2.0, x) + 0.07
            cyl(0.04, L, (x, -2.0 + L / 2 - 0.4, z), "Y", CH, verts=16, r2=0.11)
            box(x - 0.03, x + 0.03, -2.1, -1.95, z - 0.08, z - 0.02, DM)
    if "markers" in ex:
        # пет оранжеви габарита по предния ръб на покрива
        z = roof_z(cab, -3.1) - 0.02
        for k in range(5):
            x = -0.5 + k * 0.25
            lathe([(0.0, -0.02), (0.045, -0.02), (0.05, 0.0), (0.03, 0.03), (0.0, 0.035)], MATS["Beacon"], segs=16,
                  loc=(0, 0, 0), name="mk")
            rot_apply(PARTS[-1], ry=-math.pi / 2)
            PARTS[-1].location = (x, -3.12, z)
            bpy.ops.object.transform_apply(location=True)
    if "beacons" in ex:
        for s in (-1, 1):
            y = -1.55
            z = roof_z(cab, y, s * 0.8)
            box(*sorted((s * 0.66, s * 0.94)), y - 0.14, y + 0.14, z - 0.02, z + 0.05, DM, bevel=0.01)
            lathe([(0.0, 0.0), (0.09, 0.0), (0.095, 0.06), (0.08, 0.14), (0.04, 0.18), (0.0, 0.19)], MATS["Beacon"],
                  segs=24, name="bc")
            rot_apply(PARTS[-1], ry=-math.pi / 2)
            PARTS[-1].location = (s * 0.8, y, z + 0.05)
            bpy.ops.object.transform_apply(location=True)
        z = roof_z(cab, -3.05) + 0.04
        box(-1.0, 1.0, -3.12, -3.0, z, z + 0.04, DM)
        for s in (-1, 1):
            box(*sorted((s * 0.95, s * 1.0)), -3.06, -2.75, z - 0.05, z + 0.04, DM)
        for x in (-0.75, -0.25, 0.25, 0.75):
            box(x - 0.12, x + 0.12, -3.14, -3.0, z + 0.04, z + 0.2, DM, bevel=0.015)
            box(x - 0.1, x + 0.1, -3.145, -3.13, z + 0.06, z + 0.18, MATS["HeadLight"])
    if "spoiler" in ex:
        # обтекател на покрива: тънко начало отпред, издига се назад до височината на ремаркето
        zr = ROOFS[S["roof"]][3]
        secs = []
        for (y, w, h) in ((-3.0, 1.7, 0.06), (-2.75, 2.0, 0.17), (-2.3, 2.18, 0.33), (-1.8, 2.24, 0.42), (-1.32, 2.26, 0.44), (-1.24, 2.22, 0.43)):
            secs.append(rrect(0, zr - 0.06 + h / 2, w, h, min(0.12, h * 0.45), y, n=3))
        loft(secs, MATS["Paint"], subdiv=2, inset=0.03, name="spoiler")
        for s in (-1, 1):                                                         # странични крилца
            box(*sorted((s * 1.13, s * 1.19)), -1.25, -0.9, ROOFS[S["roof"]][4] - 0.09, zr + 0.33, MATS["Paint"], bevel=0.02)
    if "solar" in ex:
        z = roof_z(cab, -2.2)
        box(-0.85, 0.85, -2.85, -1.55, z - 0.02, z + 0.035, MATS["Solar"], bevel=0.008)
        for k in range(1, 6):
            y = -2.85 + k * 0.217
            box(-0.84, 0.84, y - 0.004, y + 0.004, z + 0.03, z + 0.04, MATS["Alu"])
        box(-0.003, 0.003, -2.84, -1.56, z + 0.03, z + 0.04, MATS["Alu"])
        for s in (-1, 1):
            tube([(s * 0.86, -2.95, z), (s * 0.86, -1.45, z)], 0.014, MATS["Alu"])
    if "gutter" in ex:
        top = ROOFS[S["roof"]][3]
        for s in (-1, 1):
            box(*sorted((s * 1.19, s * 1.24)), -3.38, -1.24, top - 0.12, top - 0.08, CH)
        box(-0.35, 0.35, -2.3, -1.8, top - 0.02, top + 0.05, PL, bevel=0.015)                  # люк
        cyl(0.01, 0.7, (0.95, -1.5, top + 0.3), "Z", CH, verts=6)
        for s in (-1, 1):
            cyl(0.04, 0.05, (s * 1.05, -3.25, top - 0.02), "Z", MATS["Amber"], verts=12)
    if "snorkel" in ex:
        x = -1.28
        tube([(x, -1.45, 1.5), (x, -1.45, ROOFS[S["roof"]][3] - 0.05)], 0.1, PL, sides=16)
        cyl(0.17, 0.12, (x, -1.45, ROOFS[S["roof"]][3] + 0.01), "Z", PL, verts=24, r2=0.12)
        for z in (1.9, 2.7):
            box(-1.24, -1.18, -1.5, -1.4, z - 0.03, z + 0.03, DM)


# ================================================================== интериор (общ)

def interior(S):
    IT = CEIL[S["roof"]]
    IN, TR, LI, FA, LE = MATS["Interior"], MATS["Trim"], MATS["Liner"], MATS["Fabric"], MATS["Leather"]
    DM = MATS["DarkMetal"]
    box(-1.16, 1.16, -3.5, -1.3, 1.31, 1.35, MATS["Floor"])
    box(-0.98, 0.98, -3.05, -1.3, IT, IT + 0.04, LI)
    box(-1.14, 1.14, -1.34, -1.3, 1.35, IT + 0.08, TR)
    for s in (-1, 1):
        box(s * 0.55 - 0.3, s * 0.55 + 0.3, -3.25, -2.55, 1.35, 1.365, MATS["Rubber"], bevel=0.01)
    for s in (-1, 1):
        x0, x1 = sorted((s * 1.12, s * 1.165))
        box(x0, x1, -3.52, -1.3, 1.35, 2.27, TR)
        box(*sorted((s * 1.06, s * 1.12)), -3.3, -1.3, 3.08, max(3.12, min(3.5, IT)), LI)
        box(x0, x1, -2.46, -1.3, 2.2, 3.15, FA)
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
        box(*sorted((s * 1.0, s * 1.17)), max(-3.6, front_y(2.32) + 0.03), -3.44, 1.35, 2.32, IN)
        box(*sorted((s * 1.04, s * 1.13)), max(-3.52, front_y(3.12) + 0.03), -3.38, 2.2, 3.12, IN, bevel=0.02)
    # над стъклото и таванна конзола (при ниския покрив – само тахографът в таблото)
    box(-1.0, 1.0, max(-3.32, front_y(3.3) + 0.02), -3.05, 3.1, min(3.48, IT + 0.02), LI)
    if IT >= 3.35:
        cz = IT - 0.2
        box(-1.0, 1.0, -3.1, -2.85, cz, IT + 0.02, TR, bevel=0.05, segs=3)
        for x in (-0.74, -0.25, 0.25, 0.74):
            box(x - 0.22, x + 0.22, -2.86, -2.84, cz + 0.03, IT - 0.01, IN, bevel=0.01)
            box(x - 0.05, x + 0.05, -2.84, -2.83, cz + 0.07, cz + 0.09, MATS["Chrome"])
        tex_quad("TachoTex", (0.0, -2.835, cz + 0.12), 0.36, 0.09, yaw=0, pitch=0)
    else:
        box(-0.35, 0.35, -3.08, -2.95, IT - 0.1, IT + 0.02, TR, bevel=0.02)
        tex_quad("TachoTex", (0.0, -2.945, IT - 0.045), 0.36, 0.07, yaw=0, pitch=0)
    for x in (-0.5, 0.5):
        cyl(0.03, 0.01, (x, -2.5, IT + 0.035), "Z", MATS["Gauge"], verts=16)
    for s in (-1, 1):
        b = box(s * 0.52 - 0.33, s * 0.52 + 0.33, -3.33, -3.3, 2.94, 3.2, FA, bevel=0.02)
        rot_apply(b, rx=0.55, pivot=(0, -3.32, 3.18))

    def dash_sec(x, yf, ztop):
        prof = [(-3.5, 1.36), (-3.5, 2.0), (-3.42, ztop), (yf - 0.12, ztop + 0.02), (yf - 0.02, ztop - 0.05),
                (yf, ztop - 0.18), (yf + 0.01, 1.75), (yf - 0.06, 1.5), (yf - 0.18, 1.37)]
        return [(x, y, z) for (y, z) in prof]
    secs = []
    for (x, yf, zt) in ((-1.12, -3.12, 2.06), (-0.75, -3.1, 2.07), (-0.4, -3.04, 2.08), (-0.1, -2.98, 2.07),
                        (0.2, -3.0, 2.0), (0.55, -3.02, 1.98), (0.9, -3.0, 2.0), (1.12, -3.04, 2.04)):
        secs.append(dash_sec(x, yf, zt))
    loft(secs, IN, subdiv=2, inset=0.03, name="dash")
    hood = []
    for x in (0.2, 0.3, 0.55, 0.8, 0.9):
        e = 0.0 if 0.25 < x < 0.85 else -0.05
        prof = [(-3.24, 2.27 + e), (-3.22, 2.33 + e), (-3.1, 2.37 + e), (-2.98, 2.34 + e), (-2.95, 2.3 + e), (-2.99, 2.29 + e), (-3.12, 2.31 + e)]
        hood.append([(x, y, z) for (y, z) in prof])
    loft(hood, IN, subdiv=2, inset=0.01, name="hood")
    box(0.22, 0.88, -3.22, -3.08, 1.98, 2.3, IN)
    tex_quad("ClusterTex", (0.55, -3.06, 2.13), 0.6, 0.234, yaw=0, pitch=math.radians(-12))
    for (x0, x1, z0, z1) in ((0.23, 0.87, 2.0, 2.015), (0.23, 0.87, 2.247, 2.262), (0.23, 0.245, 2.0, 2.262), (0.855, 0.87, 2.0, 2.262)):
        box(x0, x1, -3.07, -3.055, z0, z1, MATS["Plastic"])
    secs = []
    for (x, yf) in ((-1.1, -3.13), (-0.6, -3.07), (-0.1, -3.0), (0.2, -3.02), (0.55, -3.04), (0.9, -3.02), (1.1, -3.06)):
        secs.append([(x, yf + dy, z) for (dy, z) in ((0.0, 1.9), (0.012, 1.9), (0.012, 1.925), (0.0, 1.925))])
    loft(secs, MATS[S.get("dash_trim", "Alu")], subdiv=1, inset=0.0, name="dash_trim")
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
    box(-0.95, -0.45, -3.11, -3.09, 1.55, 1.75, TR, bevel=0.01)
    box(-0.75, -0.65, -3.09, -3.08, 1.72, 1.74, MATS["Chrome"])
    cons = box(-0.36, 0.2, -3.08, -2.98, 1.45, 2.1, TR, bevel=0.03, segs=3)
    rot_apply(cons, rz=-0.28, pivot=(-0.08, -3.03, 1.75))
    tex_quad("NavScreen", (-0.08, -2.965, 1.94), 0.42, 0.235, yaw=-0.28, pitch=math.radians(-6))
    tex_quad("SwitchTex", (-0.08, -2.962, 1.66), 0.34, 0.2, yaw=-0.28, pitch=math.radians(-4))
    box(-0.28, 0.12, -3.0, -2.3, 1.35, 1.62, IN, bevel=0.04, segs=3)
    if S.get("gearstick", True):
        lathe([(0.0, 0.0), (0.06, 0.0), (0.035, 0.12), (0.012, 0.2)], LE, segs=16, loc=(0, 0, 0), name="boot")
        rot_apply(PARTS[-1], ry=-math.pi / 2)
        PARTS[-1].location = (0.1, -2.7, 1.62)
        bpy.ops.object.transform_apply(location=True)
        tube([(0.1, -2.7, 1.7), (0.11, -2.68, 1.88)], 0.012, MATS["Chrome"])
        lathe([(0.0, -0.05), (0.035, -0.04), (0.04, 0.0), (0.032, 0.04), (0.0, 0.05)], LE, segs=16, loc=(0, 0, 0), name="knob")
        rot_apply(PARTS[-1], ry=-math.pi / 2)
        PARTS[-1].location = (0.11, -2.68, 1.92)
        bpy.ops.object.transform_apply(location=True)
    else:
        # автоматична кутия: въртящ се селектор с осветен пръстен
        cyl(0.05, 0.05, (0.0, -2.7, 1.645), "Z", MATS["Chrome"], verts=24)
        cyl(0.055, 0.008, (0.0, -2.7, 1.622), "Z", MATS["LEDBlue"], verts=24)
        tex_quad("SwitchTex", (0.0, -2.45, 1.623), 0.16, 0.1, yaw=0, pitch=-math.pi / 2, face="up")
    for cx in (-0.2, -0.08):
        cyl(0.04, 0.02, (cx, -2.45, 1.615), "Z", MATS["Plastic"], verts=16)
    for px in (0.38, 0.55, 0.72):
        b = box(px - 0.05, px + 0.05, -3.32, -3.3, 1.4, 1.6, MATS["Alu"], bevel=0.01)
        rot_apply(b, rx=0.4, pivot=(px, -3.31, 1.5))
    tube([(0.55, -3.0, 1.78), (0.55, -2.85, 2.06), (0.55, -2.76, 2.16)], 0.055, IN)
    box(0.48, 0.62, -3.04, -2.9, 1.82, 1.94, IN, bevel=0.03)
    for s in (-1, 1):
        tube([(0.55 + s * 0.06, -2.93, 1.9), (0.55 + s * 0.2, -2.91, 1.91)], 0.008, IN)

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
        box(cx - 0.17, cx + 0.17, -2.42, -2.18, 1.36, 1.56, DM, bevel=0.02)
        box(cx - 0.19, cx + 0.19, -2.45, -2.15, 1.38, 1.43, MATS["Rubber"])
        b = box(cx - 0.15, cx + 0.15, -1.98, -1.86, 2.6, 2.84, LE, bevel=0.05, segs=3)
        rot_apply(b, rx=-0.16, pivot=(cx, -1.98, 1.72))
        for a in (-1, 1):
            box(cx + a * 0.31 - 0.035, cx + a * 0.31 + 0.035, -2.4, -2.02, 1.88, 1.95, LE, bevel=0.02)
        tube([(cx - 0.22, -1.92, 2.55), (cx - 0.05, -2.07, 2.1), (cx + 0.2, -2.12, 1.7)], 0.012, MATS["Plastic"])
    seat(0.55)
    seat(-0.55)
    box(-1.1, 1.1, -1.95, -1.36, 1.35, 1.9, IN)
    box(-1.08, 1.08, -1.93, -1.38, 1.9, 2.0, FA, bevel=0.03)
    cur = []
    for z in (2.05, 2.9, IT + 0.1):
        loop = []
        xs = [(-1.12 + 2.24 * i / 40) for i in range(41)]
        for x in xs:
            loop.append((x, -1.58 + 0.035 * math.sin(x * 16.0), z))
        for x in reversed(xs):
            loop.append((x, -1.565 + 0.035 * math.sin(x * 16.0), z))
        cur.append(loop)
    loft(cur, MATS["Curtain"], subdiv=0, inset=0.0, name="curtain")
    box(-1.12, 1.12, -1.6, -1.55, IT + 0.1, IT + 0.14, MATS["Chrome"])


def steering_and_needles(S):
    LE, TR = MATS["Leather"], MATS["Trim"]
    n0 = len(PARTS)
    RW = 0.3 if not S.get("big_wheel") else 0.33
    ring = [(RW + 0.026 * math.cos(a), 0.034 * math.sin(a)) for a in [i * math.pi * 2 / 16 for i in range(17)]]
    lathe([(r, x) for (r, x) in ring], MATS[S.get("wheel_rim", "Leather")], segs=64, name="w_ring")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    lathe([(RW - 0.028, -0.006), (RW - 0.031, 0.0), (RW - 0.028, 0.006)], MATS["Chrome"], segs=64, name="w_trim")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    spokes = (0.28, math.pi - 0.28, math.pi / 2) if not S.get("four_spoke") else (0.5, math.pi - 0.5, math.pi + 0.5, -0.5)
    for ang in spokes:
        ca, sa = math.cos(ang), math.sin(ang)
        secs = []
        for (t, w, h) in ((0.07, 0.075, 0.03), (0.15, 0.06, 0.026), (0.23, 0.045, 0.022), (RW - 0.015, 0.038, 0.02)):
            cx, cy = ca * t, sa * t
            px, py = -sa, ca
            secs.append([(cx + px * w / 2 * u, cy + py * w / 2 * u, h / 2 * v - 0.01)
                         for (u, v) in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        loft(secs, TR if not S.get("four_spoke") else MATS["Chrome"], subdiv=1, inset=0.0, name="spoke")
        tube([(ca * 0.08, sa * 0.08, 0.008), (ca * (RW - 0.03), sa * (RW - 0.03), 0.006)], 0.005, MATS["Alu"])
    pad = [rrect(0, 0, 0.17, 0.14, 0.05, 0.0), rrect(0, 0, 0.175, 0.145, 0.05, 0.02),
           rrect(0, 0, 0.16, 0.13, 0.045, 0.04), rrect(0, 0, 0.12, 0.09, 0.035, 0.05)]
    pad = [[(x, z, y - 0.015) for (x, y, z) in sec] for sec in pad]
    loft(pad, LE, subdiv=2, inset=0.0, name="pad")
    lathe([(0.03, -0.003), (0.034, 0.0), (0.03, 0.003)], MATS["Chrome"], segs=24, name="logo")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    PARTS[-1].location = (0, 0, 0.038)
    bpy.ops.object.transform_apply(location=True)
    cyl(0.028, 0.004, (0, 0, 0.037), "Z", MATS[S.get("logo_mat", "Screen")], verts=24)
    for s in (-1, 1):
        tex_quad("WheelBtnTex", (s * 0.15, 0.03, 0.012), 0.08, 0.04, yaw=0, pitch=0, face="z", angle=0.0)
    wparts = PARTS[n0:]
    del PARTS[n0:]
    sw = join("SteeringWheel", wparts)
    sw.location = (0.55, -2.72, 2.2)
    sw.rotation_euler = (math.radians(-46), 0, 0)
    for (nname, nx) in (("NeedleSpeed", 0.55 + 0.145), ("NeedleRPM", 0.55 - 0.145)):
        n0 = len(PARTS)
        box(-0.004, 0.004, -0.004, 0.0, -0.014, 0.08, MATS["Needle"])
        cyl(0.012, 0.008, (0, -0.004, 0), "Y", MATS["Plastic"], verts=12)
        nparts = PARTS[n0:]
        del PARTS[n0:]
        nd = join(nname, nparts)
        nd.location = (nx, -3.055, 2.14)
        nd.rotation_euler = (math.radians(-12), 0, 0)


# ================================================================== шаси

def chassis(S):
    PL, DM, CH = MATS["Plastic"], MATS["DarkMetal"], MATS["Chrome"]
    rear = S["rear_axles"]
    RE = max(rear[-1] + 0.65, 3.2)                # краят на рамата
    FA = S["front_axle"]
    back = S.get("back", -1.22)                   # гърбът на кабината / спалнята
    for s in (-1, 1):
        box(*sorted((s * 0.36, s * 0.48)), -3.4, RE, 0.78, 1.08, DM, bevel=0.01)
    for y in [-0.8, 0.9, RE - 0.25] + ([rear[0] + 0.65] if len(rear) > 1 else []):
        box(-0.48, 0.48, y - 0.05, y + 0.05, 0.8, 1.05, DM)
    for y in [FA] + rear:
        cyl(0.07, 1.9, (0, y, 0.55), "X", DM, verts=12)
        if y > 0:
            lathe([(0.0, -0.16), (0.2, -0.14), (0.24, 0.0), (0.2, 0.14), (0.0, 0.16)], DM, segs=20, loc=(0, y, 0.55), name="diff")
            for s in (-1, 1):
                cyl(0.12, 0.25, (s * 0.62, y, 0.9), "Z", MATS["Rubber"], verts=20, bevel=0.03)
                tube([(s * 0.62, y + 0.2, 0.6), (s * 0.55, y + 0.25, 1.0)], 0.03, MATS["Alu"])
        else:
            for s in (-1, 1):                                                       # листови ресори отпред
                for k in range(4):
                    box(*sorted((s * 0.36, s * 0.48)), y - 0.55 + k * 0.05, y + 0.55 - k * 0.05, 0.66 + k * 0.035, 0.69 + k * 0.035, DM)
    tube([(0, -1.4 if FA > -3 else -3.6, 0.7), (0, rear[0] - 0.3, 0.62)], 0.045, DM)
    if len(rear) > 1:
        tube([(0, rear[0] + 0.3, 0.62), (0, rear[1] - 0.15, 0.6)], 0.04, DM)
    # резервоари
    tanks = S.get("tanks", "dtank")
    ty = S.get("tank_y", -0.45)
    if tanks == "dtank":
        place("fuel_tank", (0.86, ty, 0.78))
        box(0.7, 1.12, ty + 0.85, ty + 1.2, 0.55, 0.98, MATS["PaintWhite"], bevel=0.05)
        cyl(0.045, 0.04, (0.95, ty + 1.03, 1.0), "Z", MATS["Blue"], verts=12)
    elif tanks in ("round_twin", "round_one"):
        for s in ((-1, 1) if tanks == "round_twin" else (1,)):
            m = CH if tanks == "round_twin" else MATS["Paint2"]
            L = 1.5
            cyl(0.33, L, (s * 0.86, ty, 0.78), "Y", m, verts=36, bevel=0.03)
            for y in (ty - L * 0.33, ty + L * 0.33):
                cyl(0.338, 0.07, (s * 0.86, y, 0.78), "Y", PL, verts=36)
            cyl(0.06, 0.05, (s * 0.86, ty - 0.2, 1.12), "Z", CH, verts=20)
            box(*sorted((s * 0.5, s * 0.6)), ty - 0.6, ty + 0.6, 0.55, 1.0, DM)
        if tanks == "round_one":
            box(-1.12, -0.7, ty - 0.2, ty + 0.2, 0.55, 0.98, MATS["PaintWhite"], bevel=0.05)
    elif tanks == "battery":
        for s in (-1, 1):
            box(*sorted((s * 0.55, s * 1.18)), -1.3, 0.65, 0.42, 1.12, PL, bevel=0.04)
            box(*sorted((s * 1.175, s * 1.19)), -1.25, 0.6, 1.0, 1.03, MATS["LEDBlue"])
            for k in range(9):
                y = -1.2 + k * 0.2
                box(*sorted((s * 1.17, s * 1.2)), y, y + 0.03, 0.5, 0.95, MATS["Alu"])
            tube([(s * 0.6, 0.6, 1.0), (s * 0.45, 0.8, 1.05), (s * 0.2, 1.0, 0.95)], 0.025, MATS["HoseOrange"])
            box(*sorted((s * 0.9, s * 1.1)), -1.15, -0.95, 1.12, 1.14, MATS["Plate"])        # „високо напрежение“
    # ляво: акумулатори, ауспух (шумозаглушител), въздушни балони
    ex = S.get("exhaust", "muffler")
    if tanks not in ("battery", "round_twin"):
        box(-1.18, -0.6, -1.25, -0.25, 0.48, 1.05, PL, bevel=0.04)
        box(-1.19, -0.62, -1.2, -0.3, 1.02, 1.07, MATS["Checker"], bevel=0.01)
    elif tanks == "round_twin":
        box(-1.18, -0.62, -0.05, 0.75, 0.48, 1.05, PL, bevel=0.04)
        box(-1.19, -0.64, 0.0, 0.7, 1.02, 1.07, MATS["Checker"], bevel=0.01)
    if ex == "muffler":
        box(-1.15, -0.55, -0.2, 0.75, 0.48, 1.08, MATS["Alu"], bevel=0.06, segs=3)
        tube([(-0.85, 0.75, 0.7), (-0.85, 1.05, 0.55), (-0.85, 1.25, 0.42)], 0.05, DM)
    top = S.get("stack_top", ROOFS[S["roof"]][3] + 0.35)
    sy = back + 0.17
    if ex == "stacks":
        for s in (-1, 1):
            x = s * 1.13
            tube([(s * 0.45, sy + 0.3, 0.72), (s * 0.9, sy + 0.1, 0.8), (x, sy, 1.0), (x, sy, top)], 0.075, CH, sides=16)
            cyl(0.095, 1.1, (x, sy, 2.35), "Z", MATS["Alu"], verts=24)               # перфориран топлинен щит
            for z in (1.85, 2.85):
                cyl(0.1, 0.03, (x, sy, z), "Z", CH, verts=24)
            b = cyl(0.08, 0.01, (x, sy, top + 0.02), "Z", CH, verts=20)
            rot_apply(b, ry=s * 0.6, pivot=(x - s * 0.08, sy, top))                    # капаче срещу дъжд
            for z in (1.6, 3.2):
                box(*sorted((s * 1.02, s * 1.06)), back - 0.02, sy, z - 0.04, z + 0.04, DM)
    elif ex == "stack":
        x = -1.13
        tube([(-0.45, sy + 0.4, 0.72), (-0.9, sy + 0.15, 0.85), (x, sy, 1.05), (x, sy, top)], 0.085, DM, sides=16)
        cyl(0.11, 1.4, (x, sy, 2.3), "Z", CH, verts=24)
        for k in range(10):
            cyl(0.112, 0.02, (x, sy, 1.65 + k * 0.14), "Z", DM, verts=24)
        b = cyl(0.09, 0.012, (x, sy, top + 0.03), "Z", MATS["Plastic"], verts=20)
        rot_apply(b, ry=-0.7, pivot=(x + 0.09, sy, top))
        for z in (1.4, 3.0):
            box(-1.06, -1.02, back - 0.02, sy, z - 0.04, z + 0.04, DM)
    for y in ((0.95, RE - 0.3) if len(rear) > 1 else (0.95, 1.3)):
        if tanks == "battery" and y < 1.0:
            continue
        cyl(0.13, 0.7, (-0.7, y, 0.62), "X", MATS["Alu"], verts=20, bevel=0.03)
    # мостик зад кабината, спирални маркучи
    hb = back + 0.27
    box(-0.5, 0.5, hb, hb + 0.5, 1.12, 1.16, MATS["Checker"], bevel=0.01)
    tube(helix((0.25, hb + 0.05, 2.6), (0.25, 1.4, 1.5), 0.07, 9), 0.014, MATS["HoseRed"])
    tube(helix((0.1, hb + 0.05, 2.55), (0.1, 1.4, 1.45), 0.07, 9), 0.014, MATS["HoseYellow"])
    tube([(-0.05, hb + 0.05, 2.5), (-0.05, hb + 0.7, 2.0), (-0.05, 1.4, 1.5)], 0.018, PL)
    box(-0.4, 0.4, hb - 0.05, hb + 0.05, 2.35, 2.75, DM, bevel=0.01)
    if S.get("spare"):
        cyl(0.5, 0.26, (0.0, hb + 0.25, 1.68), "Y", MATS["Rubber"], verts=32, bevel=0.06)
        cyl(0.33, 0.28, (0.0, hb + 0.25, 1.68), "Y", MATS["RimPaint"], verts=24)
        box(-0.5, 0.5, hb + 0.1, hb + 0.16, 1.16, 1.22, DM)
    # седло
    lathe([(0.0, -0.06), (0.68, -0.06), (0.7, -0.03), (0.7, 0.03), (0.0, 0.03)], DM, segs=36, name="fw")
    rot_apply(PARTS[-1], ry=math.pi / 2)
    PARTS[-1].location = (0, 2.2, 1.2)
    bpy.ops.object.transform_apply(location=True)
    box(-0.09, 0.09, 2.2, 2.92, 1.21, 1.245, PL)
    for s in (-1, 1):
        b = box(*sorted((s * 0.25, s * 0.6)), 2.75, 3.15, 1.12, 1.16, DM)
        rot_apply(b, rx=0.35, pivot=(0, 2.75, 1.16))
        box(*sorted((s * 0.3, s * 0.44)), 1.9, 2.5, 1.0, 1.16, DM)
    cyl(0.03, 0.4, (0.55, 2.2, 1.15), "X", MATS["HoseRed"], verts=8)
    # задни калници, калобрани, светлинна греда
    f0, f1 = rear[0] - 0.65, RE
    for s in (-1, 1):
        x0, x1 = sorted((s * 0.8, s * 1.45))
        fm = MATS["Paint"] if S.get("paint_fenders") else PL
        box(x0, x1, f0, f1, 1.17, 1.21, fm, bevel=0.015)
        box(x0, x1, f0, f0 + 0.05, 0.95, 1.2, fm)
        box(x0, x1, RE - 0.03, RE + 0.01, 0.28, 1.17, MATS["Rubber"])
        tube([(s * 0.48, (f0 + f1) / 2, 1.0), (s * 1.0, (f0 + f1) / 2, 1.17)], 0.025, DM)
    box(-1.2, 1.2, RE - 0.05, RE + 0.07, 0.72, 0.95, DM, bevel=0.01)
    for s in (-1, 1):
        place("tail_light", (s * 0.9, RE + 0.07, 0.835), mirror=(s < 0))
    box(-0.27, 0.27, RE + 0.05, RE + 0.08, 0.53, 0.68, MATS["Plate"])
    # странични обтекатели между колелата
    if S.get("skirts"):
        y0 = -1.38 if S["front"] != "conv" else -1.85
        y1 = rear[0] - 0.72
        for s in (-1, 1):
            box(*sorted((s * 1.2, s * 1.245)), y0, y1, 0.42, 1.27, MATS["Paint"], bevel=0.02)
            box(*sorted((s * 1.21, s * 1.25)), y0, y1, 0.38, 0.44, MATS["Plastic"], bevel=0.01)
            if S.get("deco") == "beltline":
                box(*sorted((s * 1.244, s * 1.25)), y0 + 0.05, y1 - 0.05, 0.95, 0.97, MATS["LEDBlue"])
            if S.get("deco") == "sweep":
                b = box(*sorted((s * 1.244, s * 1.252)), y0, y1, 0.75, 0.83, MATS["Paint2"], bevel=0.005)
                rot_apply(b, rx=0.12, pivot=(0, (y0 + y1) / 2, 0.79))
    # предни калници и стъпала (кабина над двигателя)
    if S["front"] != "conv":
        for s in (-1, 1):
            ob = place("front_fender", (s * 1.235, FA, 0.55), mirror=(s < 0))
            if S.get("paint_fenders"):
                recolor(ob, "Plastic", "Paint")
            st = place("steps", (s * 1.21, -1.86, 1.32), mirror=(s < 0))
            if S.get("skirts"):
                recolor(st, "Plastic", "Paint")
    return RE


def sleeper(S):
    """Отделна висока спалня зад кабината (американския влекач)."""
    back = S["back"]
    top = ROOFS[S["roof"]][4]
    secs = [cab_section(lambda z, y=y: y, 1.2, 1.12, 1.32, t, 0.25)
            for (y, t) in ((-1.3, top - 0.03), (-1.2, top), (back - 0.08, top), (back, top - 0.05))]
    loft(secs, MATS["Paint"], subdiv=2, inset=0.05, name="sleeper")
    for s in (-1, 1):
        box(*sorted((s * 1.19, s * 1.225)), -1.05, -0.78, 2.85, 3.2, MATS["Glass"], bevel=0.02)
        box(*sorted((s * 1.18, s * 1.222)), -1.08, -0.75, 2.82, 3.23, MATS["Chrome"], bevel=0.01)
        for k in range(6):
            box(*sorted((s * 1.2, s * 1.228)), -1.08 + k * 0.07, -1.05 + k * 0.07, 1.6, 2.0, MATS["Alu"])
        box(*sorted((s * 1.2, s * 1.235)), -1.0, -0.8, 2.25, 2.55, MATS["Paint2"], bevel=0.02)       # врата за багаж
        cyl(0.03, 0.04, (s * 1.2, -0.75, top - 0.12), "X", MATS["Amber"], verts=12)


# ================================================================== колела

def mywheel(name, width, dual, rim_color, dish, cover=None):
    global PARTS
    PARTS = []
    tires = [(-width * 0.53, width), (width * 0.53, width)] if dual else [(0.0, width)]
    for (cx, w) in tires:
        tire(cx, w, 0.55, MATS["Rubber"])
        cyl(0.345, w * 0.5, (cx - w * 0.22, 0, 0), "X", MATS["DarkMetal"], verts=32)
    outer = tires[-1][0] + tires[-1][1] / 2 - 0.02
    rim(outer, dish + (0.1 if dual else 0.0), rim_color)
    if cover:
        # гладък аеро капак върху джантата с отвори и син пръстен
        cx = outer - 0.01
        cyl(0.36, 0.02, (cx, 0, 0), "X", MATS[cover], verts=40, bevel=0.008)
        cyl(0.33, 0.024, (cx, 0, 0), "X", MATS["LEDBlue"] if cover == "Paint2" else MATS["DarkMetal"], verts=40)
        cyl(0.31, 0.028, (cx, 0, 0), "X", MATS[cover], verts=40)
        for k in range(5):
            a = 2 * math.pi * k / 5
            b = box(cx - 0.016, cx + 0.016, -0.03, 0.03, 0.17, 0.27, MATS["DarkMetal"])
            rot_apply(b, rx=a)
        cyl(0.07, 0.035, (cx + 0.005, 0, 0), "X", MATS["Chrome"], verts=24)
    return join(name, PARTS)


# ================================================================== сглобяване

def v3(x, y, z):
    return "Vector3(%.3f, %.3f, %.3f)" % (x, y, z)


def build_truck(S):
    global PARTS, RAKE, FRONT_TILT
    reset_scene()
    extra_mats(S)
    PARTS = []
    MIRRORS.clear()
    RAKE = S.get("rake", 0.065)
    FRONT_TILT = math.atan(RAKE)
    cab = build_cab_v(S)
    build_library()
    windshield(S)
    cab_sides(S)
    deco(S)
    lights, blink = FRONTS[S["front"]](S)
    mirrors(S)
    if S["front"] == "conv":
        sleeper(S)
    roof_extras(S, cab)
    interior(S)
    steering_and_needles(S)
    RE = chassis(S)
    join("Body", PARTS)
    names = ["Body", "WheelFront", "WheelRear", "SteeringWheel", "NeedleSpeed", "NeedleRPM"]
    for (mname, mx, my, mz, mw, mh) in MIRRORS:
        bm = bmesh.new()
        uv = bm.loops.layers.uv.new("UVMap")
        v = [bm.verts.new((mx - mw / 2, my, mz - mh / 2)), bm.verts.new((mx + mw / 2, my, mz - mh / 2)),
             bm.verts.new((mx + mw / 2, my, mz + mh / 2)), bm.verts.new((mx - mw / 2, my, mz + mh / 2))]
        f = bm.faces.new(v)
        f.normal_update()
        if f.normal.y < 0:
            f.normal_flip()
        for loop in f.loops:
            co = loop.vert.co
            loop[uv].uv = ((co.x - (mx - mw / 2)) / mw, (co.z - (mz - mh / 2)) / mh)
        ob = _obj(mname, bm)
        ob.data.materials.append(MATS["Mirror"])
        names.append(mname)
    rimm = S.get("rim", "Chrome")
    mywheel("WheelFront", 0.32, False, rimm, 0.1, S.get("cover"))
    mywheel("WheelRear", 0.28, True, rimm, 0.06, S.get("cover"))
    export(os.path.join(OUT, S["id"] + ".glb"), names)
    for ob in list(LIB.values()):
        bpy.data.objects.remove(ob, do_unlink=True)
    LIB.clear()

    # --- геометрия за Godot (координати на камиона: x, z_blender + BODY_Y, -y_blender)
    top = ROOFS[S["roof"]][3]
    if "spoiler" in S.get("roof_extra", []):
        top = max(top, ROOFS[S["roof"]][3] + 0.38)
    front = {"euro": -3.82, "aero": -3.88, "vintage": -3.92, "heavy": -4.1, "electric": -3.86, "conv": -3.62}[S["front"]]
    shapes = []
    cab_front = -3.62 if S["front"] != "conv" else -3.55
    cab_back = S.get("back", -1.22)
    shapes.append(((2.45, top - 1.3, cab_back - cab_front), (0, (1.3 + top) / 2 + BODY_Y, -(cab_front + cab_back) / 2)))
    if S["front"] == "conv":
        shapes.append(((2.6, 1.75, 2.85), (0, (0.6 + 2.35) / 2 + BODY_Y, -(-6.42 + -3.55) / 2)))
    else:
        shapes.append(((2.48, 0.72, abs(front - cab_front) + 0.1), (0, 0.17, -(front + cab_front) / 2)))
    shapes.append(((2.2, 0.6, RE - cab_back), (0, 0.05, -(RE + cab_back) / 2)))
    wheels = [(S["front_axle"], True, False)] + [(a, False, True) for a in S["rear_axles"]]
    return {
        "glb": "res://models/trucks/%s.glb" % S["id"],
        "wheels": "[" + ", ".join("[%.3f, %s, %s]" % (-y, str(st).lower(), str(tr).lower()) for (y, st, tr) in wheels) + "]",
        "shapes": "[" + ", ".join("[%s, %s]" % (v3(*sz), v3(*ps)) for (sz, ps) in shapes) + "]",
        "lamps": "[" + ", ".join(v3(x, z + BODY_Y, -y) for (x, y, z) in lights) + "]",
        "blink": "[[%s, %s], [%s, %s]]" % (v3(blink[0][0], blink[0][2], -blink[0][1]), v3(blink[1][0], blink[1][2], blink[1][1]),
                                           v3(0.94, 0.835, -(RE + 0.082)), v3(0.12, 0.15, 0.02)),
        "rear": "%.3f" % (-(RE + 0.08)),
        "front": "%.3f" % (-(-6.33 if S["front"] == "conv" else front)),
        "top": "%.3f" % top,
    }


SPECS = [
    # Балкан Титан – класическият европейски флагман (досегашният влекач)
    dict(id="titan", roof="high", front="euro", deco="bands", paint2=(0.92, 0.92, 0.9),
         roof_extra=["lightbar", "antennas", "horns"], exhaust="muffler", tanks="dtank",
         front_axle=-2.5, rear_axles=[1.6, 2.9], rim="Chrome"),
    # Родопа Аеро – аеродинамичен 4x2 със спойлер, обтекатели и LED фарове
    dict(id="aero", roof="mid", front="aero", deco="sweep", paint2=(0.75, 0.77, 0.8), rake=0.075,
         roof_extra=["spoiler", "antennas"], exhaust="muffler", tanks="dtank", skirts=True, visor=None,
         paint_fenders=True, mirror_paint2=True, front_axle=-2.5, rear_axles=[2.3], rim="Alu", gearstick=False),
    # Рила Хаулер – дълъг капак, хромирани комини, висока спалня
    dict(id="hauler", roof="high", front="conv", deco="twotone", paint2=(0.12, 0.12, 0.13), back=-0.6,
         roof_extra=["markers", "big_horns"], exhaust="stacks", tanks="round_twin", tank_y=-1.4, visor="chrome",
         mirror="west", extenders=False, front_axle=-5.0, rear_axles=[1.6, 2.9], rim="Chrome",
         stack_top=4.45, big_wheel=True, four_spoke=True, wheel_rim="Leather", dash_trim="Chrome"),
    # Витоша Класик – ретро кабина: ниска, ъгловата, разделено стъкло, кръгли фарове
    dict(id="klasik", roof="low", front="vintage", deco="twotone", paint2=(0.93, 0.88, 0.74), rake=0.03, boxy=True,
         split=True, quarter=True, visor="paint", roof_extra=["gutter"], exhaust="stack", tanks="round_one",
         mirror="round", extenders=False, front_axle=-2.5, rear_axles=[2.3], rim="RimPaint", rim_paint=(0.62, 0.06, 0.05),
         spare=True, stack_top=3.85, big_wheel=True, four_spoke=True, wheel_rim="Trim", paint_fenders=True),
    # Странджа Хеви – тежкотоварен: стоманена броня, бул-бар, маяци, шнорхел
    dict(id="heavy", roof="mid", front="heavy", deco="heavy", paint2=(0.1, 0.1, 0.11), rake=0.05,
         roof_extra=["beacons", "snorkel", "antennas"], exhaust="stack", tanks="dtank", mirror="west",
         ext_paint2=True, front_axle=-2.5, rear_axles=[1.6, 2.9], rim="RimPaint", rim_paint=(0.08, 0.08, 0.09),
         stack_top=4.15, visor="plastic"),
    # Пирин Е-Хибрид – тих хибрид: затворена маска, светеща лента, батерии, без ауспух
    dict(id="pirin", roof="high", front="electric", deco="beltline", paint2=(0.88, 0.9, 0.93), rake=0.075,
         roof_extra=["solar", "antennas"], exhaust="none", tanks="battery", skirts=True, visor=None,
         paint_fenders=True, front_axle=-2.5, rear_axles=[2.3], rim="Alu", cover="Paint2", gearstick=False,
         logo_mat="LEDBlue", dash_trim="Chrome"),
]


def write_gd(geo):
    lines = ["extends RefCounted",
             "## АВТОМАТИЧНО ГЕНЕРИРАН от models/src/build_trucks.py – не редактирай на ръка.",
             "## Геометрия на моделите влекачи в координатите на камиона (+Z напред, земята е на y = -0.785).",
             "##   wheels: [z, управляемо, задвижващо]; shapes: [размер, център]; lamps: фарове;",
             "##   blink: [[преден мигач център, размер], [заден ...]] за лявата страна (дясната е огледална)",
             "", "const MODELS := {"]
    for (mid, g) in geo:
        lines.append('\t"%s": {' % mid)
        for k in ("glb", "wheels", "shapes", "lamps", "blink", "rear", "front", "top"):
            val = g[k]
            if k == "glb":
                val = '"%s"' % val
            lines.append('\t\t"%s": %s,' % (k, val))
        lines.append("\t},")
    lines.append("}")
    with open(GD_OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


only = os.environ.get("TRUCKS")
geo = []
for S in SPECS:
    if only and S["id"] not in only.split(","):
        continue
    geo.append((S["id"], build_truck(S)))
    print("готов:", S["id"])
if not only:
    write_gd(geo)
print("ГОТОВО:", OUT)
