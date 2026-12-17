"""Stormbreaker's installed sheets (docs/previews/thor-set/stormbreaker.py) keep
every outline whole: no cell of the swing sheets, and not the planted picture,
has a pixel of the shape on its edge, where the outline round it would be cut
off. A horn's spur once widened the head past the cell and pushed the knob onto
the edge of four cells."""
import os
import unittest

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
EFFECTS = os.path.join(ROOT, "resources", "gfx", "effects")
INK = (8, 0, 0)  # club_sprite.INK, the outline
# The club cells: two across, four down, at the sheet's top left (the vanilla
# bone club's layout, club_sprite.CELLS).
CELLS = [(x, y) for y in range(0, 128, 32) for x in (0, 32)]


def shape_on_edge(img, cx, cy):
    p = img.load()
    out = set()
    for i in range(32):
        for x, y in ((cx + i, cy), (cx + i, cy + 31), (cx, cy + i), (cx + 31, cy + i)):
            r, g, b, a = p[x, y]
            if a > 0 and (r, g, b) != INK:
                out.add((x - cx, y - cy))
    return sorted(out)


class StormbreakerSheetTest(unittest.TestCase):
    def test_no_swing_cell_cuts_its_outline(self):
        for name in ("conch_mjolnir_storm.png", "conch_mjolnir_storm_cw.png"):
            img = Image.open(os.path.join(EFFECTS, name)).convert("RGBA")
            for cell in CELLS:
                with self.subTest(sheet=name, cell=cell):
                    self.assertEqual(shape_on_edge(img, *cell), [])

    def test_the_planted_picture_keeps_its_outline(self):
        img = Image.open(os.path.join(EFFECTS, "conch_mjolnir_storm_planted.png")).convert("RGBA")
        self.assertEqual(img.size, (32, 32))
        self.assertEqual(shape_on_edge(img, 0, 0), [])


if __name__ == "__main__":
    unittest.main()
