"""The Thor set's costume in game (docs/systems/thor_set.md, the look).

One null costume the engine draws on the player, so it places every piece
itself in every frame (user: "정식으로 캐릭터 위치 알아내는법이 없나? ...
코스튬 적용을위해서"): ISP puts it on while the set is complete (the set
definition's `Costume`) and takes it off with its mod-costume switch.

What it wears is the look picked in look-preview.html (user: "기본은
번개발자국에 눈에서 번개, 수염 망토갑옷이고"): the glowing eyes (E2), the red
braided beard (B2), the red cape with silver armour (C2). The pieces are the
preview's own drawing, ported here (capeCells, drawArmour, beard.py), so the
game and the preview cannot drift apart.

  conch_thor_head.png  Isaac's six head cells, 40 rows tall so the braid
                       can hang below the head: the eyes' glow (eyes.py) and
                       over it the beard in the down and side cells; the up
                       cells show no beard
  conch_thor_body.png  the cape and the armour facing up (over the body), one
                       cell for each of the ten walk frames; the armour facing
                       down and sideways; and, in head cells (40 rows, the
                       feet where the head sheet has them), the cape behind
                       the body facing down and sideways
  conch_thor.anm2      layers "head5" (the head sheet, after the other head
                       layers), "glow" (the cape behind the body) and "body1"
                       (the armour, and the cape facing up). "glow" is the
                       first layer drawn, behind the body, but it is one of
                       the head's layers: the engine plays it with the Head
                       animations, as every vanilla costume does (all 26 that
                       draw on it, 016x_bloodoath to 142_scapular) and as
                       GetCostumeLayerMap reports (isBodyLayer false), so the
                       cape behind follows the way the head faces and keeps
                       still while walking. In the Walk animations it showed
                       nothing (2026-12-17); "back" is the same. No body layer
                       is drawn behind the body: the body layers are drawn
                       over it, so facing up the cape goes there. The costume is marked isFlying in
                       costumes2.xml (generate_xml.py): a flying player's body
                       layers go only to such costumes. The Head and Walk
                       animations play the player's own frames (crops, pivots,
                       positions, mirroring, read from
                       gfx/001.000_player.anm2) on these sheets. The eye nulls
                       ConchThorEyeL/R mark the glow's middle in every head
                       frame; thor.lua asks the engine where they are
                       (EntityPlayer:GetCostumeNullPos)

  python docs/previews/thor-set/costume.py         write the three files
  python docs/previews/thor-set/costume.py --check also draw them over Isaac
                                                    into .tmp/thor-set/costume_check.png
"""
import importlib.util
import math
import os
import sys
import xml.etree.ElementTree as ET

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "resources", "gfx", "characters")


def _load(name):
    spec = importlib.util.spec_from_file_location("thor_" + name, os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


eyes = _load("eyes")
beard = _load("beard")
look = eyes.look

ANM2 = "conch_thor.anm2"
HEAD_SHEET = "conch_thor_head.png"
BODY_SHEET = "conch_thor_body.png"
HEAD_ROWS = 40                 # the braid hangs to 2 below the feet's line minus 33
HEAD_LAYER, BODY_LAYER = "4", "1"   # the player's head and body layers
HEAD_FROM = (16, 33)           # feet -> head cell: x + 16, y + 33 (pivot 16,28, position 0,-5)
BODY_FROM = (16, 23)           # feet -> body cell: x + 16, y + 23 (pivot 16,25, position 0,2)
WALK_FRAMES = 10

# The preview's palettes (look-template.html).
CAPE_TONES = [(52, 8, 12), (98, 18, 24), (146, 30, 34), (190, 52, 46), (224, 92, 74)]
STEEL_TONES = [(46, 49, 60), (92, 98, 114), (146, 152, 168), (196, 202, 216), (236, 240, 248)]
INK = (8, 0, 0)


def js_round(x):
    return math.floor(x + 0.5)


def js_mod(a, b):
    return math.fmod(a, b)


def cape_cells(walk, walk_t):
    """The preview's capeCells(walk, walkT, t, false): {(x, y): tone} from the feet."""
    cells, side = {}, walk in ("Right", "Left")
    sway = walk_t // 4
    top, bottom = -9, 2
    for py in range(top, bottom + 2):
        f = (py - top) / (bottom - top)
        if side:
            x1 = js_round(1 - f * 3)
            x0 = js_round(-4 - f * 10 + math.sin(sway * 0.9 + py * 0.7) * 0.8)
        else:
            hw = (7 if walk == "Up" else 9) + f * 3
            x0, x1 = math.ceil(-0.5 - hw), math.floor(-0.5 + hw)
        for px in range(x0, x1 + 1):
            hem = py > bottom or (py == bottom and js_mod(px + sway, 3) == 0)
            if py > bottom and js_mod(px + sway, 3) != 0:
                continue
            tone = 3
            if py == top:
                tone = 4
            elif px in (x0, x1):
                tone = 2
            elif js_mod(px - sway, 4) == 0:
                tone = 2
            elif js_mod(px - sway, 4) == 1 and not side:
                tone = 4
            if hem or py == bottom:
                tone = min(tone, 2)
            cells[(px, py)] = tone
    return cells


def armour_cells(walk):
    """The preview's drawArmour: silver pauldrons and a breastplate with two discs."""
    cells = {}

    def add(px, py, tone):
        cells[(px, py)] = tone

    def pauldron(cx, oy=0):
        for dx, dy, tone in ((-1, -8, 4), (0, -8, 4), (1, -8, 3), (-2, -7, 4), (-1, -7, 3), (0, -7, 3), (1, -7, 3),
                             (2, -7, 2), (-2, -6, 3), (-1, -6, 2), (0, -6, 2), (1, -6, 2), (2, -6, 1)):
            add(cx + dx, dy + oy, tone)

    if walk in ("Right", "Left"):
        pauldron(-1)
        for py in range(-6, -2):
            for px in range(3, 6):
                add(px, py, 4 if py == -6 else 2 if px == 5 else 3)
        add(4, -5, 5)
    else:
        # from the front the pauldrons sit low on the arms, out past the beard
        if walk == "Down":
            pauldron(-9, 2)
            pauldron(8, 2)
        else:
            pauldron(-7)
            pauldron(6)
        if walk == "Down":
            for py in range(-6, -2):
                for px in range(-4, 4):
                    add(px, py, 4 if py == -6 else 2 if py == -3 else 3)
            for px in (-3, -2, 1, 2):
                add(px, -5, 5)
                add(px, -4, 4)
    return cells


def paint_cells(img, ox, oy, cells, tones, origin):
    """The preview's drawCells: an ink line round the cells, then the cells."""
    p, (fx, fy) = img.load(), origin
    for (px, py) in cells:
        for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (px + a, py + b) not in cells:
                p[ox + fx + px + a, oy + fy + py + b] = INK + (255,)
    for (px, py), tone in cells.items():
        p[ox + fx + px, oy + fy + py] = tones[tone - 1] + (255,)


UP_ROW, ARMOUR_ROW, BEHIND_ROW = 0, 32, 64   # the body sheet's rows


def body_sheet():
    """Rows: the cape with the armour facing up, ten walk frames; the armour
    facing down and sideways; the cape behind the body facing down and
    sideways, in head cells (it plays with the head, which keeps still)."""
    img = Image.new("RGBA", (WALK_FRAMES * 32, BEHIND_ROW + HEAD_ROWS), (0, 0, 0, 0))
    for k in range(WALK_FRAMES):
        walk_t = k * 2               # each walk frame lasts 2 updates
        paint_cells(img, k * 32, UP_ROW, cape_cells("Up", walk_t), CAPE_TONES, BODY_FROM)
        paint_cells(img, k * 32, UP_ROW, armour_cells("Up"), STEEL_TONES, BODY_FROM)
    paint_cells(img, 0, ARMOUR_ROW, armour_cells("Down"), STEEL_TONES, BODY_FROM)
    paint_cells(img, 32, ARMOUR_ROW, armour_cells("Right"), STEEL_TONES, BODY_FROM)
    paint_cells(img, 0, BEHIND_ROW, cape_cells("Down", 0), CAPE_TONES, HEAD_FROM)
    paint_cells(img, 32, BEHIND_ROW, cape_cells("Right", 0), CAPE_TONES, HEAD_FROM)
    return img


def head_sheet():
    """Isaac's head cells, 40 rows: the eyes' glow, the beard over it facing down and sideways."""
    glow, middles = eyes.sheet_and_middles()
    img = Image.new("RGBA", (glow.width, HEAD_ROWS), (0, 0, 0, 0))
    img.alpha_composite(glow, (0, 0))
    grids, pal = beard.grids()["long"], beard.PAL["red"]
    p = img.load()
    for cell, view in ((0, "Down"), (32, "Down"), (64, "Right"), (96, "Right")):
        top, rows = grids[view]
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch == ".":
                    continue
                col = INK if ch == "k" else beard.SILVER.get(ch) or pal[int(ch) - 1]
                p[cell + HEAD_FROM[0] + i - 14, HEAD_FROM[1] + top + j] = col + (255,)
    return img, middles


# Each walk animation's cells over the body ("body1"): the armour, and facing up the cape too.
WALK_CELLS = {
    "WalkDown": {"body1": lambda k: (0, ARMOUR_ROW)},
    "WalkRight": {"body1": lambda k: (32, ARMOUR_ROW)},
    "WalkLeft": {"body1": lambda k: (32, ARMOUR_ROW)},   # mirrored by the frames
    "WalkUp": {"body1": lambda k: (k * 32, UP_ROW)},
}
# Each head animation's cape behind the body ("glow"); facing up it is over the body instead.
BEHIND_CELLS = {"HeadDown": (0, BEHIND_ROW), "HeadRight": (32, BEHIND_ROW), "HeadLeft": (32, BEHIND_ROW)}
LAYERS = (("head5", "0"), ("glow", "1"), ("body1", "1"))   # name, sheet
HEAD_ANIMS = ("HeadDown", "HeadRight", "HeadUp", "HeadLeft")


def null_frame(parent, x, y, delay, visible):
    ET.SubElement(parent, "Frame", XPosition="%g" % x, YPosition="%g" % y, XScale="100", YScale="100",
                  Delay=delay, Visible=visible, RedTint="255", GreenTint="255", BlueTint="255",
                  AlphaTint="255", RedOffset="0", GreenOffset="0", BlueOffset="0", Rotation="0",
                  Interpolated="false")


def costume_anm2(middles):
    """The costume: the player's own Head and Walk frames on our sheets."""
    src = ET.parse(eyes.PLAYER_ANM2).getroot()
    root = ET.Element("AnimatedActor")
    ET.SubElement(root, "Info", CreatedBy="conch_blessing costume.py", CreatedOn="", Fps="30", Version="1")
    content = ET.SubElement(root, "Content")
    sheets = ET.SubElement(content, "Spritesheets")
    ET.SubElement(sheets, "Spritesheet", Id="0", Path=HEAD_SHEET)
    ET.SubElement(sheets, "Spritesheet", Id="1", Path=BODY_SHEET)
    layers = ET.SubElement(content, "Layers")
    layer_id = {}
    for i, (name, sheet) in enumerate(LAYERS):
        ET.SubElement(layers, "Layer", Id=str(i), Name=name, SpritesheetId=sheet)
        layer_id[name] = str(i)
    nulls = ET.SubElement(content, "Nulls")
    for i, name in enumerate(eyes.NULLS):
        ET.SubElement(nulls, "Null", Id=str(i), Name=name)
    ET.SubElement(content, "Events")
    anims = ET.SubElement(root, "Animations", DefaultAnimation="HeadDown")
    for anim in src.findall("./Animations/Animation"):
        name = anim.get("Name")
        if name not in HEAD_ANIMS and name not in WALK_CELLS:
            continue
        out = ET.SubElement(anims, "Animation", Name=name, FrameNum=anim.get("FrameNum"), Loop=anim.get("Loop"))
        root_anim = ET.SubElement(out, "RootAnimation")
        for frame in anim.findall("./RootAnimation/Frame"):
            ET.SubElement(root_anim, "Frame", dict(frame.attrib))
        tracks = ET.SubElement(out, "LayerAnimations")
        layer = HEAD_LAYER if name in HEAD_ANIMS else BODY_LAYER
        source = [f for t in anim.findall("./LayerAnimations/LayerAnimation") if t.get("LayerId") == layer
                  for f in t.findall("Frame")]
        if name in HEAD_ANIMS:
            if name in BEHIND_CELLS:
                behind = ET.SubElement(tracks, "LayerAnimation", LayerId=layer_id["glow"], Visible="true")
                for frame in source:
                    attrs = {k: frame.get(k) for k in eyes.FRAME_KEYS if frame.get(k) is not None}
                    attrs["XCrop"], attrs["YCrop"] = map(str, BEHIND_CELLS[name])
                    attrs["Height"] = str(HEAD_ROWS)
                    ET.SubElement(behind, "Frame", attrs)
            track = ET.SubElement(tracks, "LayerAnimation", LayerId=layer_id["head5"], Visible="true")
            null_rows = [[] for _ in eyes.NULLS]
            for frame in source:
                attrs = {k: frame.get(k) for k in eyes.FRAME_KEYS if frame.get(k) is not None}
                attrs["Height"] = str(HEAD_ROWS)
                ET.SubElement(track, "Frame", attrs)
                cell = (int(frame.get("XCrop")), int(frame.get("YCrop")))
                flip = float(frame.get("XScale")) < 0
                found = middles.get(cell, [])
                for i in range(len(eyes.NULLS)):
                    if found:
                        mx, my = found[min(i, len(found) - 1)]
                        dx = mx - float(frame.get("XPivot"))
                        x = float(frame.get("XPosition")) + (-dx if flip else dx)
                        y = float(frame.get("YPosition")) + my - float(frame.get("YPivot"))
                        null_rows[i].append((x, y, frame.get("Delay"), "true"))
                    else:
                        null_rows[i].append((0, 0, frame.get("Delay"), "false"))
            nulls_out = ET.SubElement(out, "NullAnimations")
            for i, rows in enumerate(null_rows):
                na = ET.SubElement(nulls_out, "NullAnimation", NullId=str(i), Visible="true")
                for x, y, delay, visible in rows:
                    null_frame(na, x, y, delay, visible)
        else:
            for layer_name, crop in WALK_CELLS[name].items():
                track = ET.SubElement(tracks, "LayerAnimation", LayerId=layer_id[layer_name], Visible="true")
                for k, frame in enumerate(source):
                    attrs = {key: frame.get(key) for key in eyes.FRAME_KEYS if frame.get(key) is not None}
                    attrs["XCrop"], attrs["YCrop"] = map(str, crop(k))
                    ET.SubElement(track, "Frame", attrs)
            ET.SubElement(out, "NullAnimations")
        ET.SubElement(out, "Triggers")
    ET.indent(root, space="    ")
    return ET.tostring(root, encoding="unicode")


def check(head, body):
    """Draws the costume over Isaac's own cells as the engine layers them:
    glow, the body, body1, the head, head5; facing down, right, up, left."""
    sheet = Image.open(look.ISAAC_SHEET).convert("RGBA")
    out = Image.new("RGBA", (4 * 40, 56), (59, 47, 40, 255))

    def cell(src, x, y, h, flip):
        c = src.crop((x, y, x + 32, y + h))
        return c.transpose(Image.FLIP_LEFT_RIGHT) if flip else c

    for n, (walk, body_cell, head_cell, flip) in enumerate((
            ("Down", (0, 32), (0, 0), False), ("Right", (0, 64), (64, 0), False),
            ("Up", (0, 32), (128, 0), False), ("Left", (0, 64), (64, 0), True))):
        ox, oy = 20 + n * 40, 48
        bx, by = ox - BODY_FROM[0], oy - BODY_FROM[1]
        hx, hy = ox - HEAD_FROM[0], oy - HEAD_FROM[1]
        if walk != "Up":   # the cape behind, in head cells
            out.alpha_composite(cell(body, 0 if walk == "Down" else 32, BEHIND_ROW, HEAD_ROWS, flip), (hx, hy))
        out.alpha_composite(cell(sheet, *body_cell, 32, flip), (bx, by))
        if walk == "Up":
            out.alpha_composite(cell(body, 0, UP_ROW, 32, flip), (bx, by))
        else:
            out.alpha_composite(cell(body, 0 if walk == "Down" else 32, ARMOUR_ROW, 32, flip), (bx, by))
        out.alpha_composite(cell(sheet, *head_cell, 32, flip), (hx, hy))
        out.alpha_composite(cell(head, head_cell[0], 0, HEAD_ROWS, flip), (hx, hy))
    path = os.path.join(ROOT, ".tmp", "thor-set", "costume_check.png")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out.resize((out.width * 5, out.height * 5), Image.NEAREST).save(path)
    print("wrote", os.path.relpath(path, ROOT))


def main():
    head, middles = head_sheet()
    body = body_sheet()
    os.makedirs(OUT, exist_ok=True)
    for name, img in ((HEAD_SHEET, head), (BODY_SHEET, body)):
        img.save(os.path.join(OUT, name))
        print("wrote", os.path.relpath(os.path.join(OUT, name), ROOT))
    path = os.path.join(OUT, ANM2)
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(costume_anm2(middles) + "\n")
    print("wrote", os.path.relpath(path, ROOT))
    for old in ("conch_thor_eyes.png", "conch_thor_eyes.anm2", "conch_thor_eyes_glow.png"):
        if os.path.exists(os.path.join(OUT, old)):
            os.remove(os.path.join(OUT, old))   # the eyes are in the head sheet now
    if "--check" in sys.argv:
        check(head, body)


if __name__ == "__main__":
    main()
