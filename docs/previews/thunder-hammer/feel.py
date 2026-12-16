"""Thunder hammer (Holy Light upgrade idea): builds the play-feel preview.

`python docs/previews/thunder-hammer/feel.py` reads the vanilla basement
backdrop, Isaac, the Gaper, tears, poofs, blood, Holy Light's beam of light
(Crack the Sky) from the extracted resources (read in place, never copied into
the runtime package) and this mod's own Dragon (진) lightning sheet, and writes
`feel-preview.html` beside this script with every picture embedded, so the page
opens without a server. The page lives in `feel-template.html`: a small
simulation at the game's 30 updates a second for comparing swing, throw and
return ideas by feel before any of them reach Lua. The hammer itself is drawn
in code as a placeholder; its art is not designed yet.

The anm2 reader and the backdrop are Landmine's (`docs/previews/landmine/feel.py`).
"""
import importlib.util
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("landmine_feel", os.path.join(HERE, "..", "landmine", "feel.py"))
feel = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(feel)

GFX, OWN = feel.GFX, feel.OWN
SPECS = {
    "isaac": (os.path.join(GFX, "001.000_player.anm2"),
              ["WalkDown", "WalkUp", "WalkLeft", "WalkRight", "HeadDown", "HeadUp", "HeadLeft", "HeadRight"],
              {"body", "head"}),
    "gaper": (os.path.join(GFX, "010.001_gaper.anm2"), ["WalkHori", "WalkVert", "Head"], None),
    "tear": (os.path.join(GFX, "002.000_tear.anm2"), ["RegularTear6"], None),
    "poof": (os.path.join(GFX, "1000.012_tear poofa.anm2"), ["Poof"], None),
    "blood": (os.path.join(GFX, "1000.002_blood explosion.anm2"), ["Poof"], None),
    "beam": (os.path.join(GFX, "1000.019_crack the sky.anm2"), ["Spotlight"], None),
    "bolt": (os.path.join(OWN, "effects", "conch_dragon_lightning.anm2"),
             ["Strike", "Strike2", "Strike3", "Strike4", "Scorch"], None),
}


def main():
    sheets, sheet_index, anims = [], {}, {}
    for key, (path, wanted, layer_names) in SPECS.items():
        anims[key] = feel.read_anm2(path, wanted, layer_names, sheets, sheet_index)
    data = {"sheets": sheets, "anims": anims, "room": feel.png_uri(feel.backdrop())}
    with open(os.path.join(HERE, "feel-template.html"), encoding="utf-8") as handle:
        page = handle.read()
    page = page.replace("/*DATA*/null", json.dumps(data, separators=(",", ":")))
    out = os.path.join(HERE, "feel-preview.html")
    with open(out, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(page)
    print("wrote", out, "%.0f KB" % (len(page) / 1024))


if __name__ == "__main__":
    main()
