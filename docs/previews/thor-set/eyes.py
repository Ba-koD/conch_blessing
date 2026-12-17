"""The Thor set's eyes (docs/systems/thor_set.md, look E2), for costume.py.

`sheet_and_middles` draws the eyes glowing sky blue (the pupils' edge mid
blue, their inside light blue, the glints near white with a softer one below
and right of each) in one soft ring of mid blue, the preview's E2 (user: "E2로
해줄수있나 빛나는 눈?"; the preview's ring pulses, the costume holds its
brightest), in the layout of Isaac's head cells (the
HeadUp cells empty), and finds each cell's eye middles, where costume.py puts
the nulls ConchThorEyeL and ConchThorEyeR that thor.lua asks the engine for
(EntityPlayer:GetCostumeNullPos) for the crackles and the trail.

The eye pixels are found in Isaac's sheet exactly as the preview finds them
(`look.py`, `EYE_BOXES`). Run costume.py, not this file.
"""
import importlib.util
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))

_spec = importlib.util.spec_from_file_location("thor_look", os.path.join(HERE, "look.py"))
look = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(look)

# The preview's palette (look-template.html).
CORE = (236, 250, 255)
LIGHT = (150, 224, 255)
MID = (98, 196, 255)
# E2's ring at its brightest (the preview's 0.6), on the scale the costume
# first ported E3's 0.8 to 255
RING_ALPHA = 191
GLINT2_ALPHA = 204   # the preview's second glint, 0.8


def rings(points):
    """The preview's ring (8 neighbours) and ring2 (4 neighbours of ring) round a set."""
    seen = set(points)
    ring, ring2 = [], []
    for (x, y) in points:
        for a in (-1, 0, 1):
            for b in (-1, 0, 1):
                q = (x + a, y + b)
                if q not in seen:
                    seen.add(q)
                    ring.append(q)
    for (x, y) in ring:
        for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            q = (x + a, y + b)
            if q not in seen:
                seen.add(q)
                ring2.append(q)
    return ring, ring2


PLAYER_ANM2 = os.path.join(look.GFX, "001.000_player.anm2")
HEAD_LAYER = "4"
ANIMS = ("HeadDown", "HeadRight", "HeadUp", "HeadLeft")
NULLS = ("ConchThorEyeL", "ConchThorEyeR")


def sheet_and_middles():
    """The costume sheet (192 x 32), and each head cell's eye middles in its own pixels."""
    masks = look.eye_masks()
    core = Image.new("RGBA", (192, 32), (0, 0, 0, 0))
    glow = Image.new("RGBA", (192, 32), (0, 0, 0, 0))
    middles = {}
    for key, eyes in masks.items():
        cx, cy = map(int, key.split(","))
        middles[(cx, cy)] = []
        for eye in eyes:
            dark = [tuple(p) for p in eye["dark"]]
            glint = [tuple(p) for p in eye["glint"]]
            every = set(dark) | set(glint)
            edge = {(x, y) for (x, y) in dark
                    if any((x + a, y + b) not in every for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))}
            for (x, y) in dark:
                core.putpixel((cx + x, cy + y), (MID if (x, y) in edge else LIGHT) + (255,))
            for (x, y) in glint:
                core.putpixel((cx + x, cy + y), CORE + (255,))
            for (x, y) in glint:
                # the second glint, below and right: over an eye pixel mixed in, elsewhere see-through
                q = (cx + x + 1, cy + y + 1)
                r, g, b, a = core.getpixel(q)
                if a == 255:
                    k = GLINT2_ALPHA / 255
                    core.putpixel(q, tuple(round(c * k + o * (1 - k)) for c, o in zip(CORE, (r, g, b))) + (255,))
                else:
                    core.putpixel(q, CORE + (GLINT2_ALPHA,))
            ring, _ = rings(list(every))
            for (x, y) in ring:
                glow.putpixel((cx + x, cy + y), MID + (RING_ALPHA,))
            xs, ys = [x for x, _ in every], [y for _, y in every]
            middles[(cx, cy)].append(((min(xs) + max(xs) + 1) / 2, (min(ys) + max(ys) + 1) / 2))
    glow.alpha_composite(core)
    return glow, middles


FRAME_KEYS = ("XPosition", "YPosition", "XPivot", "YPivot", "XCrop", "YCrop", "Width", "Height",
              "XScale", "YScale", "Delay", "Visible", "RedTint", "GreenTint", "BlueTint", "AlphaTint",
              "RedOffset", "GreenOffset", "BlueOffset", "Rotation", "Interpolated")
