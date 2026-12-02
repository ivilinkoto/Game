"""CARGO STATE – патрулна кола на Пътна полиция (комби), изградена в Blender.

    blender --background --python build_police.py -- <изходна папка>

Ползва build_traffic.py (каросерия, колела). Възли: Body, Wheel_*.
Материали за играта: Paint (бяло), PoliceBlue (синята ивица), BeaconA / BeaconB (лампите на
сигналната лента – мигат последователно), PoliceText – място за надписа (Label3D в играта).
"""
import bpy, bmesh, math, os, sys

_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_traffic.py"), encoding="utf-8").read()
exec(_src.split("for spec, style in ((spec_sedan()")[0])


def police_materials():
    mat("PoliceBlue", (0.02, 0.09, 0.42), 0.4, 0.3, coat=0.8)
    mat("PoliceStripe", (0.95, 0.75, 0.05), 0.2, 0.3)
    mat("BeaconA", (0.05, 0.2, 1.0), 0.0, 0.1, emission=(0.1, 0.3, 1.0), strength=2.0)
    mat("BeaconB", (0.05, 0.2, 1.0), 0.0, 0.1, emission=(0.1, 0.3, 1.0), strength=2.0)
    mat("BeaconBase", (0.06, 0.06, 0.07), 0.3, 0.5)
    mat("Siren", (0.75, 0.76, 0.78), 0.8, 0.3)
    mat("PushBar", (0.03, 0.03, 0.035), 0.4, 0.5)


def livery(ob, spec):
    """Синя ивица по страните и жълт кант над нея (лицата на боята в този пояс)."""
    me = ob.data
    for m in ("PoliceBlue", "PoliceStripe"):
        me.materials.append(MATS[m])
    M = {m.name: i for i, m in enumerate(me.materials)}
    paint = M["Paint"]
    for f in me.polygons:
        if f.material_index != paint:
            continue
        c, n = f.center, f.normal
        if abs(n.x) < 0.5:
            continue
        belt = interp(spec["belt"], c.y)
        bot = interp(spec["bottom"], c.y)
        if bot + 0.12 < c.z < belt - 0.12:
            f.material_index = M["PoliceBlue"]
        elif belt - 0.12 <= c.z < belt - 0.07:
            f.material_index = M["PoliceStripe"]


def build_police():
    global PARTS
    reset_scene()
    car_materials()
    police_materials()
    spec = spec_estate()
    PARTS = []
    L, W = spec["L"], spec["W"]
    yf, yr = -L / 2, L / 2
    shell = body_shell(spec)
    half = W / 2
    rb = interp(spec["bottom"], yr - 0.35)
    cyl(0.035, 0.3, (W * 0.3, yr - 0.32, rb - 0.03), "Y", MATS["Chrome"], verts=16)
    wsy = spec["glass_y"][0] + 0.06
    wsz = interp(spec["belt"], wsy) + 0.05
    for k in (-1, 1):
        box(k * 0.25 - 0.28, k * 0.25 + 0.28, wsy - 0.005, wsy + 0.005, wsz, wsz + 0.012, MATS["CarTrim"])
    common_details(spec)
    # ---- сигнална лента на покрива: основа, две сини половини, говорител по средата
    ly = 0.35
    rz = interp(spec["top"], ly)
    box(-0.62, 0.62, ly - 0.17, ly + 0.17, rz - 0.01, rz + 0.05, MATS["BeaconBase"], bevel=0.02)
    for s, mname in ((-1, "BeaconA"), (1, "BeaconB")):
        x0, x1 = sorted((s * 0.13, s * 0.6))
        box(x0, x1, ly - 0.15, ly + 0.15, rz + 0.05, rz + 0.15, MATS[mname], bevel=0.03)
    box(-0.13, 0.13, ly - 0.14, ly + 0.14, rz + 0.05, rz + 0.13, MATS["Siren"], bevel=0.02)
    for s in (-1, 1):                                     # крачета на лентата
        box(s * 0.55 - 0.03, s * 0.55 + 0.03, ly - 0.12, ly + 0.12, rz - 0.04, rz, MATS["BeaconBase"])
    # ---- мигащи в решетката и отзад (малки)
    fz = interp(spec["bottom"], yf + 0.05) + 0.3
    for s, mname in ((-1, "BeaconA"), (1, "BeaconB")):
        box(s * 0.32 - 0.06, s * 0.32 + 0.06, yf - 0.02, yf + 0.01, fz - 0.02, fz + 0.02, MATS[mname])
    tz = interp(spec["top"], yr - 0.05) - 0.06
    for s, mname in ((-1, "BeaconB"), (1, "BeaconA")):
        box(s * 0.45 - 0.08, s * 0.45 + 0.08, yr - 0.03, yr + 0.01, tz - 0.02, tz + 0.02, MATS[mname])
    # ---- предна защитна рамка (push bar)
    pz0 = interp(spec["bottom"], yf + 0.1) + 0.02
    py = yf - 0.12
    for s in (-1, 1):
        cyl(0.025, 0.55, (s * 0.42, py, pz0 + 0.3), "Z", MATS["PushBar"], verts=10)
        cyl(0.02, 0.2, (s * 0.42, py + 0.1, pz0 + 0.1), "Y", MATS["PushBar"], verts=10)
    cyl(0.025, 0.9, (0, py, pz0 + 0.55), "X", MATS["PushBar"], verts=10)
    cyl(0.02, 0.9, (0, py, pz0 + 0.25), "X", MATS["PushBar"], verts=10)
    box(-0.32, 0.32, py - 0.01, py + 0.01, pz0 + 0.28, pz0 + 0.5, MATS["PushBar"])
    # ---- антена и прожектор на стълба
    cyl(0.006, 0.6, (0.3, 1.7, interp(spec["top"], 1.7) + 0.3), "Z", MATS["CarTrim"], verts=6)
    sy = spec["glass_y"][0] + 0.2
    sz = interp(spec["belt"], sy) + 0.25
    cyl(0.05, 0.1, (-(half - 0.02), sy, sz), "Y", MATS["Chrome"], verts=14)
    cyl(0.045, 0.01, (-(half - 0.02), sy - 0.055, sz), "Y", MATS["CarHead"], verts=14)
    join("Body", PARTS)
    livery(bpy.data.objects["Body"], spec)
    names = ["Body"] + wheels_for(spec, 2)
    export(os.path.join(OUT, "police_car.glb"), names)


build_police()
print("ГОТОВО")
