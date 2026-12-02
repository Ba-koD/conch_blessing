"""약탈 (Plunder): the item icon, a first draft on the native grid.

A black knit balaclava, the robber's mask (the user's choice of 2026-12-02,
replacing a brass-knuckle draft): a rounded crown with vertical knit ribs lit
from the top left, two eye holes with shifty eyes looking aside and a mouth
hole showing Isaac's skin, and a ribbed collar. Built like the vanilla icons:
near-black (8,0,0) outline two pixels thick outside and one between parts.
This text grid is the source: `python docs/previews/plunder/author.py` writes
the runtime PNG and an enlarged preview into .tmp/plunder/.

It also owns the fight's marks (user request 2026-12-02, both of the ideas
previewed in reveal_preview.py): a padlock that drops onto the plundered item
and breaks in two when the fight is won (resources/gfx/effects/
conch_plunder_lock.png: the lock, its left half, its right half), and
conch_plunder_marks.anm2, whose "Chain" animation is one link strip of the
vanilla Anima Sola chain (gfx/effects/anima_chain.png, read in place, never
copied) for the red chains from the item to each enemy, and whose "Lock",
"LockLeft" and "LockRight" animations draw the padlock. scripts/items/
collectibles/plunder.lua draws them.
"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PAL = {
    "O": (8, 0, 0),
    "h": (104, 104, 114),
    "g": (70, 70, 78),
    "G": (50, 50, 57),
    "k": (34, 34, 40),
    "s": (246, 206, 186),
    "S": (212, 160, 142),
    "w": (255, 255, 255),
    "r": (150, 60, 60),
}
ROWS = [
    "................................",  # 0
    "................................",  # 1
    "................................",  # 2
    "............OOOOOOOO............",  # 3
    "..........OOOOOOOOOOOO..........",  # 4
    ".........OOOhggGgGGkOOO.........",  # 5
    "........OOhghGgGgGgkGkOO........",  # 6
    ".......OOghggGgGgGgGGkGOO.......",  # 7
    "......OOhghGgGgGgGgGgkGkOO......",  # 8
    "......OOhghGgGgGgGgGgkGkOO......",  # 9
    "......OOhghGgGgGgGgGgkGkOO......",  # 10
    "......OOOOOOOOOGgOOOOOOOOO......",  # 11
    "......OOOsssssOGgOsssssOOO......",  # 12
    "......OOOswwOsOGgOswwOsOOO......",  # 13
    "......OOOSSSSSOGgOSSSSSOOO......",  # 14
    "......OOOOOOOOOGgOOOOOOOOO......",  # 15
    "......OOgGgGgGgGgGgGgkGkOO......",  # 16
    "......OOgGgGOOOOOOOOgkGkOO......",  # 17
    "......OOgGgGOssssssOgkGkOO......",  # 18
    "......OOgGgGOSrrrrSOgkGkOO......",  # 19
    "......OOgGgGOOOOOOOOgkGkOO......",  # 20
    "......OOgGgGgGgGgGgGgkGkOO......",  # 21
    "......OOgGgGgGgGgGgGgkGkOO......",  # 22
    "......OOOOOOOOOOOOOOOOOOOO......",  # 23
    ".....OOGgGgGgGgGgGgGgGGkGOO.....",  # 24
    ".....OOGgGgGgGgGgGgGgGGkGOO.....",  # 25
    ".....OOGgGgGgGgGgGgGgGGkGOO.....",  # 26
    ".....OOOOOOOOOOOOOOOOOOOOOO.....",  # 27
    "......OOOOOOOOOOOOOOOOOOOO......",  # 28
    "................................",  # 29
    "................................",  # 30
    "................................",  # 31
]


# The padlock: a gold body with a dark keyhole under a shackle, outlined like
# EID's icons; split down the middle for its two broken halves.
LOCK = [
    "...OOOOO...",
    "..OyyyyyO..",
    ".OyO...OyO.",
    ".OyO...OyO.",
    "OOOOOOOOOOO",
    "OyYYYYYYYYO",
    "OyYYOOOYYYO",
    "OYYYOOOYYYO",
    "OYYYYOYYYqO",
    "OYYYYOYYYqO",
    "OYYYYYYYqqO",
    "OqqqqqqqqqO",
    "OOOOOOOOOOO",
]
LOCK_PAL = {"O": (20, 10, 6), "Y": (238, 186, 44), "y": (255, 234, 128), "q": (172, 112, 10)}
LOCK_SPLIT = 6   # the left half is columns 0-5, the right half 6-10

MARKS_ANM2 = """<AnimatedActor>
\t<Info CreatedBy="ConchBlessing" CreatedOn="2026-12-02 00:00:00" Version="20" Fps="30"/>
\t<Content>
\t\t<Spritesheets>
\t\t\t<Spritesheet Path="anima_chain.png" Id="0"/>
\t\t\t<Spritesheet Path="conch_plunder_lock.png" Id="1"/>
\t\t</Spritesheets>
\t\t<Layers>
\t\t\t<Layer Name="chain" Id="0" SpritesheetId="0"/>
\t\t\t<Layer Name="lock" Id="1" SpritesheetId="1"/>
\t\t</Layers>
\t\t<Nulls/>
\t\t<Events/>
\t</Content>
\t<Animations DefaultAnimation="Lock">
{animations}\t</Animations>
</AnimatedActor>
"""
MARKS_ANIMATION = """\t\t<Animation Name="{name}" FrameNum="1" Loop="false">
\t\t\t<RootAnimation>
\t\t\t\t<Frame XPosition="0" YPosition="0" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" Rotation="0" Interpolated="false"/>
\t\t\t</RootAnimation>
\t\t\t<LayerAnimations>
\t\t\t\t<LayerAnimation LayerId="{layer}" Visible="true">
\t\t\t\t\t<Frame XPosition="0" YPosition="0" XPivot="{px}" YPivot="{py}" XCrop="{x}" YCrop="{y}" Width="{w}" Height="{h}" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" Rotation="0" Interpolated="false"/>
\t\t\t\t</LayerAnimation>
\t\t\t</LayerAnimations>
\t\t\t<NullAnimations/>
\t\t\t<Triggers/>
\t\t</Animation>
"""


def lock_sheet():
    """The padlock and its two halves side by side: (sheet, {name: (x, w)})."""
    w, h = len(LOCK[0]), len(LOCK)
    assert all(len(r) == w for r in LOCK)
    whole = Image.new("RGBA", (w, h))
    for y, row in enumerate(LOCK):
        for x, ch in enumerate(row):
            if ch != ".":
                whole.putpixel((x, y), LOCK_PAL[ch] + (255,))
    left = whole.crop((0, 0, LOCK_SPLIT, h))
    right = whole.crop((LOCK_SPLIT, 0, w, h))
    sheet = Image.new("RGBA", (w + 1 + left.width + 1 + right.width, h))
    sheet.paste(whole, (0, 0))
    sheet.paste(left, (w + 1, 0))
    sheet.paste(right, (w + 1 + left.width + 1, 0))
    places = {"Lock": (0, w), "LockLeft": (w + 1, left.width), "LockRight": (w + 1 + left.width + 1, right.width)}
    return sheet, places


def marks_anm2(places):
    h = len(LOCK)
    rows = [MARKS_ANIMATION.format(name="Chain", layer=0, px=4, py=8, x=0, y=0, w=8, h=16)]
    for name, (x, w) in places.items():
        # every lock frame pivots on the whole lock's bottom middle, so the
        # halves stand where they stood in it
        px = len(LOCK[0]) // 2 - (x - places["Lock"][0] if name == "Lock" else (0 if name == "LockLeft" else LOCK_SPLIT))
        rows.append(MARKS_ANIMATION.format(name=name, layer=1, px=px, py=h, x=x, y=0, w=w, h=h))
    return MARKS_ANM2.format(animations="".join(rows))


def icon():
    assert len(ROWS) == 32 and all(len(row) == 32 for row in ROWS), [len(r) for r in ROWS]
    image = Image.new("RGBA", (32, 32))
    for y, row in enumerate(ROWS):
        for x, ch in enumerate(row):
            if ch != ".":
                image.putpixel((x, y), PAL[ch] + (255,))
    return image


def main():
    image = icon()
    image.save(os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "plunder.png"))
    preview = os.path.join(ROOT, ".tmp", "plunder")
    os.makedirs(preview, exist_ok=True)
    out = os.path.join(preview, "icon_x8.png")
    image.resize((256, 256), Image.NEAREST).save(out)
    effects = os.path.join(ROOT, "resources", "gfx", "effects")
    sheet, places = lock_sheet()
    sheet.save(os.path.join(effects, "conch_plunder_lock.png"))
    with open(os.path.join(effects, "conch_plunder_marks.anm2"), "w", encoding="utf-8", newline="\n") as handle:
        handle.write(marks_anm2(places))
    sheet.resize((sheet.width * 8, sheet.height * 8), Image.NEAREST).save(os.path.join(preview, "lock_x8.png"))
    print("wrote plunder.png, conch_plunder_lock.png, conch_plunder_marks.anm2 and", out)


if __name__ == "__main__":
    main()
