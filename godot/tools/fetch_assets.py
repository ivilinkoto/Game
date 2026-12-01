#!/usr/bin/env python3
"""Изтегля PBR текстури и HDRI небе от Poly Haven и ambientCG (лиценз CC0 – свободни, и за търговски игри).
    python3 tools/fetch_assets.py
Резултат: assets/pbr/<име>/{albedo,normal,rough,ao}.jpg и assets/hdri/sky.hdr; списък в assets/CREDITS.md"""
import io, json, os, sys, urllib.request, zipfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
RES = "1k"

POLYHAVEN = {        # име в играта: id в Poly Haven
    "asphalt": "asphalt_02",
    "grass": "aerial_grass_rock",
    "rock": "aerial_rocks_02",
    "sand": "coast_sand_01",
    "concrete": "brushed_concrete",
    "roof_tiles": "clay_roof_tiles",
    "corrugated": "corrugated_iron",
    "plaster": "white_plaster_rough_01",
    "brick": "factory_brick",
    "stone": "stone_wall",
    "wood": "wood_planks",
    "paving": "pavement_02",
    "soil": "farm_soil",
}
AMBIENTCG = {        # име в играта: id в ambientCG
    "plastic": "Plastic006",
    "fabric": "Fabric061",
    "leather": "Leather037",
    "rubber": "Rubber004",
    "metal": "Metal032",
    "diamond_plate": "DiamondPlate009",
    "carpet": "Carpet016",
}
HDRI = "kloofendal_48d_partly_cloudy_puresky"
EXTRA_CREDITS = """
## Шрифт
- Exo 2 (Natanael Gama) – SIL Open Font License 1.1, `assets/fonts/OFL.txt`

## Иконки за картата
- `assets/icons/map_*.png` – направени в Scenario за играта

## Музика и звуци
- `assets/audio/*` – собствени, синтезирани с `tools/make_audio.py` и `tools/make_engine_audio.py`
"""


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "cargo-state-asset-fetch"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def polyhaven(name, pid):
    files = json.loads(get("https://api.polyhaven.com/files/" + pid))
    out = os.path.join(ROOT, "pbr", name)
    for key, fname in (("Diffuse", "albedo"), ("nor_gl", "normal"), ("Rough", "rough"), ("AO", "ao")):
        if key in files and RES in files[key]:
            save(os.path.join(out, fname + ".jpg"), get(files[key][RES]["jpg"]["url"]))
    return "Poly Haven – %s (https://polyhaven.com/a/%s)" % (pid, pid)


def ambientcg(name, aid):
    z = zipfile.ZipFile(io.BytesIO(get("https://ambientcg.com/get?file=%s_1K-JPG.zip" % aid)))
    out = os.path.join(ROOT, "pbr", name)
    for n in z.namelist():
        low = n.lower()
        for key, fname in (("_color", "albedo"), ("_normalgl", "normal"), ("_roughness", "rough"),
                           ("_ambientocclusion", "ao"), ("_metalness", "metal")):
            if key in low and low.endswith(".jpg"):
                save(os.path.join(out, fname + ".jpg"), z.read(n))
    return "ambientCG – %s (https://ambientcg.com/view?id=%s)" % (aid, aid)


def main():
    credits = []
    for name, pid in POLYHAVEN.items():
        print("Poly Haven:", pid); sys.stdout.flush()
        credits.append(polyhaven(name, pid))
    for name, aid in AMBIENTCG.items():
        print("ambientCG:", aid); sys.stdout.flush()
        credits.append(ambientcg(name, aid))
    hd = json.loads(get("https://api.polyhaven.com/files/" + HDRI))
    save(os.path.join(ROOT, "hdri", "sky.hdr"), get(hd["hdri"]["1k"]["hdr"]["url"]))
    credits.append("Poly Haven – HDRI %s (https://polyhaven.com/a/%s)" % (HDRI, HDRI))
    with open(os.path.join(ROOT, "CREDITS.md"), "w", encoding="utf-8") as f:
        f.write("# Външни материали\n\nВсички са с лиценз CC0 (обществено достояние) – свободни и за търговски игри.\n\n")
        for c in credits:
            f.write("- " + c + "\n")
        f.write(EXTRA_CREDITS)
    print("готово")


if __name__ == "__main__":
    main()
