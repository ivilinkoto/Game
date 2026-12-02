"""CARGO STATE – пешеходци: реалистични хора от данните на MakeHuman (CC0), сглобени в Blender.

    blender --background --python build_people.py -- <mpfb/data> <system assets> <изходна папка>

Данни (свободни, CC0):
  * MPFB 2 (MakeHuman за Blender) – само папката data/: основното тяло (base.obj), форми на тялото
    (targets), скелет и тегла (rigs/standard/*.game_engine.json)
    https://extensions.blender.org/add-ons/mpfb/
  * MakeHuman system assets – дрехи, обувки, коси, вежди, мигли, очи, кожи
    https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip
Кодът на MPFB не се изпълнява – тук всичко се чете и сглобява наново.

Всеки човек е person_<име>.glb: скелет (53 кости) + тяло, дрехи, коса, вежди, очи, с анимации
„walk“ (ходене, цикъл 1.1 с) и „idle“ (стоене). Лицето е към +Z в Godot.
"""
import bpy, bmesh, gzip, json, math, os, sys
from mathutils import Vector, Matrix, Quaternion

ARGS = sys.argv[sys.argv.index("--") + 1:]
MPFB, SYSA, OUT = ARGS[0], ARGS[1], ARGS[2]
os.makedirs(OUT, exist_ok=True)
SC = 0.1                                  # MakeHuman е в дециметри


def to_bl(v):
    return Vector((v[0] * SC, -v[2] * SC, v[1] * SC))


# ------------------------------------------------------------ основното тяло

def load_obj(path):
    vs, vts, faces = [], [], []           # faces: (група, [(v, vt)])
    g = ""
    for line in open(path, encoding="utf-8", errors="ignore"):
        if line.startswith("v "):
            vs.append(tuple(map(float, line.split()[1:4])))
        elif line.startswith("vt "):
            vts.append(tuple(map(float, line.split()[1:3])))
        elif line.startswith("g "):
            g = line.split()[1]
        elif line.startswith("f "):
            idx = []
            for tok in line.split()[1:]:
                parts = tok.split("/")
                idx.append((int(parts[0]) - 1, int(parts[1]) - 1 if len(parts) > 1 and parts[1] else -1))
            faces.append((g, idx))
    return vs, vts, faces


BASE_V, BASE_VT, BASE_F = load_obj(os.path.join(MPFB, "3dobjs", "base.obj"))
_tcache = {}


def target(rel):
    if rel not in _tcache:
        d = {}
        p = os.path.join(MPFB, "targets", rel + ".target.gz")
        if os.path.exists(p):
            for line in gzip.open(p, "rt"):
                t = line.split()
                if len(t) == 4 and not line.startswith("#"):
                    d[int(t[0])] = (float(t[1]), float(t[2]), float(t[3]))
        _tcache[rel] = d
    return _tcache[rel]


def lerp_pair(v, lo_name, mid_name, hi_name):
    """Стойност 0..1 (0.5 = средно) -> тегла на двете съседни форми."""
    if v < 0.5:
        return [(lo_name, 1 - v / 0.5), (mid_name, v / 0.5)]
    return [(mid_name, 1 - (v - 0.5) / 0.5), (hi_name, (v - 0.5) / 0.5)]


def shaped(gender, age, muscle, weight, race="caucasian"):
    """Тялото с приложени макро форми (пол, възраст, мускули, тегло, раса) – по метода на MakeHuman."""
    V = [list(v) for v in BASE_V]
    gw = [("female", 1 - gender), ("male", gender)]
    t = max(0.0, min(1.0, (age - 0.5) / 0.5))
    aw = [("young", 1 - t), ("old", t)]
    mw = lerp_pair(muscle, "minmuscle", "averagemuscle", "maxmuscle")
    ww = lerp_pair(weight, "minweight", "averageweight", "maxweight")
    jobs = []
    for g, a in gw:
        for ag, b in aw:
            for m, c in mw:
                for wt, e in ww:
                    jobs.append(("macrodetails/universal-%s-%s-%s-%s" % (g, ag, m, wt), a * b * c * e))
            jobs.append(("macrodetails/%s-%s-%s" % (race, g, ag), a * b))
    for rel, k in jobs:
        if k < 1e-4:
            continue
        for i, d in target(rel).items():
            V[i][0] += d[0] * k
            V[i][1] += d[1] * k
            V[i][2] += d[2] * k
    return V


def group_center(V, name):
    idx = set()
    for g, f in BASE_F:
        if g == name:
            idx.update(i for i, _ in f)
    if not idx:
        return None
    s = [0.0, 0.0, 0.0]
    for i in idx:
        for k in range(3):
            s[k] += V[i][k]
    return [c / len(idx) for c in s]


# ------------------------------------------------------------ материали

def mhmat(path):
    d = {}
    for line in open(path, encoding="utf-8", errors="ignore"):
        t = line.strip().split(None, 1)
        if len(t) == 2 and not t[0].startswith("#") and not t[0].startswith("//"):
            d[t[0]] = t[1]
    return d


USE_NORMALS = False             # гънките са нарисувани в цветната текстура – без отделни карти (по-малък APK)
TEX_LIMIT = {"Skin": 512, "Clothes": 512, "Hair": 512, "Eyes": 128, "Eyebrows": 128, "Eyelashes": 128}


def make_material(name, folder, matfile, alpha=False, tint=None, rough=0.6):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    d = mhmat(os.path.join(folder, matfile)) if matfile else {}
    tex = d.get("diffuseTexture")
    if tex:
        img = bpy.data.images.load(os.path.join(folder, os.path.basename(tex)))
        lim = TEX_LIMIT.get(name.split("_")[0], 512)
        if max(img.size) > lim:
            img.scale(lim, lim)
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = img
        if tint:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            nt.links.new(n.outputs["Color"], mix.inputs[6])
            mix.inputs[7].default_value = (*tint, 1)
            nt.links.new(mix.outputs[2], b.inputs["Base Color"])
        else:
            nt.links.new(n.outputs["Color"], b.inputs["Base Color"])
        if alpha:
            nt.links.new(n.outputs["Alpha"], b.inputs["Alpha"])
            try:
                m.blend_method = "CLIP"
            except Exception:
                pass
    nm = d.get("normalmapTexture") if USE_NORMALS else None
    if nm and os.path.exists(os.path.join(folder, os.path.basename(nm))):
        n2 = nt.nodes.new("ShaderNodeTexImage")
        n2.image = bpy.data.images.load(os.path.join(folder, os.path.basename(nm)))
        if max(n2.image.size) > 512:
            n2.image.scale(512, 512)
        n2.image.colorspace_settings.name = "Non-Color"
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(n2.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], b.inputs["Normal"])
    return m


# ------------------------------------------------------------ дрехи, коса… (.mhclo)

def load_mhclo(path):
    info = {"refs": [], "delete": set(), "scale": {}}
    mode = None
    for line in open(path, encoding="utf-8", errors="ignore"):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        t = s.split()
        if t[0] in ("x_scale", "y_scale", "z_scale"):
            info["scale"][t[0][0]] = (int(t[1]), int(t[2]), float(t[3]))
            continue
        if t[0] == "obj_file":
            info["obj"] = t[1]
            continue
        if t[0] == "material":
            info["mat"] = t[1]
            continue
        if t[0] == "verts":
            mode = "verts"
            continue
        if t[0] == "delete_verts":
            mode = "delete"
            continue
        if mode == "verts":
            try:
                nums = [float(x) for x in t]
            except ValueError:
                continue                 # друг ред по средата (напр. vertexboneweights_file) – пропускаме
            if len(nums) >= 9:
                info["refs"].append(([int(nums[0]), int(nums[1]), int(nums[2])], nums[3:6], nums[6:9]))
            elif len(nums) == 1:
                info["refs"].append(([int(nums[0])] * 3, [1.0, 0.0, 0.0], [0.0, 0.0, 0.0]))
            else:
                mode = None
        elif mode == "delete":
            toks = s.replace("-", " - ").split()
            k = 0
            try:
                while k < len(toks):
                    if k + 2 < len(toks) and toks[k + 1] == "-":
                        info["delete"].update(range(int(toks[k]), int(toks[k + 2]) + 1))
                        k += 3
                    else:
                        info["delete"].add(int(toks[k]))
                        k += 1
            except ValueError:
                mode = None
    return info


def fit(info, V):
    """Позициите на върховете на дрехата за дадено тяло V (по 3 опорни върха + отместване)."""
    sc = {}
    for ax, k in (("x", 0), ("y", 1), ("z", 2)):
        if ax in info["scale"]:
            a, b, ref = info["scale"][ax]
            sc[k] = abs(V[a][k] - V[b][k]) / ref if ref else 1.0
        else:
            sc[k] = 1.0
    out = []
    for idx, w, off in info["refs"]:
        p = [0.0, 0.0, 0.0]
        for i, wi in zip(idx, w):
            for k in range(3):
                p[k] += V[i][k] * wi
        out.append([p[0] + off[0] * sc[0], p[1] + off[1] * sc[1], p[2] + off[2] * sc[2]])
    return out


# ------------------------------------------------------------ сглобяване

RIG = json.load(open(os.path.join(MPFB, "rigs", "standard", "rig.game_engine.json")))
WEIGHTS = json.load(open(os.path.join(MPFB, "rigs", "standard", "weights.game_engine.json")))["weights"]
VW = {}                                    # връх -> [(кост, тегло)]
for bone, lst in WEIGHTS.items():
    for vi, w in lst:
        VW.setdefault(vi, []).append((bone, w))


def mesh_object(name, verts_bl, faces, uvs, mat, weights_fn, arm):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts_bl, [], [f for f in faces])
    me.validate()
    if uvs:
        layer = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li, vi_loop in zip(poly.loop_indices, range(poly.loop_total)):
                layer.data[li].uv = uvs[poly.index][vi_loop]
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    groups = {}
    for vi in range(len(verts_bl)):
        for bone, w in weights_fn(vi):
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([vi], w, "ADD")
    ob.parent = arm
    mod = ob.modifiers.new("arm", "ARMATURE")
    mod.object = arm
    return ob


def decimate(ob, ratio):
    if ratio >= 0.999:
        return
    m = ob.modifiers.new("dec", "DECIMATE")
    m.ratio = ratio
    m.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_move_to_index(modifier="dec", index=0)
    bpy.ops.object.modifier_apply(modifier="dec")


def build_person(p):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    V = shaped(p["gender"], p["age"], p["muscle"], p["weight"], p.get("race", "caucasian"))
    # земята: петите на y=0
    body_idx = set(i for g, f in BASE_F if g == "body" for i, _ in f)
    miny = min(V[i][1] for i in body_idx)
    for v in V:
        v[1] -= miny

    # ---- скелет
    arm_data = bpy.data.armatures.new("Skeleton")
    arm = bpy.data.objects.new("Skeleton", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")

    def jpos(spec):
        if spec.get("strategy") == "CUBE":
            c = group_center(V, spec["cube_name"])
            if c is not None:
                return to_bl(c)
        dp = spec.get("default_position", [0, 0, 0])
        return Vector(dp) + Vector((0, 0, -miny * SC))
    ebs = {}
    for name, b in RIG.items():
        eb = arm_data.edit_bones.new(name)
        eb.head = jpos(b["head"])
        eb.tail = jpos(b["tail"])
        if (eb.tail - eb.head).length < 1e-3:
            eb.tail = eb.head + Vector((0, 0, 0.05))
        eb.roll = b.get("roll", 0.0)
        ebs[name] = eb
    for name, b in RIG.items():
        if b.get("parent"):
            ebs[name].parent = ebs[b["parent"]]
            ebs[name].use_connect = b.get("use_connect", False)
    bpy.ops.object.mode_set(mode="OBJECT")

    # ---- дрехи и др. (заради скритите под тях части на тялото)
    parts = []
    deleted = set()
    for kind, folder in p["assets"]:
        d = os.path.join(SYSA, kind, folder)
        cl = [f for f in os.listdir(d) if f.endswith(".mhclo")]
        if not cl:
            continue
        info = load_mhclo(os.path.join(d, cl[0]))
        deleted |= info["delete"]
        parts.append((kind, folder, d, info))

    # ---- тяло (само групата body, без скритото под дрехите)
    skin_dir = os.path.join(SYSA, "skins", p["skin"])
    skin_mat = make_material("Skin", skin_dir, [f for f in os.listdir(skin_dir) if f.endswith(".mhmat")][0], rough=0.55)
    used = {}
    verts, faces, uvs = [], [], []
    for g, f in BASE_F:
        if g != "body" or any(i in deleted for i, _ in f):
            continue
        poly = []
        for i, _ in f:
            if i not in used:
                used[i] = len(verts)
                verts.append(to_bl(V[i]))
            poly.append(used[i])
        faces.append(poly)
        uvs.append([BASE_VT[t] if t >= 0 else (0, 0) for _, t in f])
    inv = {v: k for k, v in used.items()}
    body = mesh_object("Body", verts, faces, uvs, skin_mat, lambda vi: VW.get(inv[vi], []), arm)
    decimate(body, p.get("body_dec", 0.35))

    # ---- облеклото, косата, веждите, очите
    for kind, folder, d, info in parts:
        vs, vts, fs = load_obj(os.path.join(d, info["obj"]))
        pos = fit(info, V)
        alpha = kind in ("hair", "eyebrows", "eyelashes")
        mat = make_material(kind.capitalize() + "_" + folder, d, info.get("mat"), alpha=alpha,
                            tint=p.get("hair_tint") if kind == "hair" else None, rough=0.7 if kind != "eyes" else 0.15)
        faces2 = [[i for i, _ in f] for _, f in fs]
        uvs2 = [[vts[t] if 0 <= t < len(vts) else (0, 0) for _, t in f] for _, f in fs]

        def wfn(vi, info=info):
            acc = {}
            idx, w, _ = info["refs"][vi]
            for i, wi in zip(idx, w):
                for bone, bw in VW.get(i, []):
                    acc[bone] = acc.get(bone, 0.0) + bw * wi
            return list(acc.items())
        ob = mesh_object(kind.capitalize(), [to_bl(v) for v in pos], faces2, uvs2, mat, wfn, arm)
        ratio = {"clothes": p.get("cloth_dec", 0.4), "hair": 0.5}.get(kind, 1.0)
        decimate(ob, ratio)

    # ---- очи (ниско-полигонални, с цвят на ириса)
    eyes_dir = os.path.join(SYSA, "eyes", "low-poly")
    info = load_mhclo(os.path.join(eyes_dir, [f for f in os.listdir(eyes_dir) if f.endswith(".mhclo")][0]))
    vs, vts, fs = load_obj(os.path.join(eyes_dir, info["obj"]))
    pos = fit(info, V)
    eye_mat = make_material("Eyes", os.path.join(SYSA, "eyes", "materials"), p.get("eyes", "brown") + ".mhmat", rough=0.1)

    def wfn_eye(vi):
        acc = {}
        idx, w, _ = info["refs"][vi]
        for i, wi in zip(idx, w):
            for bone, bw in VW.get(i, []):
                acc[bone] = acc.get(bone, 0.0) + bw * wi
        return list(acc.items())
    mesh_object("Eyes", [to_bl(v) for v in pos], [[i for i, _ in f] for _, f in fs],
                [[vts[t] if 0 <= t < len(vts) else (0, 0) for _, t in f] for _, f in fs], eye_mat, wfn_eye, arm)

    arms_down_rest(arm)
    relax_rest(arm)
    animate(arm)                     # оттук остава само падането
    for trk in list(arm.animation_data.nla_tracks):
        if trk.name in ("walk", "idle"):
            arm.animation_data.nla_tracks.remove(trk)
    for name in ("walk", "idle"):
        if name in bpy.data.actions:
            bpy.data.actions.remove(bpy.data.actions[name])
    make_anims(arm)
    # лицето на хората в MakeHuman е към -Y в Blender = +Z в Godot (както колите)
    bpy.ops.object.select_all(action="SELECT")
    path = os.path.join(OUT, "person_%s.glb" % p["name"])
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                              export_yup=True, export_animations=True, export_skins=True,
                              export_force_sampling=True, export_frame_range=False, export_nla_strips=True)
    tri = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print("човек: %-14s %6d стени" % (p["name"], tri))


# ------------------------------------------------------------ анимации

FPS = 30


def rot_bone(arm, name, axis, deg, frame, base_q=None):
    """Завъртане около ос в пространството на скелета (в покой), записано като ключ."""
    pb = arm.pose.bones[name]
    M = pb.bone.matrix_local.to_3x3()
    R = Quaternion(Vector(axis), math.radians(deg))
    local = (M.inverted() @ R.to_matrix() @ M).to_quaternion()
    if base_q is not None:
        local = local @ base_q
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = local
    pb.keyframe_insert("rotation_quaternion", frame=frame)


def arm_down_q(arm, name, side):
    """Ръцете на модела са разперени (A-поза) – завъртане, което ги спуска покрай тялото."""
    pb = arm.pose.bones[name]
    b = pb.bone
    d = (b.tail_local - b.head_local).normalized()
    want = Vector((0.18 * side, 0.02, -1.0)).normalized()
    R = d.rotation_difference(want)
    M = b.matrix_local.to_3x3()
    return (M.inverted() @ R.to_matrix() @ M).to_quaternion()


def arms_down_rest(arm):
    """Ръцете надолу като поза в покой: деформираме мрежите и записваме позата като нова „почивна“.
    Така люлеенето напред-назад при ходене е около правилната ос."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for s, side in (("l", 1), ("r", -1)):
        pb = arm.pose.bones["upperarm_" + s]
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = arm_down_q(arm, "upperarm_" + s, side)
    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob in [o for o in bpy.data.objects if o.type == "MESH"]:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="arm")
        mod = ob.modifiers.new("arm", "ARMATURE")
        mod.object = arm
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def animate(arm, fall_only=False):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    arm.animation_data_create()
    down = {s: Quaternion() for s in ("l", "r")}           # ръцете вече са надолу в покой
    X = (1, 0, 0)
    Y = (0, 1, 0)
    Z = (0, 0, 1)
    # ---- ходене: 1.1 с, 2 крачки
    walk = bpy.data.actions.new("walk")
    arm.animation_data.action = walk
    n = int(1.1 * FPS)
    for fi in range(n + 1):
        ph = fi / n
        f = fi + 1
        for s, off in (("l", 0.0), ("r", 0.5)):
            p = (ph + off) % 1.0
            sw = math.sin(2 * math.pi * p)
            thigh = -24.0 * sw + 3.0
            knee = 6.0 + 52.0 * max(0.0, math.cos(2 * math.pi * (p - 0.04))) ** 2
            foot = -0.55 * (thigh + knee) + 6.0 + 14.0 * max(0.0, -math.cos(2 * math.pi * (p + 0.18))) ** 3
            rot_bone(arm, "thigh_" + s, X, thigh, f)
            rot_bone(arm, "calf_" + s, X, knee, f)
            rot_bone(arm, "foot_" + s, X, foot, f)
            # ръцете – обратно на краката
            side = 1 if s == "l" else -1
            arm_sw = 14.0 * sw
            rot_bone(arm, "upperarm_" + s, X, arm_sw, f, down[s])
            rot_bone(arm, "lowerarm_" + s, X, -10.0 - 7.0 * max(0.0, -sw), f)
        bob = math.cos(4 * math.pi * ph)
        rot_bone(arm, "pelvis", Z, 4.0 * math.sin(2 * math.pi * ph), f)
        rot_bone(arm, "spine_01", Z, -3.0 * math.sin(2 * math.pi * ph), f)
        rot_bone(arm, "spine_03", Z, -2.5 * math.sin(2 * math.pi * ph), f)
        rot_bone(arm, "neck_01", X, 1.5 * bob, f)
        pb = arm.pose.bones["pelvis"]
        M = pb.bone.matrix_local.to_3x3()
        pb.location = M.inverted() @ Vector((0, 0, 0.016 * bob - 0.03))
        pb.keyframe_insert("location", frame=f)
    walk.use_fake_user = True
    trk = arm.animation_data.nla_tracks.new()
    trk.name = "walk"
    trk.strips.new("walk", 1, walk)
    # ---- стоене: леко дишане и пренасяне на тежестта (3 с)
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    idle = bpy.data.actions.new("idle")
    arm.animation_data.action = idle
    n = 3 * FPS
    for fi in range(0, n + 1, 3):
        ph = fi / n
        f = fi + 1
        br = math.sin(2 * math.pi * ph)
        for s in ("l", "r"):
            rot_bone(arm, "upperarm_" + s, X, 2.0 * br, f, down[s])
            rot_bone(arm, "lowerarm_" + s, X, -10.0, f)
            rot_bone(arm, "thigh_" + s, X, 0.0, f)
            rot_bone(arm, "calf_" + s, X, 2.0, f)
            rot_bone(arm, "foot_" + s, X, -1.0, f)
        rot_bone(arm, "spine_03", X, 1.2 * br, f)
        rot_bone(arm, "pelvis", Y, 1.5 * br, f)
        rot_bone(arm, "head", Z, 6.0 * math.sin(2 * math.pi * ph * 0.5), f)
    idle.use_fake_user = True
    trk2 = arm.animation_data.nla_tracks.new()
    trk2.name = "idle"
    trk2.strips.new("idle", 1, idle)
    arm.animation_data.action = None
    # ---- падане (при удар): ръцете нагоре, коленете свити, гърбът извит – отпуснато тяло (0.8 с)
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    fall = bpy.data.actions.new("fall")
    arm.animation_data.action = fall
    n = int(0.8 * FPS)
    for fi in range(0, n + 1, 2):
        k = fi / n
        e = 1 - (1 - k) ** 3                     # бързо в началото, после спокойно
        f = fi + 1
        for s, side in (("l", 1), ("r", -1)):
            rot_bone(arm, "upperarm_" + s, X, -95.0 * e, f)
            rot_bone(arm, "lowerarm_" + s, X, -45.0 * e, f)
            rot_bone(arm, "thigh_" + s, X, (-35.0 if s == "l" else -15.0) * e, f)
            rot_bone(arm, "calf_" + s, X, (70.0 if s == "l" else 40.0) * e, f)
            rot_bone(arm, "foot_" + s, X, 25.0 * e, f)
        rot_bone(arm, "spine_01", X, -18.0 * e, f)
        rot_bone(arm, "spine_03", X, -15.0 * e, f)
        rot_bone(arm, "head", X, 25.0 * e, f)
    fall.use_fake_user = True
    trk3 = arm.animation_data.nla_tracks.new()
    trk3.name = "fall"
    trk3.strips.new("fall", 1, fall)
    arm.animation_data.action = None
    bpy.ops.object.mode_set(mode="OBJECT")


# ------------------------------------------------------------ поза в покой и анимации
# Анимациите са по истински криви на походката (биомеханика): ъгли в тазобедрената става,
# коляното и глезена през цикъла, таз, който се надига/накланя/завърта, ръце в противофаза,
# гръб и глава, които компенсират. Височината на таза се смята така, че стъпалото на
# опорния крак винаги да стои на земята (без потъване и „летене“).

def _q(axis, deg):
    return Quaternion(Vector(axis), math.radians(deg))


def key_rot(arm, name, R, frame):
    """R – завъртане в пространството на скелета (в покой); записва се като ключ."""
    pb = arm.pose.bones[name]
    M = pb.bone.matrix_local.to_3x3()
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (M.inverted() @ R.to_matrix() @ M).to_quaternion()
    pb.keyframe_insert("rotation_quaternion", frame=frame)


def key_loc(arm, name, off, frame):
    pb = arm.pose.bones[name]
    M = pb.bone.matrix_local.to_3x3()
    pb.location = M.inverted() @ Vector(off)
    pb.keyframe_insert("location", frame=frame)


def relax_rest(arm):
    """Лактите почти изпънати (ръцете висят покрай тялото), пръстите леко свити – като нова поза в покой."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for s, side in (("l", 1), ("r", -1)):
        pb = arm.pose.bones["lowerarm_" + s]
        b = pb.bone
        d = (b.tail_local - b.head_local).normalized()
        want = Vector((0.06 * side, -0.14, -1.0)).normalized()
        M = b.matrix_local.to_3x3()
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (M.inverted() @ d.rotation_difference(want).to_matrix() @ M).to_quaternion()
        # краката: в покой (A-поза) стъпалата са разкрачени – изправяме ги под таза,
        # стъпалото остава хоризонтално
        tb = arm.pose.bones["thigh_" + s]
        hip = tb.bone.head_local
        ank = arm.pose.bones["foot_" + s].bone.head_local
        Rl = (ank - hip).normalized().rotation_difference(Vector((0.012 * side, 0.0, -1.0)).normalized())
        TM = tb.bone.matrix_local.to_3x3()
        tb.rotation_mode = "QUATERNION"
        tb.rotation_quaternion = (TM.inverted() @ Rl.to_matrix() @ TM).to_quaternion()
        fb_ = arm.pose.bones["foot_" + s]
        FM_ = fb_.bone.matrix_local.to_3x3()
        fb_.rotation_mode = "QUATERNION"
        fb_.rotation_quaternion = (FM_.inverted() @ Rl.inverted().to_matrix() @ FM_).to_quaternion()
        palm = Vector((-side, 0.0, 0.0))            # дланите гледат към бедрата
        for fname, curls in (("index", (14, 22, 14)), ("middle", (16, 24, 14)), ("ring", (18, 26, 14)), ("pinky", (20, 28, 14))):
            for k, deg in enumerate(curls):
                fb = arm.pose.bones["%s_%02d_%s" % (fname, k + 1, s)]
                fd = (fb.bone.tail_local - fb.bone.head_local).normalized()
                ax = fd.cross(palm)
                if ax.length < 1e-4:
                    continue
                FM = fb.bone.matrix_local.to_3x3()
                fb.rotation_mode = "QUATERNION"
                fb.rotation_quaternion = (FM.inverted() @ Quaternion(ax.normalized(), math.radians(deg)).to_matrix() @ FM).to_quaternion()
    bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob in [o for o in bpy.data.objects if o.type == "MESH"]:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="arm")
        mod = ob.modifiers.new("arm", "ARMATURE")
        mod.object = arm
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def finger_curl(arm, s, side, amount, f):
    """Допълнително свиване на пръстите (юмрук при бягане)."""
    palm = Vector((-side, 0.0, 0.0))
    for fname in ("index", "middle", "ring", "pinky"):
        for k, deg in enumerate((45, 55, 35)):
            fb = arm.pose.bones["%s_%02d_%s" % (fname, k + 1, s)]
            fd = (fb.bone.tail_local - fb.bone.head_local).normalized()
            ax = fd.cross(palm)
            if ax.length > 1e-4:
                key_rot(arm, fb.name, Quaternion(ax.normalized(), math.radians(deg * amount)), f)


def curve(table, ph):
    """Плавна (Catmull-Rom) затворена крива през точки [(фаза 0..1, стойност)]."""
    n = len(table)
    ph %= 1.0
    i = 0
    while i < n - 1 and table[i + 1][0] <= ph:
        i += 1
    t0, v1 = table[i]
    t1, v2 = table[(i + 1) % n]
    if t1 <= t0:
        t1 += 1.0
    v0 = table[(i - 1) % n][1]
    v3 = table[(i + 2) % n][1]
    u = (ph - t0) / (t1 - t0) if t1 > t0 else 0.0
    return 0.5 * ((2 * v1) + (-v0 + v2) * u + (2 * v0 - 5 * v1 + 4 * v2 - v3) * u * u + (-v0 + 3 * v1 - 3 * v2 + v3) * u ** 3)


# ъгли в градуси; фаза 0 = петата на крака стъпва
WALK = dict(
    T=1.12,
    hip=[(0.0, 28), (0.12, 22), (0.3, 6), (0.5, -9), (0.6, -4), (0.72, 14), (0.86, 30), (0.95, 30)],
    knee=[(0.0, 4), (0.13, 16), (0.3, 7), (0.42, 5), (0.6, 36), (0.72, 60), (0.84, 38), (0.94, 6)],
    ankle=[(0.0, 0), (0.07, -6), (0.25, 6), (0.45, 11), (0.55, 0), (0.64, -17), (0.75, -4), (0.9, 2)],
    toe=[(0.0, 0), (0.4, 0), (0.55, 22), (0.65, 12), (0.75, 0)],
    lean=3.0, arm_k=0.8, arm_off=-3.0, elbow=(12.0, 0.7), fist=0.0, add=1.5, cross=2.0, thorax=0.7, yaw_k=0.14, roll=3.5, sway=0.022, flight=0.0,
    head=-2.0)
RUN = dict(
    T=0.70,
    hip=[(0.0, 26), (0.12, 14), (0.3, -10), (0.4, -15), (0.55, 8), (0.7, 38), (0.82, 46), (0.93, 34)],
    knee=[(0.0, 26), (0.12, 44), (0.3, 24), (0.4, 32), (0.55, 98), (0.68, 118), (0.82, 72), (0.94, 32)],
    ankle=[(0.0, 4), (0.12, 16), (0.3, -12), (0.4, -26), (0.55, -10), (0.75, 4), (0.9, 6)],
    toe=[(0.0, 0), (0.25, 10), (0.38, 26), (0.5, 0)],
    lean=11.0, arm_k=0.6, arm_off=-12.0, elbow=(90.0, 0.25), fist=1.0, add=4.0, cross=10.0, thorax=1.4, yaw_k=0.18, roll=4.5, sway=0.015, flight=0.05,
    head=-7.0)


def leg_geom(arm):
    def L(n):
        b = arm.data.bones[n]
        return (b.tail_local - b.head_local).length
    foot = arm.data.bones["foot_l"]
    ball = arm.data.bones["ball_l"]
    a0 = foot.head_local.z                           # височина на глезена в покой
    to_ball = abs(ball.head_local.y - foot.head_local.y)
    return L("thigh_l"), (arm.data.bones["foot_l"].head_local - arm.data.bones["calf_l"].head_local).length, a0, to_ball


def gait(arm, name, P):
    X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
    Lt, Ls, a0, lb = leg_geom(arm)
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    n = int(round(P["T"] * FPS))
    ankle_x = []
    for fi in range(n + 1):
        ph = fi / n
        f = fi + 1
        legs = {}
        for s, off in (("r", 0.0), ("l", 0.5)):
            p = (ph + off) % 1.0
            H = curve(P["hip"], p)
            K = max(0.0, curve(P["knee"], p))
            A = curve(P["ankle"], p)
            legs[s] = (H, K, A, curve(P["toe"], p))
        # въртене и накланяне на таза
        yaw = P["yaw_k"] * (legs["r"][0] - legs["l"][0])          # десният крак напред -> дясната страна напред
        roll = P["roll"] * math.sin(2 * math.pi * ph)            # таза пада към крака във въздуха
        # височина: стъпалото на опорния крак – на земята
        need = []
        for s in ("r", "l"):
            H, K, A, _ = legs[s]
            ts = math.radians(H - K)                              # наклон на подбедрицата
            pitch = -(H - K) - A                                  # наклон на стъпалото (+ = пръстите надолу)
            pr = math.radians(pitch)
            ah = a0 * math.cos(pr) + (lb * math.sin(pr) if pitch > 0 else 0.05 * math.sin(-pr))
            need.append(Lt * math.cos(math.radians(H)) + Ls * math.cos(ts) + ah)
            if s == "r":
                ankle_x.append(Lt * math.sin(math.radians(H)) + Ls * math.sin(ts))
        rest = Lt + Ls + a0
        lift = P["flight"] * max(0.0, math.sin(2 * math.pi * ((ph * 2) % 1.0 - 0.15))) if P["flight"] else 0.0
        dz = max(need) - rest + lift
        sway = P["sway"] * math.cos(2 * math.pi * (ph - 0.25))   # тежестта – над опорния крак
        key_loc(arm, "pelvis", (-sway, 0.0, dz), f)
        key_rot(arm, "pelvis", _q(Z, yaw) @ _q(Y, roll), f)
        for s, side in (("r", -1), ("l", 1)):
            H, K, A, T = legs[s]
            # бедрото компенсира наклона на таза, за да остане кракът изправен
            # бедрото компенсира наклона на таза; при бягане стъпалата падат почти на една линия
            key_rot(arm, "thigh_" + s, _q(Y, -roll + side * P["add"]) @ _q(X, -H), f)
            key_rot(arm, "calf_" + s, _q(X, K), f)
            key_rot(arm, "foot_" + s, _q(Y, -side * P["add"]) @ _q(X, -A), f)
            key_rot(arm, "ball_" + s, _q(X, -T), f)
            # ръцете: обратно на крака от същата страна
            S = -P["arm_k"] * (H - 10.0) + P["arm_off"]
            E = P["elbow"][0] + P["elbow"][1] * max(0.0, S)
            # ръката напред леко към средата на тялото
            inward = P["cross"] * max(0.0, S) / 20.0
            key_rot(arm, "upperarm_" + s, _q(Z, -side * inward) @ _q(X, -S) @ _q(Y, -side * 3.0), f)
            key_rot(arm, "lowerarm_" + s, _q(X, -E), f)
            key_rot(arm, "hand_" + s, _q(X, -4.0), f)
            if P["fist"] > 0.0:
                finger_curl(arm, s, side, P["fist"], f)
        # гърбът се завърта обратно на таза, главата гледа напред
        key_rot(arm, "spine_01", _q(Z, -0.8 * yaw * P["thorax"]) @ _q(Y, -0.6 * roll) @ _q(X, P["lean"] * 0.5), f)
        key_rot(arm, "spine_02", _q(X, P["lean"] * 0.3), f)
        key_rot(arm, "spine_03", _q(Z, -0.7 * yaw * P["thorax"]) @ _q(X, P["lean"] * 0.2 + 1.0 * math.cos(4 * math.pi * ph)), f)
        key_rot(arm, "neck_01", _q(Z, 0.3 * yaw + 0.5 * yaw * (P["thorax"] - 1.0)), f)
        key_rot(arm, "head", _q(Z, 0.2 * yaw + 0.5 * yaw * (P["thorax"] - 1.0)) @ _q(Y, 0.4 * roll) @ _q(X, P["head"] - 0.5 * math.cos(4 * math.pi * ph)), f)
    act.use_fake_user = True
    trk = arm.animation_data.nla_tracks.new()
    trk.name = name
    trk.strips.new(name, 1, act)
    arm.animation_data.action = None
    # естествена скорост: колко назад минава стъпалото на опорния крак за една стъпка
    i0, i1 = 0, int(0.5 * n)
    v = (ankle_x[i0] - ankle_x[i1]) / (0.5 * P["T"])
    print("АНИМАЦИЯ %s: цикъл %.2f с, скорост %.2f м/с" % (name, P["T"], v))
    return v


def idle_anim(arm):
    X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
    act = bpy.data.actions.new("idle")
    arm.animation_data.action = act
    n = 4 * FPS
    for fi in range(0, n + 1, 2):
        ph = fi / n
        f = fi + 1
        br = math.sin(2 * math.pi * ph * 2)               # дишане (2 вдишвания)
        w = math.sin(2 * math.pi * ph)                    # бавно пренасяне на тежестта
        key_loc(arm, "pelvis", (0.012 * w, 0.0, -0.004 - 0.003 * abs(w)), f)
        key_rot(arm, "pelvis", _q(Y, 1.2 * w), f)
        for s, side in (("r", -1), ("l", 1)):
            bend = 4.0 + 3.0 * max(0.0, side * w)          # кракът без тежест е леко свит
            key_rot(arm, "thigh_" + s, _q(Y, -1.2 * w) @ _q(X, -bend * 0.5), f)
            key_rot(arm, "calf_" + s, _q(X, bend), f)
            key_rot(arm, "foot_" + s, _q(X, -bend * 0.5), f)
            key_rot(arm, "upperarm_" + s, _q(X, 1.5 * br - 2.0) @ _q(Y, -side * 2.0), f)
            key_rot(arm, "lowerarm_" + s, _q(X, -8.0 - 1.0 * br), f)
        key_rot(arm, "spine_01", _q(Y, -0.8 * w), f)
        key_rot(arm, "spine_03", _q(X, 0.8 * br), f)
        key_rot(arm, "head", _q(Z, 7.0 * math.sin(2 * math.pi * ph * 0.5 + 0.6)) @ _q(X, -1.5), f)
    act.use_fake_user = True
    trk = arm.animation_data.nla_tracks.new()
    trk.name = "idle"
    trk.strips.new("idle", 1, act)
    arm.animation_data.action = None


# ------------------------------------------------------------ запис на движение (motion capture)
# CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu) – ASF (скелет) + AMC (движение).
# Пренасяме го върху нашия скелет по посоките на костите, вземаме един цял цикъл (две крачки),
# махаме движението напред (анимацията е на място) и съединяваме края с началото.
MOCAP = os.environ.get("CS_MOCAP", "")


def _rot_xyz(rx, ry, rz):
    """Ойлер XYZ (статични оси, както в ASF/AMC): Rz · Ry · Rx."""
    return (Matrix.Rotation(math.radians(rz), 3, "Z") @ Matrix.Rotation(math.radians(ry), 3, "Y")
            @ Matrix.Rotation(math.radians(rx), 3, "X"))


def load_asf(path):
    bones = {}
    hier = {}
    lines = open(path).read().split("\n")
    i = 0
    mode = None
    cur = None
    while i < len(lines):
        t = lines[i].split()
        i += 1
        if not t:
            continue
        if t[0] == ":bonedata":
            mode = "bones"
            continue
        if t[0] == ":hierarchy":
            mode = "hier"
            continue
        if mode == "bones":
            if t[0] == "begin":
                cur = {"dof": [], "axis": (0, 0, 0)}
            elif t[0] == "end":
                bones[cur["name"]] = cur
            elif t[0] == "name":
                cur["name"] = t[1]
            elif t[0] == "direction":
                cur["dir"] = Vector([float(v) for v in t[1:4]])
            elif t[0] == "length":
                cur["len"] = float(t[1])
            elif t[0] == "axis":
                cur["axis"] = tuple(float(v) for v in t[1:4])
            elif t[0] == "dof":
                cur["dof"] = t[1:]
        elif mode == "hier":
            if t[0] in ("begin", "end"):
                continue
            hier[t[0]] = t[1:]
    return bones, hier


def load_amc(path):
    frames = []
    cur = None
    for line in open(path):
        t = line.split()
        if not t or t[0].startswith("#") or t[0].startswith(":"):
            continue
        if len(t) == 1 and t[0].isdigit():
            cur = {}
            frames.append(cur)
        elif cur is not None:
            cur[t[0]] = [float(v) for v in t[1:]]
    return frames


def mocap_positions(bones, hier, fr):
    """Позициите на краищата на костите (в метри, Y нагоре) за един кадър."""
    pos = {}
    mat = {}
    r = fr["root"]
    pos["root"] = Vector(r[0:3]) * (0.0254 / 0.45)
    mat["root"] = _rot_xyz(r[3], r[4], r[5])
    order = ["root"]
    k = 0
    while k < len(order):
        par = order[k]
        k += 1
        for ch in hier.get(par, []):
            b = bones[ch]
            C = _rot_xyz(*b["axis"])
            rot = [0.0, 0.0, 0.0]
            for j, d in enumerate(b["dof"]):
                if ch in fr:
                    rot[{"rx": 0, "ry": 1, "rz": 2}[d]] = fr[ch][j]
            M = mat[par] @ C @ _rot_xyz(*rot) @ C.inverted()
            mat[ch] = M
            pos[ch] = pos[par] + M @ (b["dir"] * b["len"] * (0.0254 / 0.45))
            order.append(ch)
    return pos


# наша кост -> (начална точка, крайна точка) в записа
MOCAP_MAP = {
    "thigh_l": ("lhipjoint", "lfemur"), "calf_l": ("lfemur", "ltibia"), "foot_l": ("ltibia", "lfoot"), "ball_l": ("lfoot", "ltoes"),
    "thigh_r": ("rhipjoint", "rfemur"), "calf_r": ("rfemur", "rtibia"), "foot_r": ("rtibia", "rfoot"), "ball_r": ("rfoot", "rtoes"),
    "spine_01": ("root", "lowerback"), "spine_02": ("lowerback", "upperback"), "spine_03": ("upperback", "thorax"),
    "neck_01": ("lowerneck", "upperneck"), "head": ("upperneck", "head"),
    "upperarm_l": ("lclavicle", "lhumerus"), "lowerarm_l": ("lhumerus", "lradius"), "hand_l": ("lradius", "lhand"),
    "upperarm_r": ("rclavicle", "rhumerus"), "lowerarm_r": ("rhumerus", "rradius"), "hand_r": ("rradius", "rhand"),
}


def mocap_cycle(arm, name, asf, amc, start_frac=0.3, cross=0.0):
    """Един цикъл от записа като действие „name“. Връща естествената скорост (м/с)."""
    bones, hier = load_asf(asf)
    frames = load_amc(amc)
    P = [mocap_positions(bones, hier, f) for f in frames]
    # Y нагоре -> Z нагоре; посоката на движение -> -Y (напред за нашия персонаж)
    def conv(v):
        return Vector((v.x, -v.z, v.y))
    P = [{k: conv(v) for k, v in p.items()} for p in P]
    n_all = len(P)
    travel = P[-1]["root"] - P[0]["root"]
    travel.z = 0.0
    heading = travel.normalized()
    R = Vector((0, -1, 0)).rotation_difference(heading).to_matrix().inverted()
    P = [{k: R @ v for k, v in p.items()} for p in P]
    # цикъл: от един момент, когато десният глезен е най-напред, до следващия (след една лява крачка)
    fwd = [-(p["rtibia"].y - p["root"].y) for p in P]
    i0 = int(n_all * start_frac)
    peaks = [i for i in range(i0 + 1, n_all - 1) if fwd[i] >= fwd[i - 1] and fwd[i] > fwd[i + 1]]
    a, b = peaks[0], peaks[1]
    T = (b - a) / 120.0
    speed = (P[a]["root"] - P[b]["root"]).y / T
    # височина: нашият скелет е с друг ръст
    hip_m = sum(p["root"].z for p in P[a:b]) / (b - a)
    rest_hip = (arm.data.bones["thigh_l"].head_local.z + arm.data.bones["thigh_r"].head_local.z) / 2
    sc = rest_hip / hip_m
    n = int(round(T * FPS))
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    rest_dir = {bn: (arm.data.bones[bn].tail_local - arm.data.bones[bn].head_local).normalized() for bn in MOCAP_MAP}
    parent = {bn: arm.data.bones[bn].parent.name for bn in MOCAP_MAP}

    def sample(t):
        x = a + t * (b - a)
        i = min(int(x), n_all - 2)
        u = x - i
        return {k: P[i][k].lerp(P[i + 1][k], u) for k in P[i]}

    start = sample(0.0)
    end = sample(1.0)
    root_mean = sum((sample(i / n)["root"] for i in range(n)), Vector()) / n
    for fi in range(n + 1):
        u = fi / n
        p = sample(u)
        # затваряне на цикъла: разликата между края и началото се разпределя по кадрите
        p = {k: v + ((start[k] - start["root"]) - (end[k] - end["root"])) * u for k, v in p.items()}
        f = fi + 1
        G = {"pelvis": Quaternion()}
        # таз: ориентация по оста ляво-дясно на ханша
        lr = (p["lhipjoint"] - p["rhipjoint"])
        lr.z = 0.0
        yaw = Vector((1, 0, 0)).rotation_difference(lr.normalized()) if lr.length > 1e-4 else Quaternion()
        G["pelvis"] = yaw
        key_rot(arm, "pelvis", yaw, f)
        dz = (p["root"].z - root_mean.z) * sc
        dx = (p["root"].x - root_mean.x) * sc
        key_loc(arm, "pelvis", (dx, 0.0, dz), f)
        for bn in MOCAP_MAP:
            s_, e_ = MOCAP_MAP[bn]
            v = (p[e_] - p[s_])
            if v.length < 1e-5:
                continue
            want = v.normalized()
            side = 1.0 if bn.endswith("_l") else -1.0
            if bn.startswith("thigh"):
                want = (want + Vector((side * 0.01, 0, 0))).normalized()
            elif bn.startswith("upperarm"):
                want = (want + Vector((side * 0.32, 0, 0))).normalized()     # лактите – малко встрани от тялото
            elif bn.startswith("lowerarm"):
                want = (want + Vector((side * 0.22, 0, 0))).normalized()     # ръцете не се кръстосват пред корема
            Gp = G.get(parent[bn], G["pelvis"])
            cur = Gp @ rest_dir[bn]
            Gb = cur.rotation_difference(want) @ Gp
            G[bn] = Gb
            key_rot(arm, bn, Gp.inverted() @ Gb, f)
            if bn in ("hand_l", "hand_r"):
                finger_curl(arm, bn[-1], side, 0.9, f)
            if bn == "spine_03":
                G["clavicle_l"] = Gb
                G["clavicle_r"] = Gb
    # височината: най-ниското стъпало през цикъла – на земята
    bpy.context.view_layer.update()
    a0 = arm.data.bones["foot_l"].head_local.z
    low = 9.0
    for fi in range(n + 1):
        bpy.context.scene.frame_set(fi + 1)
        bpy.context.view_layer.update()
        for s_ in ("l", "r"):
            low = min(low, arm.pose.bones["foot_" + s_].head.z)
    shift = a0 - low
    pb = arm.pose.bones["pelvis"]
    M = pb.bone.matrix_local.to_3x3()
    for fi in range(n + 1):
        bpy.context.scene.frame_set(fi + 1)
        loc_w = M @ Vector(pb.location)
        pb.location = M.inverted() @ (loc_w + Vector((0, 0, shift)))
        pb.keyframe_insert("location", frame=fi + 1)
    act.use_fake_user = True
    trk = arm.animation_data.nla_tracks.new()
    trk.name = name
    trk.strips.new(name, 1, act)
    arm.animation_data.action = None
    print("ЗАПИС %s: цикъл %.2f с (%d кадъра), скорост %.2f м/с, мащаб %.2f" % (name, T, n, speed * sc, sc))
    return speed * sc


# ------------------------------------------------------------ каране на колело
# Геометрията на колелото (build_bike.py, Blender координати; напред е -Y):
BIKE_BB = Vector((0.0, 0.0, 0.30))       # ос на курбела
BIKE_CRANK = 0.17
BIKE_GRIP_Y, BIKE_GRIP_Z, BIKE_GRIP_X = -0.46, 1.02, 0.30
BIKE_HIP_Y = 0.22                         # таза над седалката (зад курбела)


def _ik2(root, target, l1, l2, pole):
    """Две кости (напр. бедро+подбедрица): къде е средната става, ако краят трябва да е в target."""
    d = target - root
    dist = min(d.length, l1 + l2 - 1e-4)
    u = d.normalized()
    ca = (l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist)
    a = math.acos(max(-1.0, min(1.0, ca)))
    w = (pole - u * pole.dot(u))
    w = w.normalized() if w.length > 1e-6 else Vector((0, -1, 0))
    return root + (u * math.cos(a) + w * math.sin(a)) * l1


def ride_anim(arm, n=30):
    """„ride“ – седнал на колелото, педалира (един оборот на курбела за n кадъра).
    Краката следват педалите (IK), ръцете държат кормилото, гърбът е наведен напред."""
    X = (1, 0, 0)
    bones = arm.data.bones
    def L(a, b):
        return (bones[b].head_local - bones[a].head_local).length
    Lt, Ls = L("thigh_l", "calf_l"), L("calf_l", "foot_l")
    Lu, Lf = L("upperarm_l", "lowerarm_l"), L("lowerarm_l", "hand_l")
    foot_len = L("foot_l", "ball_l")
    hip_rest = (bones["thigh_l"].head_local + bones["thigh_r"].head_local) / 2
    # височина на таза: на долния педал кракът е почти (но не съвсем) изпънат
    ank_low = BIKE_BB + Vector((0, 0.08, -BIKE_CRANK + 0.07))
    reach = 0.94 * (Lt + Ls)
    dy = BIKE_HIP_Y - ank_low.y
    hip_z = ank_low.z + math.sqrt(max(0.01, reach * reach - dy * dy))
    off = Vector((0, BIKE_HIP_Y, hip_z)) - hip_rest
    lean = 24.0
    spine_head = bones["spine_01"].head_local + off
    R_lean = Quaternion(Vector(X), math.radians(lean))
    rest_dir = {b.name: (b.tail_local - b.head_local).normalized() for b in bones}
    act = bpy.data.actions.new("ride")
    arm.animation_data.action = act
    for fi in range(n + 1):
        th = 2 * math.pi * fi / n
        f = fi + 1
        key_loc(arm, "pelvis", tuple(off), f)
        key_rot(arm, "pelvis", Quaternion(), f)
        G = {"pelvis": Quaternion()}
        for s, side, ph in (("l", 1.0, 0.0), ("r", -1.0, math.pi)):
            a = th + ph
            pedal = BIKE_BB + Vector((side * 0.1, BIKE_CRANK * math.sin(a), -BIKE_CRANK * math.cos(a)))
            ankle = pedal + Vector((0, 0.09, 0.07))
            hip = bones["thigh_" + s].head_local + off
            ankle.x = hip.x
            knee = _ik2(hip, ankle, Lt, Ls, Vector((0, -1, 0.15)))
            toe_down = math.radians(12 + 14 * math.sin(a))
            ball = ankle + Vector((0, -math.cos(toe_down), -math.sin(toe_down))) * foot_len
            for bn, p0, p1 in (("thigh_" + s, hip, knee), ("calf_" + s, knee, ankle), ("foot_" + s, ankle, ball)):
                par = bones[bn].parent.name
                Gp = G.get(par, Quaternion())
                Gb = (Gp @ rest_dir[bn]).rotation_difference((p1 - p0).normalized()) @ Gp
                G[bn] = Gb
                key_rot(arm, bn, Gp.inverted() @ Gb, f)
        # гръб: наведен напред, главата гледа напред
        breath = 1.2 * math.sin(th * 2)
        key_rot(arm, "spine_01", Quaternion(Vector(X), math.radians(lean + breath * 0.3)), f)
        key_rot(arm, "spine_02", Quaternion(), f)
        key_rot(arm, "spine_03", Quaternion(), f)
        key_rot(arm, "neck_01", Quaternion(Vector(X), math.radians(-lean * 0.45)), f)
        key_rot(arm, "head", Quaternion(Vector(X), math.radians(-lean * 0.4)), f)
        Gs = R_lean
        for b_ in ("spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"):
            G[b_] = Gs
        # ръце към дръжките на кормилото (IK, лактите леко навън и надолу)
        for s, side in (("l", 1.0), ("r", -1.0)):
            sh = spine_head + Gs @ (bones["upperarm_" + s].head_local + off - spine_head)
            grip = Vector((side * BIKE_GRIP_X, BIKE_GRIP_Y, BIKE_GRIP_Z))
            wrist = grip + Vector((0, 0.07, 0.02))
            elbow = _ik2(sh, wrist, Lu, Lf, Vector((side * 0.8, 0.3, -1.0)))
            hand_end = grip + Vector((0, -0.04, -0.03))
            for bn, p0, p1 in (("upperarm_" + s, sh, elbow), ("lowerarm_" + s, elbow, wrist), ("hand_" + s, wrist, hand_end)):
                par = bones[bn].parent.name
                Gp = G.get(par, Gs)
                Gb = (Gp @ rest_dir[bn]).rotation_difference((p1 - p0).normalized()) @ Gp
                G[bn] = Gb
                key_rot(arm, bn, Gp.inverted() @ Gb, f)
            finger_curl(arm, s, side, 0.85, f)
    act.use_fake_user = True
    trk = arm.animation_data.nla_tracks.new()
    trk.name = "ride"
    trk.strips.new("ride", 1, act)
    arm.animation_data.action = None
    ride_stop_anim(arm, off, lean, Lt, Ls, Lu, Lf, foot_len, rest_dir)


STOP_TILT = 0.12      # колелото е наклонено към стъпилия крак (радиани, към +X = левия)


def ride_stop_anim(arm, off, lean, Lt, Ls, Lu, Lf, foot_len, rest_dir):
    """„ride_stop“ – спрял: седи, държи кормилото, десният крак на педала, левият – на земята.
    Колелото в играта е наклонено със STOP_TILT към левия крак – позата е сметната така."""
    X = (1, 0, 0)
    bones = arm.data.bones
    tilt = Matrix.Rotation(STOP_TILT, 3, "Y")      # от колелото към света
    inv = tilt.inverted()
    act = bpy.data.actions.new("ride_stop")
    arm.animation_data.action = act
    for f in (1, 31):
        key_loc(arm, "pelvis", tuple(off + Vector((0.03, 0, -0.02))), f)
        key_rot(arm, "pelvis", Quaternion(), f)
        G = {"pelvis": Quaternion()}
        # десен крак – на педала отпред-горе (готов за тръгване)
        a = math.radians(-60)
        pedal = BIKE_BB + Vector((-0.1, BIKE_CRANK * math.sin(a), -BIKE_CRANK * math.cos(a)))
        legs = {"r": pedal + Vector((0, 0.09, 0.07))}
        # ляв крак – на земята до колелото (в координатите на наклоненото колело)
        legs["l"] = inv @ Vector((0.34, -0.08, 0.08))
        for s in ("l", "r"):
            hip = bones["thigh_" + s].head_local + off + Vector((0.03, 0, -0.02))
            ankle = legs[s]
            knee = _ik2(hip, ankle, Lt, Ls, Vector((0.15 if s == "l" else 0.0, -1, 0.1)))
            flat = inv @ Vector((0, -1, 0)) if s == "l" else Vector((0, -math.cos(0.3), -math.sin(0.3)))
            ball = ankle + flat.normalized() * foot_len
            for bn, p0, p1 in (("thigh_" + s, hip, knee), ("calf_" + s, knee, ankle), ("foot_" + s, ankle, ball)):
                Gp = G.get(bones[bn].parent.name, Quaternion())
                Gb = (Gp @ rest_dir[bn]).rotation_difference((p1 - p0).normalized()) @ Gp
                G[bn] = Gb
                key_rot(arm, bn, Gp.inverted() @ Gb, f)
        lean_s = lean * 0.7
        R_lean = Quaternion(Vector(X), math.radians(lean_s))
        key_rot(arm, "spine_01", R_lean, f)
        key_rot(arm, "spine_02", Quaternion(), f)
        key_rot(arm, "spine_03", Quaternion(), f)
        key_rot(arm, "neck_01", Quaternion(Vector(X), math.radians(-lean_s * 0.45)), f)
        key_rot(arm, "head", Quaternion(Vector((0, 0, 1)), math.radians(8)) @ Quaternion(Vector(X), math.radians(-lean_s * 0.4)), f)
        spine_head = bones["spine_01"].head_local + off + Vector((0.03, 0, -0.02))
        for b_ in ("spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"):
            G[b_] = R_lean
        for s, side in (("l", 1.0), ("r", -1.0)):
            sh = spine_head + R_lean @ (bones["upperarm_" + s].head_local + off + Vector((0.03, 0, -0.02)) - spine_head)
            grip = Vector((side * BIKE_GRIP_X, BIKE_GRIP_Y, BIKE_GRIP_Z))
            wrist = grip + Vector((0, 0.07, 0.02))
            elbow = _ik2(sh, wrist, Lu, Lf, Vector((side * 0.8, 0.3, -1.0)))
            hand_end = grip + Vector((0, -0.04, -0.03))
            for bn, p0, p1 in (("upperarm_" + s, sh, elbow), ("lowerarm_" + s, elbow, wrist), ("hand_" + s, wrist, hand_end)):
                Gp = G.get(bones[bn].parent.name, R_lean)
                Gb = (Gp @ rest_dir[bn]).rotation_difference((p1 - p0).normalized()) @ Gp
                G[bn] = Gb
                key_rot(arm, bn, Gp.inverted() @ Gb, f)
            finger_curl(arm, s, side, 0.85, f)
    act.use_fake_user = True
    trk = arm.animation_data.nla_tracks.new()
    trk.name = "ride_stop"
    trk.strips.new("ride_stop", 1, act)
    arm.animation_data.action = None


def make_anims(arm):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    arm.animation_data_create()
    speeds = {}
    if MOCAP and os.path.exists(os.path.join(MOCAP, "35.asf")):
        speeds["walk"] = gait(arm, "walk", WALK)
        speeds["run"] = mocap_cycle(arm, "run", os.path.join(MOCAP, "35.asf"), os.path.join(MOCAP, "35_17.amc"))
    else:
        speeds = {"walk": gait(arm, "walk", WALK), "run": gait(arm, "run", RUN)}
    idle_anim(arm)
    bpy.ops.object.mode_set(mode="OBJECT")
    return speeds



# ------------------------------------------------------------ хората

PEOPLE = [
    dict(name="man_casual", gender=1.0, age=0.55, muscle=0.55, weight=0.5, skin="young_caucasian_male",
         assets=[("clothes", "male_casualsuit01"), ("clothes", "shoes02"), ("hair", "short02"), ("eyebrows", "eyebrow001"),
                 ("eyelashes", "eyelashes01")], hair_tint=(0.35, 0.25, 0.18), eyes="brown"),
    dict(name="man_suit", gender=1.0, age=0.7, muscle=0.5, weight=0.6, skin="middleage_caucasian_male",
         assets=[("clothes", "male_elegantsuit01"), ("clothes", "shoes01"), ("hair", "short04"), ("eyebrows", "eyebrow002"),
                 ("eyelashes", "eyelashes02")], hair_tint=(0.25, 0.22, 0.2), eyes="blue"),
    dict(name="man_worker", gender=1.0, age=0.6, muscle=0.7, weight=0.65, skin="young_caucasian_male2",
         assets=[("clothes", "male_worksuit01"), ("clothes", "shoes03"), ("hair", "short01"), ("eyebrows", "eyebrow003"),
                 ("eyelashes", "eyelashes01")], hair_tint=(0.18, 0.14, 0.12), eyes="brown"),
    dict(name="man_old", gender=1.0, age=0.95, muscle=0.4, weight=0.6, skin="old_caucasian_male",
         assets=[("clothes", "male_casualsuit05"), ("clothes", "shoes01"), ("hair", "short03"), ("eyebrows", "eyebrow004"),
                 ("eyelashes", "eyelashes02")], hair_tint=(0.75, 0.74, 0.72), eyes="bluegreen"),
    dict(name="man_young", gender=1.0, age=0.45, muscle=0.5, weight=0.4, skin="young_caucasian_male",
         assets=[("clothes", "male_casualsuit06"), ("clothes", "shoes05"), ("hair", "short04"), ("eyebrows", "eyebrow001"),
                 ("eyelashes", "eyelashes01")], hair_tint=(0.55, 0.42, 0.25), eyes="blue"),
    dict(name="man_stripes", gender=1.0, age=0.62, muscle=0.5, weight=0.55, skin="middleage_caucasian_male",
         assets=[("clothes", "male_casualsuit03"), ("clothes", "shoes02"), ("hair", "short01"), ("eyebrows", "eyebrow002"),
                 ("eyelashes", "eyelashes01")], hair_tint=(0.3, 0.24, 0.2), eyes="brown"),
    dict(name="woman_casual", gender=0.0, age=0.5, muscle=0.45, weight=0.45, skin="young_caucasian_female",
         assets=[("clothes", "female_casualsuit01"), ("clothes", "shoes04"), ("hair", "ponytail01"), ("eyebrows", "eyebrow010"),
                 ("eyelashes", "eyelashes03")], hair_tint=(0.4, 0.27, 0.16), eyes="brown"),
    dict(name="woman_suit", gender=0.0, age=0.65, muscle=0.45, weight=0.5, skin="middleage_caucasian_female",
         assets=[("clothes", "female_elegantsuit01"), ("clothes", "shoes06"), ("hair", "bob02"), ("eyebrows", "eyebrow011"),
                 ("eyelashes", "eyelashes04")], hair_tint=(0.2, 0.15, 0.12), eyes="blue"),
    dict(name="woman_sport", gender=0.0, age=0.45, muscle=0.6, weight=0.4, skin="young_caucasian_female2",
         assets=[("clothes", "female_sportsuit01"), ("clothes", "shoes05"), ("hair", "long01"), ("eyebrows", "eyebrow012"),
                 ("eyelashes", "eyelashes03")], hair_tint=(0.75, 0.6, 0.38), eyes="bluegreen"),
    dict(name="woman_young", gender=0.0, age=0.48, muscle=0.45, weight=0.5, skin="young_caucasian_female",
         assets=[("clothes", "female_casualsuit02"), ("clothes", "shoes04"), ("hair", "bob01"), ("eyebrows", "eyebrow010"),
                 ("eyelashes", "eyelashes03")], hair_tint=(0.12, 0.09, 0.08), eyes="brown"),
]

only = ARGS[3].split(",") if len(ARGS) > 3 else None
for person in PEOPLE:
    if only and person["name"] not in only:
        continue
    build_person(person)
print("ГОТОВО")
