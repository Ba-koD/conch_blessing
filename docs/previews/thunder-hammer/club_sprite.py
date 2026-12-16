"""Mjolnir's hammer, drawn into the bone club's sheet layout (docs/items/mjolnir.md).

The vanilla club sheet (gfx/effects/effect_boneclub.png, read in place) holds the
club in eight directions, 32x32 each, at (0|32, 0|32|64|96); the rest is the
swing's whoosh. The hammer (heavy head of worn iron, bronze strike caps, collar
and pommel, leather grip) is defined once as bevelled blocks in the Idle
direction (head left, grip right, like the club's (32,0) cell). Every direction
is rasterised from those blocks by sampling pixel centres, so the four straight
directions are exact quarter turns and the diagonals get clean 45-degree stair
edges instead of resampled pixels. Each pixel is lit from the top-left by its
block's surface normal turned into that direction, so the shading stays right
in every cell. Each cell takes the turn and offset of the vanilla club's own
cell, nudged inward where the outline would be cut.

  python docs/previews/thunder-hammer/club_sprite.py
writes resources/gfx/effects/conch_mjolnir_club.png, the item icon (the same
hammer turned head up-left, centred in its 32x32 cell) to
resources/gfx/items/collectibles/mjolnir.png, and a comparison sheet beside the
vanilla club in .tmp/mjolnir/.
"""
import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
VANILLA = os.path.join(ROOT, "..", "..", "extracted_resources", "resources", "gfx", "effects", "effect_boneclub.png")
OUT = os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_club.png")
ICON = os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "mjolnir.png")
ICON_TURN = 7   # head up-left, grip down-right
TMP = os.path.join(ROOT, ".tmp", "mjolnir")
CELLS = [(0, 0), (32, 0), (0, 32), (32, 32), (0, 64), (32, 64), (0, 96), (32, 96)]
BASE_CELL = (32, 0)

INK = (8, 0, 0, 255)
# Five tones per material, darkest to glint. The user's reference is a
# film-style Mjolnir ("이런 묠니르"), made antique ("antique한 느낌으로"): old
# silver gone warm grey, grime in the recesses, dark worn leather, no gold.
PALETTE = {
    "S": [(40, 39, 42), (78, 76, 78), (122, 119, 115), (166, 162, 153), (192, 188, 178)],  # old silver
    "W": [(38, 24, 18), (64, 42, 30), (92, 64, 46), (122, 90, 66), (146, 112, 84)],        # grip leather
    "T": [(52, 30, 22), (86, 50, 36), (118, 74, 52), (146, 100, 74), (170, 124, 96)],      # strap
}
PANEL = (30, 28, 27)            # the recessed knotwork bands, dark with grime
KNOT = (108, 104, 96)           # their raised, tarnished strands
ENGRAVE = (36, 34, 34)
CREASE = (64, 62, 62)           # where two faces of the head meet

# The hammer in the Idle direction (head left, grip right). A big block head,
# its edges cut in flat chamfers, with a recessed band of knotwork near each
# striking face; a wrapped grip a little longer than the head is wide, and a
# flat leather strap looped at its end. Each part is (material, inside(px, py),
# shape); later parts paint over earlier ones. "facet" is lit as flat chamfers,
# "solid" as a softly bevelled block, "cyl" as the round grip.
HEAD = (1.0, 5.0, 14.0, 27.0)   # x0, y0, x1, y1
CORNER = 1.6                    # the head's corner cut (a squarer cut and steeper faces were tried; the user kept this: "A가 더 나은데")
GRIP = (14.0, 14.0, 23.5, 18.0)
STRAP = (26.6, 16.0, 3.1, 2.7, 1.5, 1.1)   # centre x, y; outer rx, ry; inner rx, ry
BANDS = (9, 20)                 # the top row (y) of each three-row knotwork band, inside the crease
MEDALLION = (7.5, 16.0, 1.1, 2.4)   # (x, y, inner r, outer r): a recessed ring on the side face
# Wear on the flat side (Idle direction): pits a tone darker, a scratch a tone lighter.
PITS = {(5, 12), (9, 19), (9, 12)}
SCRATCH = {(5, 18), (6, 19)}


def head(px, py):
    x0, y0, x1, y1 = HEAD
    if not (x0 <= px < x1 and y0 <= py < y1):
        return False
    return min(px - x0, x1 - px) + min(py - y0, y1 - py) >= CORNER


def head_edges(px, py):
    """Distance to the nearer side edge and to the nearer striking-face edge of
    the head, and which way each faces (-1 left or up, +1 right or down)."""
    x0, y0, x1, y1 = HEAD
    dl, dr, dt, db = px - x0, x1 - px, py - y0, y1 - py
    return min(dl, dr), min(dt, db), (-1 if dl < dr else 1), (-1 if dt < db else 1)


def mitre(px, py):
    """On a corner's diagonal, where two chamfers meet (user: the corners drawn
    over the planted hammer, "그부분 각졌으면좋겠다")."""
    dx, dy, _, _ = head_edges(px, py)
    return dx < FACET and dy < FACET and abs(dx - dy) < 0.5


def box(x0, y0, x1, y1):
    return lambda px, py: x0 <= px < x1 and y0 <= py < y1


def strap(px, py):
    cx, cy, ox, oy, ix, iy = STRAP
    u, v = (px - cx) / ox, (py - cy) / oy
    a, b = (px - cx) / ix, (py - cy) / iy
    return u * u + v * v < 1 and a * a + b * b >= 1 and px >= GRIP[2] - 0.5


PARTS = [
    ("T", strap, "solid"),
    ("S", head, "facet"),
    ("W", box(*GRIP), "cyl"),
]
GRIP_Y = (GRIP[1], GRIP[3])
CUT = set()
CENTRE = 16.0
LIGHT = (-0.55, -0.75, 0.95)    # from the top-left, as Isaac's sprites are lit
BEVEL = 1.6                     # how far in from an edge the surface turns away
FACET = 2.6                     # the width of the head's chamfers (three pixels)
FACET_TILT = 1.0                # how steeply the chamfers turn away (1 = 45 degrees)


def turn(px, py, k):
    """Turn a point about the cell centre by k x 45 degrees, counter-clockwise on screen."""
    a = math.radians(45 * k)
    dx, dy = px - CENTRE, py - CENTRE
    return CENTRE + dx * math.cos(a) + dy * math.sin(a), CENTRE - dx * math.sin(a) + dy * math.cos(a)


def turn_dir(dx, dy, k):
    a = math.radians(45 * k)
    return dx * math.cos(a) + dy * math.sin(a), -dx * math.sin(a) + dy * math.cos(a)


def part_at(px, py):
    if (math.floor(px), math.floor(py)) in CUT:
        return None
    hit = None
    for part in PARTS:
        if part[1](px, py):
            hit = part
    return hit


def material_at(px, py):
    part = part_at(px, py)
    return part and part[0]


RING = [(math.cos(2 * math.pi * i / 16), math.sin(2 * math.pi * i / 16)) for i in range(16)]


def outward(inside, px, py, radius):
    """The direction of the outside from a point (sampled around it), and how much of it there is."""
    nx = ny = 0.0
    hits = 0
    for cx, cy in RING:
        if not inside(px + cx * radius, py + cy * radius):
            nx, ny, hits = nx + cx, ny + cy, hits + 1
    return nx, ny, hits


def normal(part, px, py):
    """The surface normal (object space) of a part at a point."""
    mat, inside, shape = part
    if shape == "cyl":
        t = (py - sum(GRIP_Y) / 2) / ((GRIP_Y[1] - GRIP_Y[0]) / 2)
        t = max(-0.95, min(0.95, t))
        return 0.0, t, math.sqrt(1 - t * t)
    if shape == "facet":
        # Within FACET of the head's edges the surface is a flat chamfer facing
        # out from the nearer edge, so each corner splits on its exact diagonal
        # like a picture frame's mitre.
        dx, dy, sx, sy = head_edges(px, py)
        if min(dx, dy) >= FACET:
            return 0.0, 0.0, 1.0
        if dx < dy:
            return sx * FACET_TILT, 0.0, 1.0
        return 0.0, sy * FACET_TILT, 1.0
    nx = ny = 0.0
    for radius in (BEVEL * 0.5, BEVEL):
        ox, oy, _ = outward(inside, px, py, radius)
        nx, ny = nx + ox, ny + oy
    k = 3.0 / (2 * len(RING))
    return nx * k, ny * k, 1.0


def bounds(inside):
    pts = [(x / 4, y / 4) for y in range(0, 128) for x in range(0, 128) if inside(x / 4, y / 4)]
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, max(max(xs) - min(xs), max(ys) - min(ys)) / 2


CENTRES = {}


def decoration(part, px, py):
    """What is cut into the head's flat side face at a point, if anything."""
    if part[2] != "facet":
        return None
    if mitre(px, py):
        return "M"
    if min(head_edges(px, py)[:2]) < FACET:
        return None   # the chamfers stay plain
    cell = (math.floor(px), math.floor(py))
    for top in BANDS:
        row = cell[1] - top
        if 0 <= row < 3:
            # Two strands crossing in a zigzag on the dark recess.
            lit = (row == 0 and cell[0] % 4 == 0) or (row == 1 and cell[0] % 2 == 1) or (row == 2 and cell[0] % 4 == 2)
            return "N" if lit else "P"
    if MEDALLION:
        mx, my, r0, r1 = MEDALLION
        if r0 <= math.hypot(px - mx, py - my) < r1:
            return "E"
    if cell in PITS:
        return "pit"
    if cell in SCRATCH:
        return "scratch"
    return None


def rasterise(k, dx, dy, margin=0):
    """The hammer turned k x 45 degrees and shifted, sampled at pixel centres
    (margin widens the sampled area past the cell, to find what a cell would cut).
    Each pixel gets (material, light, facet, head): light is the lit normal in
    screen space, facet whether it lies on one of the head's chamfers, head
    whether it belongs to the head."""
    m = {}
    lx, ly, lz = LIGHT
    ln = math.sqrt(lx * lx + ly * ly + lz * lz)
    for y in range(-margin, 32 + margin):
        for x in range(-margin, 32 + margin):
            sx, sy = turn(x + 0.5 - dx, y + 0.5 - dy, -k)   # back into the Idle direction
            part = part_at(sx, sy)
            if not part:
                continue
            mat = part[0]
            nx, ny, nz = normal(part, sx, sy)
            nx, ny = turn_dir(nx, ny, k)
            n = math.sqrt(nx * nx + ny * ny + nz * nz)
            lit = (nx * lx + ny * ly + nz * lz) / (n * ln)
            # Across each part the side away from the light is a little darker.
            if part[1] not in CENTRES:
                CENTRES[part[1]] = bounds(part[1])
            bx, by, size = CENTRES[part[1]]
            cx, cy = turn(bx, by, k)
            lit += 0.22 * (((x + 0.5 - dx) - cx) * lx + ((y + 0.5 - dy) - cy) * ly) / (size * ln)
            cell = (math.floor(sx), math.floor(sy))
            mark = decoration(part, sx, sy)
            if mark:
                mat = mark
            elif part[2] == "cyl" and (cell[0] - math.floor(abs(sy - sum(GRIP_Y) / 2))) % 3 == 0:
                mat = "K"   # the wrap: chevron seams every third pixel
            elif part[2] == "cyl" and sx >= GRIP[2] - 1.5:
                mat = "K"   # a dark binding where the strap is tied on
            facet = (round(nx, 3), round(ny, 3)) if part[2] == "facet" and (nx, ny) != (0.0, 0.0) else None
            if mat == "M":
                facet = "mitre"
            m[(x, y)] = (mat, lit, facet, part[2] == "facet")
    return m


TONES = (0.38, 0.62, 0.84, 0.97)   # light thresholds between the five tones


def tone_of(lit):
    for i, t in enumerate(TONES):
        if lit < t:
            return i
    return 4


def paint(m):
    """Material grid to RGBA: a near-black outline around the shape (heavier on the
    lower and right edges), then each pixel's tone from its lit normal."""
    img = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    p = img.load()
    inside = set(m)
    ok = lambda q: 0 <= q[0] < 32 and 0 <= q[1] < 32
    for (x, y) in inside:
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                q = (x + ox, y + oy)
                if q not in inside and ok(q):
                    p[q] = INK
    for (x, y) in inside:
        for q in ((x + 2, y), (x, y + 2), (x + 1, y + 2), (x + 2, y + 1)):
            if q not in inside and ok(q) and p[q][3] == 0:
                near = [(q[0] - 1, q[1]), (q[0], q[1] - 1)]
                if any(n in inside or p[n][3] for n in near if ok(n)):
                    p[q] = INK
    # Where the head's flat side meets a chamfer, a crease line on the flat side
    # (user: "평면에서 꺾이는부분에 구분선을 적으면 더 자연스럽지않을까").
    # Where two chamfers meet at a corner: the mitre line ("M").
    crease = set()
    for (x, y), (c, lit, facet, head) in m.items():
        if c == "M":
            crease.add((x, y))
        elif head and not facet:
            for q in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if q in m and m[q][2]:
                    crease.add((x, y))
    for (x, y), (c, lit, facet, head) in m.items():
        if not ok((x, y)):
            continue
        if (x, y) in crease:
            p[x, y] = CREASE + (255,)
            continue
        if c == "K":
            p[x, y] = PALETTE["W"][max(0, tone_of(lit) - 2)] + (255,)
        elif c == "P":
            p[x, y] = PANEL + (255,)
        elif c == "N":
            p[x, y] = KNOT + (255,)
        elif c == "E":
            p[x, y] = ENGRAVE + (255,)
        elif c in ("pit", "scratch"):
            tone = max(0, min(4, tone_of(lit) + (-1 if c == "pit" else 1)))
            p[x, y] = PALETTE["S"][tone] + (255,)
        else:
            tone = tone_of(lit)
            if tone == 4 and c != "S" and (x + y) % 2:
                tone = 3   # iron and leather glint only in specks
            p[x, y] = PALETTE[c][tone] + (255,)
    return img


# The swing's whoosh, drawn into the sheet cells the club's animation file crops
# for its second layer (frames 1-8 of Swing and SwingDown); in game the swing's
# hitbox draws that layer, so the hammer gets a swing of its own (user: "휘두르는
# 이펙트는 따로 만드는게 나을지도"). It is lightning left along the swing's path
# (user: "휘두르는 경로대로 번개가 생성되고 생성된 순서대로 번개가 사라지는거"): the
# bolt grows behind the hammer as it sweeps, newest and brightest at the hammer,
# and dies away from its oldest end, thinning and breaking up first, in 진's
# lightning lightened (user: "연한색으로 밝게"). Each frame is (crop x, y, w, h,
# pivot x, y, position y) from the animation file, then the swing's circle in
# root space (centre, radius; the vanilla whoosh's own per frame, so it follows
# the club), and the lit stretch of the path from its oldest end to its newest
# (degrees, clockwise from the right, so -90 is up at the grip), and sparks.
WHOOSH = [
    ((64, 0, 64, 32, 32, 5, 0), (0, 10), 14, -95, -20, 0),
    ((64, 32, 64, 32, 32, 5, 0), (0, 10), 15, -95, 50, 0),
    ((64, 64, 64, 32, 32, 5, 0), (0, 10), 16, -75, 140, 1),
    ((64, 96, 64, 48, 32, 5, 0), (0, 12), 19, -25, 195, 2),
    ((64, 144, 64, 48, 32, 5, 8), (0, 18), 20, 45, 195, 2),
    ((0, 128, 64, 32, 32, 0, 10), (0, 19), 20, 105, 195, 2),
    ((0, 160, 64, 32, 32, 0, 11), (0, 18), 20, 150, 195, 2),
    ((0, 192, 64, 32, 32, 0, 12), (0, 18), 20, 178, 195, 3),
]
SWING_END = 195          # where the hammer stops: the path's newest end once the sweep is done
W_CORE = (255, 255, 255, 255)
W_LIGHT = (214, 242, 255, 255)
W_GLOW = (150, 205, 255, 255)
W_HAZE = (110, 175, 250, 150)


def _rand(seed):
    x = math.sin(seed * 12.9898 + 78.233) * 43758.5453
    return x - math.floor(x)


def _bolt(cx, cy, radius, tail, head, seed, inset, zig, step=21.0):
    """A jagged line along the arc from its oldest end to its newest: (x, y,
    freshness) points, freshness 0 at the oldest end and 1 at the newest."""
    points = []
    n = max(2, int(round((head - tail) / step)))
    for i in range(n + 1):
        t = i / n
        r = radius - inset
        if 0 < i < n:
            # kinks alternate in and out, so the line zigzags sharply
            r += (1 if (i + seed) % 2 else -1) * zig * (0.4 + 1.0 * _rand(seed + i * 7.31))
        a = math.radians(tail + (head - tail) * t + ((_rand(seed + i * 3.7) - 0.5) * step * 0.7 if 0 < i < n else 0))
        points.append((cx + math.cos(a) * r, cy + math.sin(a) * r, t))
    return points


def _seg_dist(px, py, a, b):
    ax, ay, ak = a
    bx, by, bk = b
    dx, dy = bx - ax, by - ay
    length = dx * dx + dy * dy
    u = 0 if length == 0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / length))
    x, y = ax + dx * u, ay + dy * u
    return math.hypot(px - x, py - y), ak + (bk - ak) * u


def _paint(p, w, h, strands):
    """strands: (points, width scale, keep-segment test). Lights each pixel by
    its nearest strand: white core, light, glow, then a faint haze; the fresher
    the stretch, the wider."""
    for y in range(h):
        for x in range(w):
            px, py = x + 0.5, y + 0.5
            best = None
            for points, scale, keep in strands:
                for i in range(1, len(points)):
                    if not keep(i, points[i][2]):
                        continue
                    d, k = _seg_dist(px, py, points[i - 1], points[i])
                    width = scale * (0.5 + 0.5 * k)
                    v = d / width
                    if best is None or v < best:
                        best = v
            if best is None:
                continue
            if best < 0.75:
                p[x, y] = W_CORE
            elif best < 1.5:
                p[x, y] = W_LIGHT
            elif best < 2.2:
                p[x, y] = W_GLOW
            elif best < 2.6:
                p[x, y] = W_HAZE


def whoosh_frame(frame, index):
    (cx0, cy0, w, h, pvx, pvy, posy), (rx, ry), radius, tail, head, sparks = frame
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    p = img.load()
    cx, cy = rx + pvx, ry + pvy - posy           # root -> crop: local = root + pivot - position
    seed = 101 + index * 17                      # a new crackle every frame
    done = head >= SWING_END                     # the hammer has stopped: the bolt only dies away
    # the oldest stretch thins and breaks up as it goes
    broken = lambda i, k, s=seed: k > 0.3 or _rand(s + i * 5.1) > 0.45
    main = _bolt(cx, cy, radius, tail, head, seed, 2.5, 2.2)
    strands = [(main, 0.75 if done else 1.0, broken)]
    if head - tail > 60:
        # a fainter strand inside, along the freshest part
        inner = _bolt(cx, cy, radius, tail + (head - tail) * 0.45, head, seed + 51, 6.5, 1.6)
        strands.append((inner, 0.45, lambda i, k, s=seed: _rand(s + 90 + i) > 0.3))
    if not done:
        # forks off the newest stretch, flicking outward
        for f in range(2 if head - tail > 90 else 1):
            i = max(1, len(main) - 2 - f * 2)
            x, y, k = main[i]
            a = math.atan2(y - cy, x - cx) + (0.45 if f % 2 else -0.3)
            tip = (x + math.cos(a) * 5, y + math.sin(a) * 5, k * 0.3)
            mid = ((x + tip[0]) / 2 + (_rand(seed + f) - 0.5) * 2, (y + tip[1]) / 2 + (_rand(seed + f + 9) - 0.5) * 2, k * 0.6)
            strands.append(([(x, y, k * 0.8), mid, tip], 0.6, lambda i, k: True))
    _paint(p, w, h, strands)
    # sparks: little three-pixel zigzags of current flying off where the bolt was
    for i in range(sparks):
        a = math.radians(tail + (head - tail) * (i + 0.5) / max(1, sparks) + (index * 37 % 11) - 5)
        ox, oy = math.cos(a), math.sin(a)
        sx, sy = -oy, ox
        side = 1 if (i + index) % 2 else -1
        r0 = radius + (i + index) % 2
        for step, wiggle in ((0, 0), (1, side), (2, 0)):
            x = int(round(cx + ox * (r0 + step * 1.4) + sx * wiggle))
            y = int(round(cy + oy * (r0 + step * 1.4) + sy * wiggle))
            if 0 <= x < w and 0 <= y < h:
                p[x, y] = W_LIGHT if step < 2 else W_GLOW
    return img


def draw_whoosh(sheet):
    for index, frame in enumerate(WHOOSH):
        x, y, w, h = frame[0][:4]
        sheet.alpha_composite(whoosh_frame(frame, index), (x, y))


def mask(img):
    return {(x, y) for y in range(img.height) for x in range(img.width) if img.getpixel((x, y))[3]}


def fit(base, target):
    """The turn (k x 45) and shift that best lay the vanilla club's Idle cell on another cell."""
    best = None
    s = 8
    for k in range(8):
        big = Image.new("L", (32 * s, 32 * s), 0)
        px = big.load()
        for (x, y) in base:
            for yy in range(y * s, y * s + s):
                for xx in range(x * s, x * s + s):
                    px[xx, yy] = 1
        big = big.rotate(45 * k, resample=Image.NEAREST, center=(16 * s, 16 * s))
        px = big.load()
        turned = set()
        for y in range(32):
            for x in range(32):
                if sum(px[xx, yy] for yy in range(y * s, y * s + s) for xx in range(x * s, x * s + s)) * 2 >= s * s:
                    turned.add((x, y))
        for dx in range(-8, 9):
            for dy in range(-8, 9):
                moved = {(x + dx, y + dy) for (x, y) in turned}
                score = len(moved & target) / max(1, len(moved | target))
                if best is None or score > best[0]:
                    best = (score, k, dx, dy)
    return best


def main():
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    vanilla = Image.open(VANILLA).convert("RGBA")
    cell = lambda img, c: img.crop((c[0], c[1], c[0] + 32, c[1] + 32))
    base = mask(cell(vanilla, BASE_CELL))
    sheet = Image.new("RGBA", vanilla.size, (0, 0, 0, 0))
    for c in CELLS:
        score, k, dx, dy = fit(base, mask(cell(vanilla, c)))
        # Nudge the hammer back inside the cell where its outline would be cut:
        # the outline reaches two pixels past the shape on the lower and right
        # edges and one on the upper and left.
        pts = rasterise(k, dx, dy, margin=8)
        xs, ys = [x for x, _ in pts], [y for _, y in pts]
        nx = max(0, 1 - min(xs)) - max(0, max(xs) - 29)
        ny = max(0, 1 - min(ys)) - max(0, max(ys) - 29)
        dx, dy = dx + nx, dy + ny
        print("cell %s: turn %d x 45, shift %d,%d (fit %.2f, nudged %d,%d)" % (c, k, dx, dy, score, nx, ny))
        sheet.alpha_composite(paint(rasterise(k, dx, dy)), c)
    draw_whoosh(sheet)
    sheet.save(OUT)
    print("wrote", os.path.relpath(OUT, ROOT))
    # The icon: centre the turned hammer, outline included (one pixel up and
    # left of the shape, two down and right).
    pts = rasterise(ICON_TURN, 0, 0, margin=8)
    xs, ys = [x for x, _ in pts], [y for _, y in pts]
    dx = round((31 - (max(xs) + 2) - (min(xs) - 1)) / 2)
    dy = round((31 - (max(ys) + 2) - (min(ys) - 1)) / 2)
    paint(rasterise(ICON_TURN, dx, dy)).save(ICON)
    print("wrote", os.path.relpath(ICON, ROOT))
    # comparison: vanilla club, the first draft B (if kept in .tmp) and this sheet,
    # eight cells at 8x and at 1x on a floor colour
    floor = (64, 48, 40, 255)
    rows = [("vanilla club", vanilla)]
    rows.append(("film-style head", sheet))
    z = 8
    w = 8 * 32 * z + 9 * 8 + 8 * 34
    h = len(rows) * (32 * z + 30)
    comp = Image.new("RGBA", (w, h), (24, 22, 26, 255))
    d = ImageDraw.Draw(comp)
    for r, (label, img) in enumerate(rows):
        y0 = r * (32 * z + 30)
        d.text((8, y0 + 4), label, fill=(230, 230, 230, 255))
        for i, c in enumerate(CELLS):
            tile = Image.new("RGBA", (32, 32), floor)
            tile.alpha_composite(cell(img, c))
            x0 = 8 + i * (32 * z + 8)
            comp.alpha_composite(tile.resize((32 * z, 32 * z), Image.NEAREST), (x0, y0 + 22))
            comp.alpha_composite(tile, (8 + 8 * (32 * z + 8) + i * 34, y0 + 22))
    comp.save(os.path.join(TMP, "compare.png"))
    print("wrote .tmp/mjolnir/compare.png")


if __name__ == "__main__":
    main()
