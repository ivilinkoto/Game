#!/usr/bin/env python3
"""Списък с файловете на играта за обновяването само на променените файлове.

  pack_manifest.py base <папка на проекта> <версия на Godot>
      Пише <папка>/base.json – отпечатък на „основата“: двигателят, настройките на проекта,
      настройките за Android и стартовият екран. Ако се промени нещо от тях, кръпка не стига –
      трябва цяло APK.

  pack_manifest.py manifest <content.zip> <manifest.json> <build> <версия> <папка на проекта>
      Чете изнесения пакет (godot --export-pack … content.zip) и пише списък
      {път: [sha256, размер]} – в manifest.json (за GitHub) и в <папка>/base_manifest.json
      (влиза в APK-то, за да знае играта кои файлове вече има).
"""
import hashlib, json, os, re, sys, zipfile

SKIP = {"project.binary", "base.json", "base_manifest.json"}


def strip_versions(text):
    # номерът на версията се сменя при всяко издание – не е част от „основата“
    text = re.sub(r'^config/version=.*$', '', text, flags=re.M)
    text = re.sub(r'^config/build=.*$', '', text, flags=re.M)
    text = re.sub(r'^version/code=.*$', '', text, flags=re.M)
    text = re.sub(r'^version/name=.*$', '', text, flags=re.M)
    return text


def base(project, godot_version):
    h = hashlib.sha256()
    h.update(godot_version.encode())
    for rel in ("project.godot", "export_presets.cfg", "scripts/boot.gd", "boot.tscn"):
        with open(os.path.join(project, rel), encoding="utf-8") as f:
            h.update(rel.encode())
            h.update(strip_versions(f.read()).encode())
    b = h.hexdigest()[:20]
    with open(os.path.join(project, "base.json"), "w") as f:
        json.dump({"base": b}, f)
    print("base", b)
    return b


def manifest(zpath, out, build, version, project):
    files = {}
    with zipfile.ZipFile(zpath) as z:
        for info in z.infolist():
            if info.is_dir() or info.filename in SKIP:
                continue
            data = z.read(info.filename)
            files[info.filename] = [hashlib.sha256(data).hexdigest(), len(data)]
    with open(os.path.join(project, "base.json")) as f:
        b = json.load(f)["base"]
    m = {"build": int(build), "version": version, "base": b, "files": files}
    with open(out, "w") as f:
        json.dump(m, f, separators=(",", ":"))
    with open(os.path.join(project, "base_manifest.json"), "w") as f:
        json.dump({"files": files}, f, separators=(",", ":"))
    print("manifest: %d файла, %.1f MB" % (len(files), sum(v[1] for v in files.values()) / 1048576))


if __name__ == "__main__":
    if sys.argv[1] == "base":
        base(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "manifest":
        manifest(*sys.argv[2:7])
