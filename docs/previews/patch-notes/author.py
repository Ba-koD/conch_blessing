"""Patch Notes (패치노트): the item icon, a first draft on the native grid.

A posted patch-notes sheet: paper with a dog-eared top-right corner, a blue
title bar, and four entries, each a small triangle and a line of text: a green
up triangle for a buff and a red down triangle for a nerf, alternating. Built like
the vanilla paper items: near-black (8,0,0) outline two pixels thick, the
paper lit from the top left, a shaded right column and bottom row. Drawn
2026-12-02; the user has not reviewed it. This text grid is the source:
`python docs/previews/patch-notes/author.py` writes the runtime PNG and an
enlarged preview into .tmp/patch-notes/.

It also owns the four EID text icons that open the special patch lines in
place of real item icons, which read like synergies (user request 2026-12-02):
rollback (an arrow turning back), balance changes (scales), season reset (a
bin) and bug fix (a beetle), drawn like EID's own inline icons (a black
one-pixel outline around flat bright colours, nine rows inside an 11-row
frame with its top and bottom rows empty). Hotfix, big update, maintenance and
working as intended keep EID's own ArrowUp, ArrowUpDown, Warning and
ArrowDown. They go to resources/gfx/ui/conch_patch_notes_eid.png and .anm2,
one animation per icon; scripts/items/collectibles/patch_notes.lua registers
them (`EID_ICONS` there must match `EID_ICONS` here).
"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PAL = {
    "0": (8, 0, 0),         # outline
    "p": (246, 240, 224),   # paper, lit
    "P": (224, 214, 192),   # paper
    "q": (182, 170, 148),   # paper, shade
    "f": (204, 194, 172),   # folded corner
    "F": (150, 138, 116),   # folded corner, shade
    "b": (62, 92, 142),     # title bar
    "B": (100, 134, 186),   # title bar, lit
    "t": (122, 112, 98),    # text lines
    "g": (78, 182, 76),     # buff arrow
    "G": (38, 112, 42),     # buff arrow, stem
    "r": (214, 62, 52),     # nerf arrow
    "R": (142, 32, 30),     # nerf arrow, stem
}
ROWS = [
    "................................",  # 0
    "................................",  # 1
    "................................",  # 2
    "................................",  # 3
    ".......0000000000000............",  # 4
    ".......00ppppppppppf00..........",  # 5
    ".......00pbbbbbbbbbff00.........",  # 6
    ".......00pBBBBBBBBBfFF00........",  # 7
    ".......00pbbbbbbbbb000000.......",  # 8
    ".......00pppppppppppppq00.......",  # 9
    ".......00pPPgPPPPPPPPPq00.......",  # 10
    ".......00pPgggPPtttttPq00.......",  # 11
    ".......00pGGGGGPPPPPPPq00.......",  # 12
    ".......00pPPPPPPPPPPPPq00.......",  # 13
    ".......00prrrrrPPPPPPPq00.......",  # 14
    ".......00pPrrrPPttttPPq00.......",  # 15
    ".......00pPPRPPPPPPPPPq00.......",  # 16
    ".......00pPPPPPPPPPPPPq00.......",  # 17
    ".......00pPPgPPPPPPPPPq00.......",  # 18
    ".......00pPgggPPttttttq00.......",  # 19
    ".......00pGGGGGPPPPPPPq00.......",  # 20
    ".......00pPPPPPPPPPPPPq00.......",  # 21
    ".......00prrrrrPPPPPPPq00.......",  # 22
    ".......00pPrrrPPtttPPPq00.......",  # 23
    ".......00pPPRPPPPPPPPPq00.......",  # 24
    ".......00qqqqqqqqqqqqqq00.......",  # 25
    ".......000000000000000000.......",  # 26
    "........0000000000000000........",  # 27
    "................................",  # 28
    "................................",  # 29
    "................................",  # 30
    "................................",  # 31
]

# EID text icons: name -> rows (nine rows each; "." is clear). The anm2 names
# its sheet relative to its own folder, as the game reads it (a root-relative
# path came out as gfx/ui/gfx/ui/... and the icons drew nothing).
EID_PAL = {
    "O": (0, 0, 0),
    "c": (150, 220, 255), "C": (70, 160, 240), "k": (30, 100, 190),   # rollback blue
    "y": (255, 236, 120), "Y": (240, 190, 40), "q": (180, 120, 0),    # balance gold
    "w": (235, 235, 235), "W": (190, 190, 190), "g": (130, 130, 130),  # bin grey
    "r": (255, 120, 90), "R": (215, 60, 40), "m": (140, 30, 20),      # beetle red
}
EID_ICONS = {
    "Rollback": [
        "..O.......",
        ".OcOOOOO..",
        "OccccccCO.",
        ".OcOOOOOCO",
        "..O....OCO",
        ".......OCO",
        "...OOOOkCO",
        "...OkkkkO.",
        "...OOOOO..",
    ],
    "Balance": [
        ".....O.....",
        "OOOOOyOOOOO",
        "OyyyyYyyyyO",
        "OOOOOYOOOOO",
        "O.O.OYO.O.O",
        "OyyOOYOOyyO",
        ".OO.OYO.OO.",
        "...OqqqO...",
        "...OOOOO...",
    ],
    "SeasonReset": [
        "..OOO..",
        "OOwwwOO",
        "OwwwwwO",
        "OOOOOOO",
        ".OWgWO.",
        ".OWgWO.",
        ".OWgWO.",
        ".OWWWO.",
        "..OOO..",
    ],
    "BugFix": [
        ".O.....O.",
        "..O...O..",
        ".O.OOO.O.",
        "..OrrrO..",
        "OOrRmRrOO",
        "..ORmRO..",
        "OOrRmRrOO",
        "..ORmRO..",
        "...OOO...",
    ],
}
EID_FRAME = 11   # frame height; the icon fills rows 1-9
EID_GAP = 1      # clear columns between icons on the sheet

ANM2_HEAD = """<AnimatedActor>
	<Info CreatedBy="ConchBlessing" CreatedOn="2026-12-02 00:00:00" Version="20" Fps="30"/>
	<Content>
		<Spritesheets>
			<Spritesheet Path="conch_patch_notes_eid.png" Id="0"/>
		</Spritesheets>
		<Layers>
			<Layer Name="Icon" Id="0" SpritesheetId="0"/>
		</Layers>
		<Nulls/>
		<Events/>
	</Content>
	<Animations DefaultAnimation="Rollback">
"""
ANM2_ANIMATION = """		<Animation Name="{name}" FrameNum="1" Loop="false">
			<RootAnimation>
				<Frame XPosition="0" YPosition="0" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" Rotation="0" Interpolated="false"/>
			</RootAnimation>
			<LayerAnimations>
				<LayerAnimation LayerId="0" Visible="true">
					<Frame XPosition="0" YPosition="0" XPivot="0" YPivot="0" XCrop="{x}" YCrop="0" Width="{w}" Height="{h}" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" Rotation="0" Interpolated="false"/>
				</LayerAnimation>
			</LayerAnimations>
			<NullAnimations/>
			<Triggers/>
		</Animation>
"""


def eid_sheet():
    """The EID icon sheet and each icon's (x, width) on it."""
    places, x = {}, 0
    for name, rows in EID_ICONS.items():
        width = len(rows[0])
        assert len(rows) == EID_FRAME - 2 and all(len(r) == width for r in rows), name
        places[name] = (x, width)
        x += width + EID_GAP
    image = Image.new("RGBA", (x - EID_GAP, EID_FRAME))
    for name, rows in EID_ICONS.items():
        left = places[name][0]
        for y, row in enumerate(rows):
            for dx, ch in enumerate(row):
                if ch != ".":
                    image.putpixel((left + dx, y + 1), EID_PAL[ch] + (255,))
    return image, places


def eid_anm2(places):
    body = "".join(ANM2_ANIMATION.format(name=name, x=x, w=w, h=EID_FRAME) for name, (x, w) in places.items())
    return ANM2_HEAD + body + "\t</Animations>\n</AnimatedActor>\n"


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
    image.save(os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "patch_notes.png"))
    preview = os.path.join(ROOT, ".tmp", "patch-notes")
    os.makedirs(preview, exist_ok=True)
    out = os.path.join(preview, "icon_x8.png")
    image.resize((256, 256), Image.NEAREST).save(out)
    sheet, places = eid_sheet()
    ui = os.path.join(ROOT, "resources", "gfx", "ui")
    sheet.save(os.path.join(ui, "conch_patch_notes_eid.png"))
    with open(os.path.join(ui, "conch_patch_notes_eid.anm2"), "w", encoding="utf-8", newline="\n") as handle:
        handle.write(eid_anm2(places))
    sheet.resize((sheet.width * 8, sheet.height * 8), Image.NEAREST).save(os.path.join(preview, "eid_icons_x8.png"))
    print("wrote patch_notes.png, conch_patch_notes_eid.png/.anm2 and", out)


if __name__ == "__main__":
    main()
