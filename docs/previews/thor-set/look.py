"""Thor set look preview (docs/systems/thor_set.md): builds look-preview.html.

`python docs/previews/thor-set/look.py` reads Isaac, the Gaper, poofs and
blood from the extracted resources (read in place, never copied into the
runtime package), this mod's Dragon (진) lightning sheet and the Stormbreaker
drafts of `stormbreaker.py`, and writes `look-preview.html` beside this script
with every picture embedded, so the page opens without a server. The page
itself lives in `look-template.html`: concept drafts of the set's eyes, body
discharge, hammer and surge gauge at 8x, and a small room at the game's 30
updates a second where they play together (swing lightning, chains, surge).

The anm2 reader and the backdrop are Landmine's (`docs/previews/landmine/feel.py`).
"""
import importlib.util
import json
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


feel = _load("landmine_feel", os.path.join(HERE, "..", "landmine", "feel.py"))
sb = _load("stormbreaker", os.path.join(HERE, "stormbreaker.py"))
beard = _load("beard", os.path.join(HERE, "beard.py"))

GFX, OWN = feel.GFX, feel.OWN
SPECS = {
    "isaac": (os.path.join(GFX, "001.000_player.anm2"),
              ["WalkDown", "WalkUp", "WalkLeft", "WalkRight", "HeadDown", "HeadUp", "HeadLeft", "HeadRight"],
              {"body", "head"}),
    "gaper": (os.path.join(GFX, "010.001_gaper.anm2"), ["WalkHori", "WalkVert", "Head"], None),
    "poof": (os.path.join(GFX, "1000.012_tear poofa.anm2"), ["Poof"], None),
    "blood": (os.path.join(GFX, "1000.002_blood explosion.anm2"), ["Poof"], None),
    "bolt": (os.path.join(OWN, "effects", "conch_dragon_lightning.anm2"),
             ["Strike", "Strike2", "Strike3", "Strike4", "Scorch"], None),
}
ISAAC_SHEET = os.path.join(GFX, "characters", "costumes", "character_001_isaac.png")
# Isaac's head cells (crop x, y) and the boxes his eyes sit in, cell-relative
# (x0, y0, x1, y1 inclusive). Open eyes are the dark pupils with their white
# glints; while shooting the head shows closed lids, dark lines in the same place.
EYE_BOXES = {
    "0,0": [(7, 13, 12, 18), (21, 13, 26, 18)],     # HeadDown, open
    "32,0": [(7, 17, 12, 19), (21, 17, 26, 19)],    # HeadDown, shooting
    "64,0": [(17, 12, 22, 17)],                     # HeadRight (HeadLeft mirrors it), open
    "96,0": [(17, 16, 22, 18)],                     # HeadRight, shooting
}


def eye_masks():
    sheet = Image.open(ISAAC_SHEET).convert("RGBA")
    out = {}
    for key, boxes in EYE_BOXES.items():
        cx, cy = map(int, key.split(","))
        eyes = []
        for x0, y0, x1, y1 in boxes:
            dark, glint = [], []
            for y in range(y0, y1 + 1):
                for x in range(x0, x1 + 1):
                    r, g, b, a = sheet.getpixel((cx + x, cy + y))
                    if not a:
                        continue
                    if r < 40 and g < 40 and b < 40:
                        dark.append([x, y])
                    elif r > 230 and g > 230 and b > 230:
                        glint.append([x, y])
            eyes.append({"dark": dark, "glint": glint})
        out[key] = eyes
    return out


SHOWN = ("M0", "S4", "S5", "S5b")


def hammers():
    drafts = sb.drafts()
    out = {}
    for key, (label, sheet, icon) in drafts.items():
        if key not in SHOWN:
            continue   # S1-S3 came before the user's reference
        out[key] = {
            "label": label,
            "sheet": feel.png_uri(sheet),
            "icon": feel.png_uri(icon),
            "cells": [[c[0], c[1], k, dx, dy] for c, k, dx, dy in sb.places(key)],
            "hand": list(sb.HAND[key]),
        }
    return out


def main():
    sheets, sheet_index, anims = [], {}, {}
    for key, (path, wanted, layer_names) in SPECS.items():
        anims[key] = feel.read_anm2(path, wanted, layer_names, sheets, sheet_index)
    data = {"sheets": sheets, "anims": anims, "room": feel.png_uri(feel.backdrop()),
            "eyes": eye_masks(), "hammers": hammers(),
            "beards": {k: {d: [t, rows] for d, (t, rows) in v.items()} for k, v in beard.grids().items()},
            "beardPal": beard.PAL, "beardSilver": beard.SILVER}
    with open(os.path.join(HERE, "look-template.html"), encoding="utf-8") as handle:
        page = handle.read()
    page = page.replace("/*DATA*/null", json.dumps(data, separators=(",", ":")))
    out = os.path.join(HERE, "look-preview.html")
    with open(out, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(page)
    print("wrote", out, "%.0f KB" % (len(page) / 1024))


if __name__ == "__main__":
    main()
