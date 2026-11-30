"""Giveaway (무료 배포): the item icon, finished grid.

Steam Sale's positive answer is a store's weekly free game, and the icon
follows the user's direction of 2026-11-30: it should read as that store at a
glance, the way Astro Items' Steam Bundle shows Steam. It takes only the shape
of the store's logo, not its name (user decision 2026-11-30): the dark badge
with a pointed bottom, the big word over a smaller "GAMES" and the white
chevron that follows the bottom edge, with "FREE" where the logo has its
name. Near-black (8,0,0) outline two pixels thick on the sides, the badge lit
from the top left. A first draft authored on the native grid and touched up by
the user on 2026-11-30 (this grid holds their edit); this text grid is the
source. `python docs/previews/giveaway/author.py` writes the runtime PNG and an
enlarged preview into .tmp/giveaway/.

It also owns the "FREE!" label drawn where a given-away pickup's price tag was
(`resources/gfx/items/shop/conch_giveaway_free.png` and its `.anm2`): lettered
the way the engine's price digits are (`Shop_001_Bitfont.png`, read in place:
white, two pixels thick, a little handwritten and leaning right, eleven rows
tall), so the code tints it like a price; its pivot is the middle of the price
tag.
"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PAL = {
    "0": (8, 0, 0),        # outline
    "k": (22, 22, 26),     # badge, shadow
    "m": (40, 40, 46),     # badge
    "l": (66, 66, 74),     # badge, lit edge
    "h": (110, 110, 120),  # badge, glint
    "w": (255, 255, 255),  # lettering and chevron
    "B": (0, 0, 0),        # black steps along the pointed bottom (the user's touch-up)
}
ROWS = [
    "................................",  # 0
    "................................",  # 1
    "........0000000000000000........",  # 2
    "......00000000000000000000......",  # 3
    ".....00lllllllllllllllllk00.....",  # 4
    "....00lhhllllllllllllllllk00....",  # 5
    "...00lhmmmmmmmmmmmmmmmmmmmk00...",  # 6
    "...00lhmwwwmwwmmwwwmwwwmmmk00...",  # 7
    "...00lmmwmmmwmwmwmmmwmmmmmk00...",  # 8
    "...00lmmwwmmwwmmwwmmwwmmmmk00...",  # 9
    "...00lmmwmmmwmwmwmmmwmmmmmk00...",  # 10
    "...00lmmwmmmwmwmwwwmwwwmmmk00...",  # 11
    "...00lmmmmmmmmmmmmmmmmmmmmk00...",  # 12
    "...00lmwwmmwmmwmwmwwwmmwwmk00...",  # 13
    "...00lwmmmwmwmwwwmwwmmwmmmk00...",  # 14
    "...00lwmwmwwwmwmwmwmmmmmwmk00...",  # 15
    "...00lmwwmwmwmwmwmwwwmwwmmk00...",  # 16
    "...00lmmmmmmmmmmmmmmmmmmmmk00...",  # 17
    "...00lmmmmmmmmmmmmmmmmmmmmk00...",  # 18
    "...00lmwwmmmmmmmmmmmmmmwwmk00...",  # 19
    "...00lmmmwwmmmmmmmmmmwwmmmk00...",  # 20
    "...00lmmmmmwwmmmmmmwwmmmmmk00...",  # 21
    "...00lmmmmmmmwwwwwwmmmmmmmk00...",  # 22
    "...00kkkkkkkkkkkkkkkkkkkkkk00...",  # 23
    "....B00kkkkkkkkkkkkkkkkkk00B....",  # 24
    "......B00kkkkkkkkkkkkkk00B......",  # 25
    "........B00kkkkkkkkkk00B........",  # 26
    "..........B00kkkkkk00B..........",  # 27
    "...........0000000000...........",  # 28
    ".............000000.............",  # 29
    "................................",  # 30
    "................................",  # 31
]


def icon():
    assert len(ROWS) == 32 and all(len(row) == 32 for row in ROWS), "icon must be 32x32"
    image = Image.new("RGBA", (32, 32))
    for y, row in enumerate(ROWS):
        for x, ch in enumerate(row):
            if ch != ".":
                image.putpixel((x, y), PAL[ch] + (255,))
    return image


# "FREE!" in the price digits' hand: rows 2-12 of a 16-row cell, like the digits,
# leaning right the way they do (the top rows two pixels over, the middle one;
# the user asked for the slant on 2026-11-30).
LABEL = [
    ".......................................",
    ".......................................",
    "..WWWWWWW..WWWWWW...WWWWWW..WWWWWW..WW.",
    "..WWWWWWW..WWWWWWW..WWWWWWW.WWWWWWW.WW.",
    "..WW.......WW...WWW.WW......WW......WW.",
    ".WW.......WW....WW.WW......WW......WW..",
    ".WWWWW....WW...WWW.WWWWW...WWWWW...WW..",
    ".WWWWW....WWWWWWW..WWWWW...WWWWW...WW..",
    ".WW.......WWWWWW...WW......WW......WW..",
    "WW.......WW..WWW..WW......WW...........",
    "WW.......WW...WWW.WW......WW...........",
    "WW.......WW....WW.WWWWWWW.WWWWWWW.WW...",
    "WW.......WW....WW..WWWWWW..WWWWWW.WW...",
    ".......................................",
    ".......................................",
    ".......................................",
]


# A near-black ring one pixel round every letter, so the tinted letters read on
# any floor (the user found the plain red hard to see on some floors,
# 2026-11-30); the code's tint multiplies it and it stays dark.
LABEL_RIM = (12, 8, 8, 255)


def label():
    width = len(LABEL[0])
    assert len(LABEL) == 16 and all(len(row) == width for row in LABEL), "label rows must be 16 x %d" % width
    letters = {(x + 1, y) for y, row in enumerate(LABEL) for x, ch in enumerate(row) if ch == "W"}
    image = Image.new("RGBA", (width + 2, 16))
    for x, y in letters:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                at = (x + dx, y + dy)
                if at not in letters and 0 <= at[0] < width + 2 and 0 <= at[1] < 16:
                    image.putpixel(at, LABEL_RIM)
    for at in letters:
        image.putpixel(at, (255, 255, 255, 255))
    return image


LABEL_ANM2 = """<AnimatedActor>
  <Info CreatedBy="ConchBlessing" Version="20" Fps="30" />
  <Content>
    <Spritesheets>
      <Spritesheet Id="0" Path="conch_giveaway_free.png" />
    </Spritesheets>
    <Layers>
      <Layer Id="0" Name="label" SpritesheetId="0" />
    </Layers>
    <Nulls />
    <Events />
  </Content>
  <Animations DefaultAnimation="Idle">
    <Animation Name="Idle" FrameNum="1" Loop="true">
      <RootAnimation>
        <Frame XPosition="0" YPosition="0" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" Rotation="0" Interpolated="false" />
      </RootAnimation>
      <LayerAnimations>
        <LayerAnimation LayerId="0" Visible="true">
          <Frame XPosition="0" YPosition="0" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" Rotation="0" Interpolated="false" XCrop="0" YCrop="0" Width="{w}" Height="16" XPivot="{px}" YPivot="8" />
        </LayerAnimation>
      </LayerAnimations>
      <NullAnimations />
      <Triggers />
    </Animation>
  </Animations>
</AnimatedActor>
"""


def main():
    image = icon()
    image.save(os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "giveaway.png"))
    tag = label()
    shop = os.path.join(ROOT, "resources", "gfx", "items", "shop")
    os.makedirs(shop, exist_ok=True)
    tag.save(os.path.join(shop, "conch_giveaway_free.png"))
    with open(os.path.join(shop, "conch_giveaway_free.anm2"), "w", encoding="utf-8", newline="\n") as f:
        f.write(LABEL_ANM2.format(w=tag.width, px=tag.width // 2))
    preview = os.path.join(ROOT, ".tmp", "giveaway")
    os.makedirs(preview, exist_ok=True)
    image.resize((256, 256), Image.NEAREST).save(os.path.join(preview, "icon_x8.png"))
    tag.resize((tag.width * 8, 128), Image.NEAREST).save(os.path.join(preview, "label_x8.png"))
    print("wrote giveaway.png and", os.path.join(preview, "icon_x8.png"))


if __name__ == "__main__":
    main()
