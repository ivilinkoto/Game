#!/usr/bin/env python3
"""Стабилни времена на файловете (по съдържанието им), за да не се внасят наново непроменени файлове.

Godot внася наново модел/звук, щом времето на файла или на .import файла му се смени – а при
всяко теглене от git времената са нови. Внасянето не дава байт по байт същия резултат, така
непроменените модели и звуци „се променяха“ и обновяването на играта теглеше излишни MB.

  stable_mtimes.py <папка>               преди внасянето: времето на всеки файл = от хеша му
  stable_mtimes.py <папка> --fix-cache   след внасянето: Godot презаписва .import файловете (ново
                                         време) – връщаме им времето от хеша и го записваме и в
                                         кеша на Godot (.godot/editor/filesystem_cache8), за да
                                         съвпадне при следващото издание
"""
import hashlib, os, sys


def htime(p):
    h = hashlib.sha256(open(p, "rb").read()).digest()
    return 1_000_000_000 + int.from_bytes(h[:4], "big") % 500_000_000


def stamp(root):
    n = 0
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if x != ".godot"]
        for f in files:
            p = os.path.join(d, f)
            t = htime(p)
            os.utime(p, (t, t))
            n += 1
    print("времена от съдържанието: %d файла" % n)


def fix_cache(root):
    stamp(root)
    cache = os.path.join(root, ".godot", "editor", "filesystem_cache8")
    if not os.path.exists(cache):
        return
    lines = open(cache, encoding="utf-8").read().split("\n")
    cur = ""
    fixed = 0
    for i, line in enumerate(lines):
        if line.startswith("::res://"):
            cur = line.split("::")[1][len("res://"):]
            continue
        parts = line.split("::")
        if len(parts) < 6 or i == 0:
            continue
        p = os.path.join(root, cur, parts[0])
        if not os.path.exists(p):
            continue
        parts[3] = str(htime(p))
        if parts[4] != "0" and os.path.exists(p + ".import"):
            parts[4] = str(htime(p + ".import"))
        lines[i] = "::".join(parts)
        fixed += 1
    open(cache, "w", encoding="utf-8").write("\n".join(lines))
    print("кешът на Godot: %d записа" % fixed)


if __name__ == "__main__":
    if "--fix-cache" in sys.argv:
        fix_cache(sys.argv[1])
    else:
        stamp(sys.argv[1])
