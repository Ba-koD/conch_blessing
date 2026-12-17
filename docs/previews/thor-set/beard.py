"""Thor set beards (docs/systems/thor_set.md), Norse (user: "수염도추가해줘",
"북유럽 노르만족 느낌으로"): drawn on Isaac's head grid, x -14..13 from the feet,
rows from each grid's top. Masks: b beard, m moustache, r braid, k ink,
o/O the silver ring; `shade` turns them into tones 1-5 (strands gathering
toward the chin, darker at the edges and under the moustache).

`look.py` embeds `grids()` and `PAL` in the look preview; run this file to
draw both beards over Isaac's head into .tmp/thor-set/beard_try.png.
"""
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))

DOWN_TOP = -17
DOWN = [
    "..b.......................b.",  # -17  sideburns
    "...b......m......m.......b..",  # -16
    "...b.....mm......mm......b..",  # -15
    "...bb....mm......mm.....bb..",  # -14
    "...bbbbbbmmbbbbbbmmbbbbbbb..",  # -13
    ".kbbbbbbbbmbbbbbbmbbbbbbbbk.",  # -12
    ".kbbbbbbbbbbbbbbbbbbbbbbbbk.",  # -11
    ".kbbbbbbbbbbbbbbbbbbbbbbbbk.",  # -10
    "..kbbbbbbbbbbbbbbbbbbbbbbk..",  # -9
    "...kbbbbbbbbbbbbbbbbbbbbk...",  # -8
    "....kbbbbbbbbbbbbbbbbbbk....",  # -7
]
DOWN_SHORT_END = [
    ".....kbbbbbbbbbbbbbbbbk.....",  # -6
    "......kkkbbbbbbbbbbkkk......",  # -5
    ".........kkkkkkkkkk.........",  # -4
]
DOWN_LONG_END = [
    ".....kbbbbbbbbbbbbbbbbk.....",  # -6
    "......kbbbbbbbbbbbbbbk......",  # -5
    "........kbbbbbbbbbbk........",  # -4
    "..........kbbbbbbk..........",  # -3
    "...........krrrrk...........",  # -2
    "...........koOOok...........",  # -1
    "............krrk............",  # 0
    "............krrk............",  # 1
    ".............kk.............",  # 2
]
RIGHT_TOP = -17
RIGHT = [
    "...........b..........m.....",  # -17
    "...........b.........mm.....",  # -16
    "...........bb.......mm......",  # -15
    "...........bbbbbbbbbmmbbbbbk",  # -14
    "...........bbbbbbbbbmbbbbbbk",  # -13
    "...........bbbbbbbbbbbbbbbbk",  # -12
    "............bbbbbbbbbbbbbbbk",  # -11
    ".............bbbbbbbbbbbbbbk",  # -10
    "..............bbbbbbbbbbbbk.",  # -9
    "...............bbbbbbbbbbk..",  # -8
]
RIGHT_SHORT_END = [
    "................kbbbbbbbk...",  # -7
    ".................kkkkkkk....",  # -6
]
RIGHT_LONG_END = [
    "................kbbbbbbbbk..",  # -7
    ".................kbbbbbbk...",  # -6
    "..................kbbbbk....",  # -5
    "...................krrk.....",  # -4
    "..................koOOok....",  # -3
    "...................krrk.....",  # -2
    "...................krrk.....",  # -1
    "....................kk......",  # 0
]
for name, rows in [("DOWN", DOWN + DOWN_LONG_END + DOWN_SHORT_END), ("RIGHT", RIGHT + RIGHT_LONG_END + RIGHT_SHORT_END)]:
    for i, r in enumerate(rows):
        assert len(r) == 28, (name, i, len(r), r)

PAL = {
    "blond": [(74, 48, 20), (132, 92, 38), (186, 138, 62), (222, 182, 98), (246, 218, 148)],
    "red": [(60, 22, 12), (108, 42, 18), (160, 68, 28), (204, 102, 44), (234, 148, 78)],
}
INK = (8, 0, 0)
SILVER = {"o": (120, 126, 140), "O": (214, 222, 236)}
STRANDS = "34423"


def shade(rows):
    """Mask rows to tone rows: vertical strands, darker at the edges and the bottom."""
    H, W = len(rows), len(rows[0])
    hairy = lambda i, j: 0 <= j < H and 0 <= i < W and rows[j][i] in "bmr"
    out = []
    for j, row in enumerate(rows):
        line = ""
        for i, ch in enumerate(row):
            if ch == "b":
                shift = (j // 3) * (-1 if i < 14 else 1)   # strands gather toward the chin
                t = int(STRANDS[(i + shift) % len(STRANDS)])
                if not hairy(i, j + 1):
                    t -= 1                      # the beard's lower edge
                if not hairy(i - 1, j) or not hairy(i + 1, j):
                    t -= 1                      # its sides
                if j > 0 and rows[j - 1][i] == "m":
                    t -= 1                      # under the moustache
                line += str(max(1, min(5, t)))
            elif ch == "m":
                line += "5" if hairy(i, j - 1) and rows[j - 1][i] == "m" else "4"
            elif ch == "r":
                line += "4" if (i + j) % 2 == 0 else "2"
            else:
                line += ch
        out.append(line)
    return out


def grids():
    return {
        "short": {"Down": (DOWN_TOP, shade(DOWN + DOWN_SHORT_END)), "Right": (RIGHT_TOP, shade(RIGHT + RIGHT_SHORT_END))},
        "long": {"Down": (DOWN_TOP, shade(DOWN + DOWN_LONG_END)), "Right": (RIGHT_TOP, shade(RIGHT + RIGHT_LONG_END))},
    }


def main():
    import importlib.util
    spec = importlib.util.spec_from_file_location("look", os.path.join(HERE, "look.py"))
    look = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(look)
    sheet = Image.open(look.ISAAC_SHEET).convert("RGBA")

    def place(img, ox, oy, cell, dy, mirror=False):
        c = sheet.crop((cell[0], cell[1], cell[0] + 32, cell[1] + 32))
        if mirror:
            c = c.transpose(Image.FLIP_LEFT_RIGHT)
        img.alpha_composite(c, (ox - 16, oy - dy))

    def paint(img, ox, oy, top, rows, pal, mirror=False):
        p = img.load()
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch == ".":
                    continue
                x = -1 - (i - 14) if mirror else i - 14
                col = INK if ch == "k" else SILVER.get(ch) or pal[int(ch) - 1]
                p[ox + x, oy + top + j] = col + (255,)

    out = Image.new("RGBA", (3 * 40, 2 * 44), (59, 47, 40, 255))
    g = grids()
    for r, (style, palname) in enumerate([("short", "blond"), ("long", "red")]):
        for k, (dirn, mirror) in enumerate([("Down", False), ("Right", False), ("Right", True)]):
            ox, oy = 20 + k * 40, 36 + r * 44
            place(out, ox, oy, (0, 32) if dirn == "Down" else (0, 64), 23, mirror)
            place(out, ox, oy, (0, 0) if dirn == "Down" else (64, 0), 33, mirror)
            top, rows = g[style][dirn]
            paint(out, ox, oy, top, rows, PAL[palname], mirror)
    tmp = os.path.join(ROOT, ".tmp", "thor-set")
    os.makedirs(tmp, exist_ok=True)
    out.resize((out.width * 6, out.height * 6), Image.NEAREST).save(os.path.join(tmp, "beard_try.png"))
    print("wrote", os.path.join(tmp, "beard_try.png"))


if __name__ == "__main__":
    main()
