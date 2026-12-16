"""Mjolnir's electric orb tears, concept C "구전" (user's pick, 2026-12-16).

Writes the runtime sheet resources/gfx/effects/conch_mjolnir_orb_tears.png: 256x128, the
vanilla tear cell layout (13 sizes, 32x32 cells, 8 a row), plain tears in rows 0-1, blood
tears in rows 2-3, so it can stand in for layer 0 of the vanilla tear and blood tear
animations; and orb_compare.png beside this file (vanilla against the orbs at 4x).

The Brimstone ball keeps its vanilla art, only white (user: "혈사구체는 그냥 흰색으로
칠해주면안되나?", "혈사구체도 색깔만 바꾸는것도 안되나?"). Its vanilla frames tint the pale
sheet red (green and blue 0), which no entity colour can undo, so
resources/gfx/effects/conch_mjolnir_ball_white.anm2 is the vanilla animation read from
extracted_resources with that tint set to white and the vanilla sheet path kept.
Run from the mod root: python docs/previews/thunder-hammer/orb_sprite.py
"""
import math, os
from PIL import Image, ImageDraw

ROOT = os.getcwd()
FX = os.path.join(ROOT, "resources", "gfx", "effects")
HERE = os.path.dirname(os.path.abspath(__file__))
SIZES = [6, 8, 9, 10, 11, 12, 13, 15, 17, 19, 21, 24, 26]   # vanilla tear diameters, sizes 1-13

def hexc(h, a=255):
    h = h.lstrip('#'); return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)
HALO, RIM, BODY, SHADE, CORE = hexc('#6aaaf8', 150), hexc('#2a52b0'), hexc('#c6e4ff'), hexc('#8cc0fa'), hexc('#ffffff')

def disc(d, size=32, bump=None):
    """Pixels of a disc of diameter d centred in a size x size cell, with unit coordinates."""
    c = size / 2 if d % 2 == 0 else size / 2 + 0.5
    r = d / 2
    reff = r - (0.35 if d <= 13 else 0.2)
    m = {}
    for y in range(size):
        for x in range(size):
            dx, dy = x + 0.5 - c, y + 0.5 - c
            rr = reff + (bump(math.atan2(dy, dx)) if bump else 0)
            if dx * dx + dy * dy <= rr * rr: m[(x, y)] = (dx / r, dy / r)
    return m

def edge(m):
    return {p for p in m if any((p[0] + ox, p[1] + oy) not in m for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)))}

def orb(img, d, size, halo, core=0.3, bump=None, halo_bump=None, alpha=1.0):
    """White-hot core, pale body shaded to the lower right, dark-blue rim, 진-blue glow round it."""
    m = disc(d, size, bump)
    big = disc(min(size - 2, d + halo), size, halo_bump)
    def put(p, col):
        a = int(col[3] * alpha)
        if a > 0: img.putpixel(p, col[:3] + (a,))
    for p in big:
        if p not in m: put(p, HALO)
    rim = edge(m)
    for p, (u, v) in m.items():
        if p in rim: put(p, RIM)
        elif (u + 0.12) ** 2 + (v + 0.12) ** 2 < core: put(p, CORE)
        elif u * 0.55 + v * 0.85 > 0.5: put(p, SHADE)
        else: put(p, BODY)

def tear_cell(d):
    img = Image.new('RGBA', (32, 32), (0, 0, 0, 0))
    orb(img, d, 32, 2 if d < 15 else 4)
    return img

def tear_sheet():
    sheet = Image.new('RGBA', (256, 128), (0, 0, 0, 0))
    for i, d in enumerate(SIZES):
        cell = tear_cell(d)
        x, y = (i % 8) * 32, (i // 8) * 32
        sheet.paste(cell, (x, y)); sheet.paste(cell, (x, y + 64))
    return sheet

def compare(tears):
    vanilla = os.path.join(ROOT, "..", "..", "extracted_resources", "resources", "gfx")
    atlas = Image.open(os.path.join(vanilla, "bulletatlas.png")).convert("RGBA")
    S = 4
    out = Image.new('RGBA', (256 * S + 40, 64 * S * 2 + 60), (60, 52, 46, 255))
    out.alpha_composite(atlas.crop((0, 0, 256, 64)).resize((256 * S, 64 * S), Image.NEAREST), (20, 20))
    out.alpha_composite(tears.crop((0, 0, 256, 64)).resize((256 * S, 64 * S), Image.NEAREST), (20, 40 + 64 * S))
    out.save(os.path.join(HERE, "orb_compare.png"))

def white_ball():
    src = os.path.join(ROOT, "..", "..", "extracted_resources", "resources", "gfx", "1000.113_brimstone ball.anm2")
    with open(src, encoding="utf-8") as f:
        text = f.read()
    red = 'RedTint="255" GreenTint="0" BlueTint="0"'
    assert red in text, "the vanilla ball's red frame tint moved"
    text = text.replace(red, 'RedTint="255" GreenTint="255" BlueTint="255"')
    sheet = 'Spritesheet Path="Effects/Effect_BrimstoneBall.png"'
    assert sheet in text, "the vanilla ball's sheet moved"
    # paths are read from the anm2's own folder, gfx/effects here
    text = text.replace(sheet, 'Spritesheet Path="effect_brimstoneball.png"')
    with open(os.path.join(FX, "conch_mjolnir_ball_white.anm2"), "w", encoding="utf-8", newline="\n") as f:
        f.write(text.replace("\r\n", "\n"))


if __name__ == "__main__":
    tears = tear_sheet()
    tears.save(os.path.join(FX, "conch_mjolnir_orb_tears.png"))
    compare(tears)
    white_ball()
    print("wrote the orb tear sheet and the white ball animation")
