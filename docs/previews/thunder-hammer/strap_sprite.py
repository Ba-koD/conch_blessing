"""Mjolnir's leather wrist strap, drawn pixel by pixel (docs/items/mjolnir.md).

The strap hangs from the ring at the end of the grip (the hammer sheet's strap
ring, club_sprite.py), so the game draws it apart from the hammer and turns it
to hang under gravity, trail in flight or pull taut toward the hand. It uses
the hammer's own strap leather and outline (club_sprite.PALETTE["T"], INK), so
it reads as part of the sprite (user: "hook이 그냥 어색해보여 너무 톤이달라 ...
실제 가죽 고리처럼 축 쳐져있거나 그랬으면 좋겠는데 그냥 그림으로 그리는게나을듯?").

Each frame is drawn top down, hanging from its top centre (the anm2 pivot):
  Hang    the strap hanging slack, a flat folded band; in 2D its opening needs
          no showing (user: "2D니깐 굳이 원형 구멍이있다는걸 강조안해도되는데")
  Pulled  the strap pulled straight (the game stretches it to the hand while
          the hammer swings round)

  python docs/previews/thunder-hammer/strap_sprite.py
writes resources/gfx/effects/conch_mjolnir_strap.png and its anm2, and a
preview beside the hammer in .tmp/mjolnir/strap_preview.png.
"""
import os

from PIL import Image

import club_sprite as club

ROOT = club.ROOT
OUT = os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_strap.png")
ANM2 = os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_strap.anm2")
PREVIEW = os.path.join(club.TMP, "strap_preview.png")
CELL = 24

T = club.PALETTE["T"]
COLORS = {"K": club.INK, "1": T[0] + (255,), "2": T[1] + (255,), "3": T[2] + (255,),
          "4": T[3] + (255,), "5": T[4] + (255,)}

# Lit from the top-left like the hammer: light on the left edge, dark on the
# right and toward the bottom of the fold.
FRAMES = {
    "Hang": [
        ".KKK.",
        "K542K",
        "K432K",
        "K432K",
        "K432K",
        "K431K",
        "K431K",
        "K331K",
        "K321K",
        "K321K",
        ".K21K",
        "..KK.",
    ],
    "Pulled": [
        ".KKK.",
        "K542K",
        "K432K",
        "K432K",
        "K432K",
        "K431K",
        "K431K",
        "K331K",
        "K321K",
        "K321K",
        "K321K",
        ".KKK.",
    ],
}
# The slack loop swaying: each row slid sideways by its depth, so the one-pixel
# bands stay unbroken (turning it would break them). Sway -2 .. 2 lean left to
# right by these slopes; Hang is sway 0.
SWAY = {"Hang-2": -0.5, "Hang-1": -0.25, "Hang1": 0.25, "Hang2": 0.5}
ORDER = ["Hang", "Pulled", "Hang-2", "Hang-1", "Hang1", "Hang2"]


def sheared(rows, slope):
    pad = int(abs(slope) * len(rows)) + 1
    out = []
    for y, row in enumerate(rows):
        shift = int(round(slope * y))
        out.append("." * (pad + shift) + row + "." * (pad - shift))
    return out


def frame_image(rows):
    img = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    width = max(len(r) for r in rows)
    left = (CELL - width) // 2
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in COLORS:
                img.putpixel((left + x, y), COLORS[ch])
    return img, left + width // 2


def anm2(pivots):
    frame = ('<Frame XPosition="0" YPosition="0" XPivot="{px}" YPivot="0" XCrop="{x}" YCrop="0" Width="{w}" '
             'Height="{w}" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" GreenTint="255" '
             'BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" Rotation="0" '
             'Interpolated="false" />')
    root = ('<Frame XPosition="0" YPosition="0" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" '
            'GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" '
            'Rotation="0" Interpolated="false" />')
    animations = []
    for i, name in enumerate(ORDER):
        animations.append(
            '    <Animation Name="%s" FrameNum="1" Loop="true">\n'
            '      <RootAnimation>\n        %s\n      </RootAnimation>\n'
            '      <LayerAnimations>\n        <LayerAnimation LayerId="0" Visible="true">\n'
            '          %s\n        </LayerAnimation>\n      </LayerAnimations>\n'
            '      <NullAnimations />\n      <Triggers />\n    </Animation>\n'
            % (name, root, frame.format(px=pivots[name], x=i * CELL, w=CELL)))
    return ('<AnimatedActor>\n  <Info CreatedBy="ConchBlessing" Version="20" Fps="30" />\n  <Content>\n'
            '    <Spritesheets>\n      <Spritesheet Id="0" Path="conch_mjolnir_strap.png" />\n    </Spritesheets>\n'
            '    <Layers>\n      <Layer Id="0" Name="Strap" SpritesheetId="0" />\n    </Layers>\n'
            '    <Nulls />\n    <Events />\n  </Content>\n  <Animations DefaultAnimation="Hang">\n'
            + "".join(animations) + '  </Animations>\n</AnimatedActor>\n')


def place(canvas, strap, pivot, at, angle=0, stretch=1):
    """Paste `strap` with its pivot (pivot, 0) at `at`, turned `angle` degrees
    clockwise on screen and stretched along its length, as the game draws it."""
    img = strap
    if stretch != 1:
        img = img.resize((img.width, round(img.height * stretch)), Image.NEAREST)
    big = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    big.alpha_composite(img, (32 - pivot, 32))
    big = big.rotate(-angle, resample=Image.NEAREST, center=(32, 32))
    canvas.alpha_composite(big, (round(at[0]) - 32, round(at[1]) - 32))


def preview(sheet, pivots):
    hammer = Image.open(club.OUT).convert("RGBA")
    held = hammer.crop((32, 0, 64, 32))      # Idle: head left, ring at (26.6, 16)
    upright = hammer.crop((0, 64, 32, 96))   # Spin frame 2, planted: ring at (16, 4.4)
    hang = sheet.crop((0, 0, CELL, CELL))
    pulled = sheet.crop((CELL, 0, 2 * CELL, CELL))
    floor = (58, 36, 30, 255)
    frame = lambda name: sheet.crop((ORDER.index(name) * CELL, 0, (ORDER.index(name) + 1) * CELL, CELL))
    scene = Image.new("RGBA", (236, 48), floor)
    x = 4
    for name in ("Hang", "Hang1", "Hang2"):    # held, swaying
        scene.alpha_composite(held, (x, 4))
        place(scene, frame(name), pivots[name], (x + 26.6, 4 + 17.5))
        x += 36
    # planted: over the grip, behind it to one side, over it to one side
    for name, behind in (("Hang", False), ("Hang2", True), ("Hang2", False)):
        if behind:
            place(scene, frame(name), pivots[name], (x + 16, 10 + 5.5))
        scene.alpha_composite(upright, (x, 10))
        if not behind:
            place(scene, frame(name), pivots[name], (x + 16, 10 + 5.5))
        x += 34
    big = scene.resize((scene.width * 6, scene.height * 6), Image.NEAREST)
    out = Image.new("RGBA", (big.width, big.height + scene.height + 8), floor)
    out.alpha_composite(big, (0, 0))
    out.alpha_composite(scene, (0, big.height + 4))
    out.save(PREVIEW)


def main():
    sheet = Image.new("RGBA", (CELL * len(ORDER), CELL), (0, 0, 0, 0))
    pivots = {}
    for name, slope in SWAY.items():
        FRAMES[name] = sheared(FRAMES["Hang"], slope)
    for i, name in enumerate(ORDER):
        img, pivot = frame_image(FRAMES[name])
        sheet.alpha_composite(img, (i * CELL, 0))
        pivots[name] = pivot
    sheet.save(OUT)
    with open(ANM2, "w", encoding="utf-8", newline="\n") as f:
        f.write(anm2(pivots))
    os.makedirs(club.TMP, exist_ok=True)
    preview(sheet, pivots)
    print("wrote", os.path.relpath(OUT, ROOT), os.path.relpath(ANM2, ROOT), "pivots", pivots)


if __name__ == "__main__":
    main()
