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
    animate(arm)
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


def animate(arm):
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
