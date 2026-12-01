"""CARGO STATE – модулни персонажи на играчите (мъж и жена), от данните на MakeHuman (CC0).

    blender --background --python build_characters.py -- <mpfb/data> <system assets> <models/characters> <assets/people>

За всеки пол – един файл character_<пол>.glb със:
  * скелет (53 кости) и анимации idle / walk / run
  * тялото на парчета (Body_0, Body_1, …) – парчетата под избраните дрехи се скриват в играта
  * всички облекла (Outfit_<id>), коси (Hair_<id>), вежди, мигли, очи – показва се избраното
  * форми на тялото като blend shapes на тялото и облеклата: „heavy“ (пълен), „thin“ (слаб)
    и „muscle“ (мускулест); височината – с мащаба на скелета
Кожите и цветовете на очите са отделни текстури в <assets/people>/skins и /eyes (сменят се в играта).
Описание на всичко – characters.json.
"""
import os, sys, json
_here = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(_here, "build_people.py"), encoding="utf-8").read()
exec(_src.split("# ------------------------------------------------------------ хората")[0])

CHAR_OUT = ARGS[2]
ASSET_OUT = ARGS[3] if len(ARGS) > 3 else os.path.join(CHAR_OUT, "assets")
os.makedirs(CHAR_OUT, exist_ok=True)
os.makedirs(os.path.join(ASSET_OUT, "skins"), exist_ok=True)
os.makedirs(os.path.join(ASSET_OUT, "eyes"), exist_ok=True)

GENDERS = {
    "male": dict(gender=1.0, brows="eyebrow001", lashes="eyelashes01",
                 outfits=[("shirt", "Риза и дънки", ["male_casualsuit01", "shoes02"]),
                          ("stripes", "Раирана риза", ["male_casualsuit03", "shoes02"]),
                          ("jacket", "Яке", ["male_casualsuit05", "shoes01"]),
                          ("tee", "Тениска", ["male_casualsuit06", "shoes05"]),
                          ("suit", "Костюм", ["male_elegantsuit01", "shoes01"]),
                          ("work", "Работен гащеризон", ["male_worksuit01", "shoes03"])],
                 hairs=["short02", "short01", "short03", "short04", "afro01"],
                 skins=["young_caucasian_male", "young_caucasian_male2", "middleage_caucasian_male", "old_caucasian_male",
                        "young_asian_male", "young_african_male", "middleage_african_male"]),
    "female": dict(gender=0.0, brows="eyebrow010", lashes="eyelashes03",
                   outfits=[("tee", "Тениска и дънки", ["female_casualsuit01", "shoes04"]),
                            ("shorts", "Тениска и шорти", ["female_casualsuit02", "shoes04"]),
                            ("blouse", "Блуза и пола", ["female_elegantsuit01", "shoes06"]),
                            ("sport", "Спортен екип", ["female_sportsuit01", "shoes05"])],
                   hairs=["ponytail01", "bob01", "bob02", "long01", "braid01", "afro01"],
                   skins=["young_caucasian_female", "young_caucasian_female2", "middleage_caucasian_female", "old_caucasian_female",
                          "young_asian_female", "young_african_female", "middleage_african_female"]),
}
EYES = ["brown", "brownlight", "blue", "lightblue", "bluegreen", "green", "grey"]

def multi_object(name, verts, faces, uvs, face_mat, mats, wfn, arm):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    layer = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for k, li in enumerate(poly.loop_indices):
            layer.data[li].uv = uvs[poly.index][k]
    for m in mats:
        me.materials.append(m)
    for poly in me.polygons:
        poly.material_index = face_mat[poly.index]
        poly.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    groups = {}
    for vi in range(len(verts)):
        for bone, w in wfn(vi):
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            groups[bone].add([vi], w, "ADD")
    ob.parent = arm
    mod = ob.modifiers.new("arm", "ARMATURE")
    mod.object = arm
    return ob


def clo_weights(info):
    def f(vi):
        acc = {}
        idx, w, _ = info["refs"][vi]
        for i, wi in zip(idx, w):
            for bone, bw in VW.get(i, []):
                acc[bone] = acc.get(bone, 0.0) + bw * wi
        return list(acc.items())
    return f


def save_texture(src, dst, size):
    img = bpy.data.images.load(src)
    if max(img.size) > size:
        img.scale(size, size)
    img.filepath_raw = dst
    img.file_format = "JPEG"
    img.save()
    bpy.data.images.remove(img)


def run_anim(arm):
    """Бягане: 0.72 с цикъл, по-големи движения, наклон напред."""
    X, Z = (1, 0, 0), (0, 0, 1)
    run = bpy.data.actions.new("run")
    arm.animation_data.action = run
    n = int(0.72 * FPS)
    for fi in range(n + 1):
        ph = fi / n
        f = fi + 1
        for s, off in (("l", 0.0), ("r", 0.5)):
            p = (ph + off) % 1.0
            sw = math.sin(2 * math.pi * p)
            thigh = -40.0 * sw - 8.0
            knee = 18.0 + 85.0 * max(0.0, math.cos(2 * math.pi * (p - 0.06))) ** 2
            foot = -0.5 * (thigh + knee) + 10.0
            rot_bone(arm, "thigh_" + s, X, thigh, f)
            rot_bone(arm, "calf_" + s, X, knee, f)
            rot_bone(arm, "foot_" + s, X, foot, f)
            rot_bone(arm, "upperarm_" + s, X, 32.0 * sw - 4.0, f)
            rot_bone(arm, "lowerarm_" + s, X, -42.0 - 8.0 * max(0.0, sw), f)   # в покой лакътят вече е свит ~45°
        bob = math.cos(4 * math.pi * ph)
        rot_bone(arm, "spine_01", X, -9.0, f)
        rot_bone(arm, "pelvis", Z, 7.0 * math.sin(2 * math.pi * ph), f)
        rot_bone(arm, "spine_03", Z, -6.0 * math.sin(2 * math.pi * ph), f)
        pb = arm.pose.bones["pelvis"]
        M = pb.bone.matrix_local.to_3x3()
        pb.location = M.inverted() @ Vector((0, 0, 0.04 * bob - 0.05))
        pb.keyframe_insert("location", frame=f)
    run.use_fake_user = True
    trk = arm.animation_data.nla_tracks.new()
    trk.name = "run"
    trk.strips.new("run", 1, run)
    arm.animation_data.action = None


def build_gender(gname, spec):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    g = spec["gender"]
    variants = {"base": shaped(g, 0.5, 0.5, 0.5), "heavy": shaped(g, 0.5, 0.5, 1.0), "thin": shaped(g, 0.5, 0.5, 0.0), "muscle": shaped(g, 0.5, 1.0, 0.5)}
    body_idx = set(i for gr, f in BASE_F if gr == "body" for i, _ in f)
    miny = min(variants["base"][i][1] for i in body_idx)
    for V in variants.values():
        for v in V:
            v[1] -= miny
    V = variants["base"]

    # ---- скелет
    arm_data = bpy.data.armatures.new("Skeleton")
    arm = bpy.data.objects.new("Skeleton", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    ebs = {}
    for name, b in RIG.items():
        eb = arm_data.edit_bones.new(name)
        for key, attr in (("head", "head"), ("tail", "tail")):
            spec_ = b[key]
            c = group_center(V, spec_["cube_name"]) if spec_.get("strategy") == "CUBE" else None
            pos = to_bl(c) if c is not None else Vector(spec_.get("default_position", [0, 0, 0])) + Vector((0, 0, -miny * SC))
            setattr(eb, attr, pos)
        if (eb.tail - eb.head).length < 1e-3:
            eb.tail = eb.head + Vector((0, 0, 0.05))
        eb.roll = b.get("roll", 0.0)
        ebs[name] = eb
    for name, b in RIG.items():
        if b.get("parent"):
            ebs[name].parent = ebs[b["parent"]]
            ebs[name].use_connect = b.get("use_connect", False)
    bpy.ops.object.mode_set(mode="OBJECT")

    shaped_objs = []          # [(база, {вариант: обект})] – за формите на тялото

    # ---- кои върхове на тялото покрива всяко облекло
    covers = {}
    for oid, label, parts in spec["outfits"]:
        dl = set()
        for folder in parts:
            d = os.path.join(SYSA, "clothes", folder)
            dl |= load_mhclo(os.path.join(d, [f for f in os.listdir(d) if f.endswith(".mhclo")][0]))["delete"]
        covers[oid] = dl

    # ---- тялото на парчета: стените се групират по това кои облекла ги покриват –
    #      в играта се скриват парчетата, покрити от избраното облекло
    skin_dir = os.path.join(SYSA, "skins", spec["skins"][0])
    skin_mat = make_material("Skin", skin_dir, [f for f in os.listdir(skin_dir) if f.endswith(".mhmat")][0], rough=0.55)
    by_sig = {}
    for gr, f in BASE_F:
        if gr != "body":
            continue
        sig = tuple(sorted(o for o, dl in covers.items() if any(i in dl for i, _ in f)))
        by_sig.setdefault(sig, []).append(f)
    chunk_hidden_by = {}
    for k, (sig, flist) in enumerate(sorted(by_sig.items())):
        used = {}
        order = []
        faces, uvs = [], []
        for f in flist:
            poly = []
            for i, _ in f:
                if i not in used:
                    used[i] = len(order)
                    order.append(i)
                poly.append(used[i])
            faces.append(poly)
            uvs.append([BASE_VT[t] if t >= 0 else (0, 0) for _, t in f])
        cname = "Body_%d" % k
        chunk_hidden_by[cname] = sig
        objs = {}
        for vn, VV in variants.items():
            objs[vn] = multi_object(cname if vn == "base" else "%s_%s" % (cname, vn), [to_bl(VV[i]) for i in order],
                                    faces, uvs, [0] * len(faces), [skin_mat], lambda vi, order=order: VW.get(order[vi], []), arm)
        shaped_objs.append(objs)

    # ---- облекла (дрехи + обувки в един обект)
    outfit_info = []
    for oid, label, parts in spec["outfits"]:
        verts = {vn: [] for vn in variants}
        faces, uvs, fmat, mats, refs = [], [], [], [], []
        deleted = set()
        for folder in parts:
            d = os.path.join(SYSA, "clothes", folder)
            info = load_mhclo(os.path.join(d, [f for f in os.listdir(d) if f.endswith(".mhclo")][0]))
            deleted |= info["delete"]
            vs, vts, fs = load_obj(os.path.join(d, info["obj"]))
            base_n = len(verts["base"])
            for vn, VV in variants.items():
                verts[vn] += [to_bl(v) for v in fit(info, VV)]
            mats.append(make_material("Cloth_" + folder, d, info.get("mat"), rough=0.7))
            for _, f in fs:
                faces.append([base_n + i for i, _ in f])
                uvs.append([vts[t] if 0 <= t < len(vts) else (0, 0) for _, t in f])
                fmat.append(len(mats) - 1)
            refs += info["refs"]
        wfn = clo_weights({"refs": refs})
        objs = {}
        for vn in variants:
            objs[vn] = multi_object("Outfit_" + oid if vn == "base" else "Outfit_%s_%s" % (oid, vn), verts[vn], faces, uvs, fmat, mats, wfn, arm)
        shaped_objs.append(objs)
        hide = sorted(cn for cn, sig in chunk_hidden_by.items() if oid in sig)
        outfit_info.append({"id": oid, "label": label, "hide": hide})

    # ---- коси, вежди, мигли, очи (без форми)
    def simple(kind, folder, name, alpha):
        d = os.path.join(SYSA, kind, folder)
        info = load_mhclo(os.path.join(d, [f for f in os.listdir(d) if f.endswith(".mhclo")][0]))
        vs, vts, fs = load_obj(os.path.join(d, info["obj"]))
        mat = make_material(name, d, info.get("mat"), alpha=alpha, rough=0.7)
        return multi_object(name, [to_bl(v) for v in fit(info, V)], [[i for i, _ in f] for _, f in fs],
                            [[vts[t] if 0 <= t < len(vts) else (0, 0) for _, t in f] for _, f in fs], [0] * len(fs), [mat],
                            clo_weights(info), arm)
    for h in spec["hairs"]:
        simple("hair", h, "Hair_" + h, True)
    simple("eyebrows", spec["brows"], "Eyebrows", True)
    simple("eyelashes", spec["lashes"], "Eyelashes", True)
    eyes_dir = os.path.join(SYSA, "eyes", "low-poly")
    info = load_mhclo(os.path.join(eyes_dir, [f for f in os.listdir(eyes_dir) if f.endswith(".mhclo")][0]))
    vs, vts, fs = load_obj(os.path.join(eyes_dir, info["obj"]))
    eye_mat = make_material("Eyes", os.path.join(SYSA, "eyes", "materials"), "brown.mhmat", rough=0.1)
    multi_object("Eyes", [to_bl(v) for v in fit(info, V)], [[i for i, _ in f] for _, f in fs],
                 [[vts[t] if 0 <= t < len(vts) else (0, 0) for _, t in f] for _, f in fs], [0] * len(fs), [eye_mat],
                 clo_weights(info), arm)

    # ---- ръцете надолу (за всички, вкл. вариантите), после формите като shape keys
    arms_down_rest(arm)
    for objs in shaped_objs:
        base = objs["base"]
        for vn in ("heavy", "thin", "muscle"):
            bpy.ops.object.select_all(action="DESELECT")
            objs[vn].select_set(True)
            base.select_set(True)
            bpy.context.view_layer.objects.active = base
            bpy.ops.object.join_shapes()
            base.data.shape_keys.key_blocks[-1].name = vn
            bpy.data.objects.remove(objs[vn], do_unlink=True)

    animate(arm)
    run_anim(arm)
    bpy.ops.object.select_all(action="SELECT")
    path = os.path.join(CHAR_OUT, "character_%s.glb" % gname)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                              export_yup=True, export_animations=True, export_skins=True, export_morph=True,
                              export_morph_normal=False, export_force_sampling=True, export_frame_range=False,
                              export_nla_strips=True)
    tri = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print("персонаж: %s  %d стени" % (gname, tri))

    # ---- кожите като отделни текстури
    skins = []
    for sk in spec["skins"]:
        d = os.path.join(SYSA, "skins", sk)
        tex = mhmat(os.path.join(d, [f for f in os.listdir(d) if f.endswith(".mhmat")][0])).get("diffuseTexture")
        save_texture(os.path.join(d, os.path.basename(tex)), os.path.join(ASSET_OUT, "skins", sk + ".jpg"), 1024)
        skins.append(sk)
    return {"outfits": outfit_info, "hairs": spec["hairs"], "skins": skins}


meta = {"eyes": EYES}
for gname, spec in GENDERS.items():
    meta[gname] = build_gender(gname, spec)
for e in EYES:
    d = os.path.join(SYSA, "eyes", "materials")
    tex = mhmat(os.path.join(d, e + ".mhmat")).get("diffuseTexture")
    save_texture(os.path.join(d, os.path.basename(tex)), os.path.join(ASSET_OUT, "eyes", e + ".jpg"), 256)
json.dump(meta, open(os.path.join(CHAR_OUT, "characters.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("ГОТОВО")
