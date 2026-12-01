"""Infant Regression (유아 퇴행): the item icon, a first draft on the native grid.

Binky's positive answer goes one step further back than a pacifier: a baby
bottle, in Binky's own cream and blue (vanilla Collectibles_438_Binky.png, read
in place for reference only). A cream rubber nipple over a blue screw collar,
a clear bottle with a glass shine and measuring ticks, filled with milk with a
small pink heart printed on it. Near-black (8,0,0) outline two pixels thick on
the sides, one pixel between parts, lit from the top left, three or four tones
per material. Drawn 2026-12-01; the user has not reviewed it. This text grid
is the source: `python docs/previews/infant-regression/author.py` writes the
runtime PNG and an enlarged preview into .tmp/infant-regression/.
"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PAL = {
    "0": (8, 0, 0),         # outline
    "c": (252, 238, 204),   # nipple, lit
    "n": (230, 200, 152),   # nipple
    "N": (176, 134, 92),    # nipple, shade
    "b": (128, 196, 242),   # collar, lit
    "B": (56, 144, 212),    # collar
    "D": (26, 84, 150),     # collar, shade
    "g": (206, 226, 242),   # bottle, lit edge
    "w": (255, 255, 255),   # glass shine
    "G": (164, 196, 222),   # empty bottle
    "H": (112, 146, 182),   # empty bottle, shade
    "m": (255, 252, 240),   # milk surface
    "M": (240, 232, 212),   # milk
    "K": (196, 184, 160),   # milk, shade
    "t": (92, 128, 168),    # measuring ticks
    "p": (238, 118, 150),   # printed heart
    "P": (184, 66, 100),    # printed heart, shade
}
ROWS = [
    "................................",  # 0
    "................................",  # 1
    "..............0000..............",  # 2
    ".............00cc00.............",  # 3
    "............00ccnn00............",  # 4
    "............00cnnN00............",  # 5
    "............00nnnN00............",  # 6
    "...........00cnnnnN00...........",  # 7
    "........0000000000000000........",  # 8
    "........00bbbbbbbbbbbB00........",  # 9
    "........00BBBBBBBBBBBD00........",  # 10
    "........00DDDDDDDDDDDD00........",  # 11
    "........0000000000000000........",  # 12
    ".........00gwGGGGGGGH00.........",  # 13
    ".........00gwGGGGGGtH00.........",  # 14
    ".........00gwGGGGGGGH00.........",  # 15
    ".........00gwmmmmmmmK00.........",  # 16
    ".........00gwMMMMMMtK00.........",  # 17
    ".........00gwMppMppMK00.........",  # 18
    ".........00gwMppppPMK00.........",  # 19
    ".........00gwMMppPMtK00.........",  # 20
    ".........00gwMMMPMMMK00.........",  # 21
    ".........00gwMMMMMMMK00.........",  # 22
    ".........00gMMMMMMMtK00.........",  # 23
    ".........00gMMMMMMMKK00.........",  # 24
    ".........00MMMMMMMMKK00.........",  # 25
    ".........00KKKKKKKKKK00.........",  # 26
    "..........000000000000..........",  # 27
    "...........0000000000...........",  # 28
    "................................",  # 29
    "................................",  # 30
    "................................",  # 31
]


def icon():
    assert len(ROWS) == 32 and all(len(row) == 32 for row in ROWS), "icon must be 32x32"
    # The silhouette is left-right symmetric (the shading is not).
    for y, row in enumerate(ROWS):
        mask = "".join("." if ch == "." else "#" for ch in row)
        assert mask == mask[::-1], "row %d silhouette is not symmetric" % y
    image = Image.new("RGBA", (32, 32))
    for y, row in enumerate(ROWS):
        for x, ch in enumerate(row):
            if ch != ".":
                image.putpixel((x, y), PAL[ch] + (255,))
    return image


def main():
    image = icon()
    image.save(os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "infant_regression.png"))
    preview = os.path.join(ROOT, ".tmp", "infant-regression")
    os.makedirs(preview, exist_ok=True)
    out = os.path.join(preview, "icon_x8.png")
    image.resize((256, 256), Image.NEAREST).save(out)
    print("wrote infant_regression.png and", out)


if __name__ == "__main__":
    main()
