"""약탈 (Plunder): an animated preview of two ways to show which item a fight
is for (user request 2026-12-02, "미리보기로 ... 둘다 보여줘"):

  A  the item flashes red and a lock drops onto it; when the enemy dies the
     lock breaks and the item goes to the player;
  B  the enemy springs out of the item in a puff of red smoke and stays
     chained to it; when the enemy dies the chain snaps and the item goes to
     the player.

Vanilla art is read in place from extracted_resources (the pedestal, The Sad
Onion, Greed, Isaac, the floor, the poof and Anima Sola's chain) and never
copied into the mod; the lock is drawn here. `python
docs/previews/plunder/reveal_preview.py` writes .tmp/plunder/reveal.gif.
"""
import math
import os
import xml.etree.ElementTree as ET

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
GFX = os.path.normpath(os.path.join(ROOT, "..", "..", "extracted_resources", "resources", "gfx"))
OUT = os.path.join(ROOT, ".tmp", "plunder")
W, H, SCALE, FRAMES = 220, 160, 3, 72

_sheets = {}


def sheet(path):
    full = os.path.join(GFX, path)
    if full not in _sheets:
        _sheets[full] = Image.open(full).convert("RGBA")
    return _sheets[full]


class Anm2:
    """The first-frame-of-each-key renderer this preview needs: no
    interpolation, scale and position per key frame."""

    def __init__(self, name):
        self.tree = ET.parse(os.path.join(GFX, name))
        root = self.tree.getroot()
        base = os.path.dirname(name)
        self.sheets = {s.get("Id"): os.path.join(base, s.get("Path")) for s in root.iter("Spritesheet")}
        self.layers = {l.get("Id"): (l.get("Name"), l.get("SpritesheetId")) for l in root.iter("Layer")}

    def frame(self, animation, index, only=None):
        anim = self.tree.getroot().find(".//Animation[@Name='%s']" % animation)
        parts = []
        for layer in anim.iter("LayerAnimation"):
            name, sid = self.layers[layer.get("LayerId")]
            if layer.get("Visible") == "false" or (only and name not in only):
                continue
            frames, t, chosen = list(layer.iter("Frame")), 0, None
            for f in frames:
                delay = int(f.get("Delay"))
                if t <= index < t + delay:
                    chosen = f
                    break
                t += delay
            if chosen is None and frames:
                chosen = frames[index % len(frames)] if not t else frames[-1]
            if chosen is None or chosen.get("Visible") == "false":
                continue
            parts.append((self.sheets[sid], chosen))
        return parts


def draw_parts(canvas, parts, at, tint=None, alpha=1.0):
    for path, f in parts:
        img = sheet(path).crop((int(float(f.get("XCrop"))), int(float(f.get("YCrop"))),
                                int(float(f.get("XCrop"))) + int(float(f.get("Width"))),
                                int(float(f.get("YCrop"))) + int(float(f.get("Height")))))
        sx, sy = float(f.get("XScale")) / 100, float(f.get("YScale")) / 100
        if sx != 1 or sy != 1:
            img = img.resize((max(1, round(img.width * abs(sx))), max(1, round(img.height * abs(sy)))), Image.NEAREST)
            if sx < 0:
                img = img.transpose(Image.FLIP_LEFT_RIGHT)
        if tint or alpha < 1:
            img = recolor(img, tint, alpha)
        x = at[0] + float(f.get("XPosition")) - float(f.get("XPivot")) * abs(sx)
        y = at[1] + float(f.get("YPosition")) - float(f.get("YPivot")) * abs(sy)
        canvas.alpha_composite(img, (round(x), round(y)))


def recolor(img, tint, alpha=1.0):
    img = img.copy()
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if tint:
                tr, tg, tb, k = tint
                r, g, b = round(r + (tr - r) * k), round(g + (tg - g) * k), round(b + (tb - b) * k)
            px[x, y] = (r, g, b, round(a * alpha))
    return img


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


def lock_image(rows=LOCK):
    img = Image.new("RGBA", (len(rows[0]), len(rows)))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                img.putpixel((x, y), LOCK_PAL[ch] + (255,))
    return img


def floor():
    img = Image.new("RGBA", (W, H), (58, 44, 36, 255))
    tex = sheet("backdrop/01_basement.png")
    for y in range(0, H, 52):
        for x in range(0, W, 52):
            img.paste(tex.crop((52, 52, 104, 104)), (x, y))
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 70))
    img.alpha_composite(shade)
    return img


PEDESTAL = Anm2("005.100_collectible.anm2")
GREED = Anm2("050.000_greed.anm2")
PLAYER = Anm2("001.000_player.anm2")
POOF = Anm2("1000.015_poof01.anm2") if os.path.exists(os.path.join(GFX, "1000.015_poof01.anm2")) else None
ITEM = sheet("items/collectibles/collectibles_001_thesadonion.png")
CHAIN = sheet("effects/anima_chain.png")

PED = (130, 96)         # the pedestal's position (the altar's middle)
ITEM_AT = (PED[0] - 16, PED[1] - 38)  # the item's top left, as the anm2's Idle places it
ALTAR = None
GREED_SPOT = (180, 70)
TOUCH, KILL = 10, 46


def ease(t):
    return 0.5 - 0.5 * math.cos(math.pi * max(0.0, min(1.0, t)))


def isaac(canvas, pos, holding=None):
    draw_parts(canvas, PLAYER.frame("WalkDown", 0, only={"body"}), pos)
    draw_parts(canvas, PLAYER.frame("HeadDown", 0, only={"head"}), pos)
    if holding is not None:
        canvas.alpha_composite(ITEM, (round(pos[0] - 16), round(pos[1] - 52 - holding)))


def player_pos(f):
    if f < TOUCH:
        k = ease(f / TOUCH)
        return (60 + (112 - 60) * k, 110)
    return (88, 120)


def greed_at(f, leap):
    """Greed's foot position, or None before it is out."""
    if f < TOUCH:
        return None
    if leap and f < TOUCH + 8:
        k = (f - TOUCH) / 8
        x = PED[0] + (GREED_SPOT[0] - PED[0]) * k
        y = (PED[1] - 30) + (GREED_SPOT[1] - (PED[1] - 30)) * k - math.sin(math.pi * k) * 36
        return (x, y)
    t = f - TOUCH
    return (GREED_SPOT[0] + math.sin(t / 6) * 14, GREED_SPOT[1] + math.cos(t / 9) * 6)


def draw_greed(canvas, pos, f, alpha=1.0, flash=0.0):
    frame = (f * 2) % 22
    tint = (255, 255, 255, flash) if flash else None
    draw_parts(canvas, GREED.frame("WalkHori", frame), pos, tint=tint, alpha=alpha)


def poof(canvas, at, age, color=(200, 40, 40)):
    if age < 0 or age > 10:
        return
    d = ImageDraw.Draw(canvas)
    for i in range(6):
        ang = i * math.pi / 3 + age * 0.2
        r = 3 + age * 2.2
        x, y = at[0] + math.cos(ang) * r, at[1] + math.sin(ang) * r * 0.7
        rad = max(1, 6 - age * 0.5)
        a = max(0, 200 - age * 18)
        d.ellipse((x - rad, y - rad, x + rad, y + rad), fill=color + (a,))


def chain(canvas, a, b, snap=None):
    """Anima Sola's chain (its 8-pixel strip of links), tinted red, laid from a
    to b along a sag; snap = updates since it broke (the pieces fall)."""
    strip = recolor(CHAIN.crop((0, 0, 8, 16)), (200, 30, 30, 0.45))
    pts = []
    steps = 9
    for i in range(steps + 1):
        k = i / steps
        pts.append((a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k + math.sin(math.pi * k) * 12))
    for i in range(steps):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
        seg = strip.rotate(-(ang - 90), resample=Image.NEAREST, expand=True)
        x, y = (x0 + x1) / 2, (y0 + y1) / 2
        alpha = 1.0
        if snap is not None:
            side = -1 if i < steps / 2 else 1
            x += side * snap * 0.8
            y += snap * snap * 0.35
            alpha = max(0.0, 1 - snap / 12)
            if alpha <= 0:
                continue
            seg = recolor(seg, None, alpha)
        canvas.alpha_composite(seg, (round(x - seg.width / 2), round(y - seg.height / 2)))


def panel(f, kind):
    c = floor()
    won = f >= KILL + 4
    pos = player_pos(f)
    taken = f >= KILL + 10
    # the pedestal
    c.alpha_composite(sheet("Items/LevelItem_001_ItemAltar.png").crop((0, 0, 32, 32)), (PED[0] - 16, PED[1] - 16))
    bob = math.sin(f / 5) * 1.5
    if not taken:
        tint = None
        if kind == "lock" and TOUCH <= f < KILL + 4:
            tint = (230, 30, 30, 0.45 + 0.25 * math.sin(f / 2.5)) if f < TOUCH + 6 else (230, 30, 30, 0.18 + 0.1 * math.sin(f / 4))
        if kind == "chain" and TOUCH <= f < KILL + 4:
            tint = (30, 20, 20, 0.45)
        shake = (math.sin(f * 2.3) * 2 if kind == "chain" and TOUCH <= f < TOUCH + 6 else 0)
        item = recolor(ITEM, tint) if tint else ITEM
        fly = 0
        if f >= KILL + 4:
            k = ease((f - KILL - 4) / 6)
            fx = ITEM_AT[0] + (pos[0] - 16 - ITEM_AT[0]) * k
            fy = ITEM_AT[1] + (pos[1] - 52 - ITEM_AT[1]) * k - math.sin(math.pi * k) * 20
            c.alpha_composite(ITEM, (round(fx), round(fy)))
        else:
            c.alpha_composite(item, (round(ITEM_AT[0] + shake), round(ITEM_AT[1] + bob)))
    # the enemy
    g = greed_at(f, kind == "chain")
    if g and f < KILL:
        if kind == "chain":
            chain(c, (ITEM_AT[0] + 16, ITEM_AT[1] + 22), (g[0], g[1] - 18))
        appear = min(1.0, (f - TOUCH) / 6) if kind == "lock" else 1.0
        draw_greed(c, g, f, alpha=appear, flash=0.8 if KILL - 2 <= f < KILL else 0.0)
    if kind == "chain" and f >= KILL:
        g2 = greed_at(KILL - 1, True)
        chain(c, (ITEM_AT[0] + 16, ITEM_AT[1] + 22), (g2[0], g2[1] - 18), snap=f - KILL)
    if g is None and kind == "chain":
        pass
    if kind == "chain":
        poof(c, (ITEM_AT[0] + 16, ITEM_AT[1] + 18), f - TOUCH)
    if f >= KILL:
        poof(c, (greed_at(KILL - 1, kind == "chain")[0], greed_at(KILL - 1, kind == "chain")[1] - 14), f - KILL,
             color=(230, 230, 230))
    # the lock
    if kind == "lock" and f >= TOUCH:
        lk = lock_image()
        lx, ly = ITEM_AT[0] + 10, ITEM_AT[1] + 26
        if f < TOUCH + 5:
            ly -= (TOUCH + 5 - f) * 7
        if KILL <= f < KILL + 4:
            lx += math.sin(f * 3) * 2
        if f < KILL + 4:
            c.alpha_composite(lk, (round(lx), round(ly)))
        else:
            age = f - KILL - 4
            if age < 12:
                left = lk.crop((0, 0, 6, lk.height))
                right = lk.crop((6, 0, lk.width, lk.height))
                a = max(0.0, 1 - age / 12)
                c.alpha_composite(recolor(left, None, a), (round(lx - age * 2), round(ly + age * age * 0.25)))
                c.alpha_composite(recolor(right, None, a), (round(lx + 6 + age * 2), round(ly + age * age * 0.3)))
    isaac(c, pos, holding=(min(1, (f - KILL - 10) / 4) * 4) if taken else None)
    return c


def label(img, text):
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, img.width, 14), fill=(0, 0, 0, 150))
    d.text((4, 2), text, fill=(255, 255, 255, 255))
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    frames = []
    for f in range(FRAMES):
        a = label(panel(f, "chain"), "B: springs out + chain")
        b = label(panel(f, "lock"), "A: lock")
        both = Image.new("RGBA", (W * 2 + 4, H), (0, 0, 0, 255))
        both.alpha_composite(a, (0, 0))
        both.alpha_composite(b, (W + 4, 0))
        frames.append(both.resize((both.width * SCALE, both.height * SCALE), Image.NEAREST).convert("RGB"))
    out = os.path.join(OUT, "reveal.gif")
    frames[0].save(out, save_all=True, append_images=frames[1:], duration=66, loop=0)
    print("wrote", out)


if __name__ == "__main__":
    main()
