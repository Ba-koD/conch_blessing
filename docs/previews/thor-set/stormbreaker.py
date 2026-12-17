"""Stormbreaker concept drafts for the Thor set (docs/systems/thor_set.md).

The hammer Mjolnir turns into with the Thor set, drawn the way Mjolnir's club
sheet is (`docs/previews/thunder-hammer/club_sprite.py`): parts defined once in
the Idle direction (head left, grip right), lit per pixel by their surface
normal, rasterised into every cell of the vanilla bone club's sheet layout.
That module is loaded and its parts swapped per draft, so the drafts share
Mjolnir's lighting, outline and cell fitting exactly.

Drafts (our own Norse designs, never the film's):
  S1  axe-hammer: a narrow hammer block over a bearded axe blade, long haft
  S2  awakened Mjolnir: Mjolnir's own sheet in storm steel, its knotwork lit blue
  S3  Mjolnir's head cut short over a bearded blade
  S4  the user's reference in its proportions: hammer, bark-wrapped hub, broad blade
  S5  S4 with a lightning inlay in the blade and the hammer's rings lit blue
S1-S3 came before the reference; the look preview shows M0, S4 and S5.

  python docs/previews/thor-set/stormbreaker.py
writes .tmp/thor-set/stormbreaker_<draft>.png (full sheets) and
.tmp/thor-set/stormbreaker_compare.png (Idle cell and icon turn at 8x and 1x).

  python docs/previews/thor-set/stormbreaker.py --install
writes the picked S5 into the game: Mjolnir's runtime club sheet with its
hammer cells (the 64x128 top left) replaced, the whoosh kept, as
resources/gfx/effects/conch_mjolnir_storm.png (the Idle sheet, its blade
leading the counter-clockwise swings) and conch_mjolnir_storm_cw.png (the
head turned over, leading the clockwise ones).
"""
import importlib.util
import math
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
TMP = os.path.join(ROOT, ".tmp", "thor-set")
MJOLNIR_SHEET = os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_club.png")

_spec = importlib.util.spec_from_file_location(
    "club_sprite", os.path.join(HERE, "..", "thunder-hammer", "club_sprite.py"))
cs = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(cs)

STEEL = [(28, 32, 42), (54, 62, 80), (92, 104, 126), (140, 154, 174), (190, 204, 220)]
EDGE = [(112, 130, 152), (156, 174, 196), (198, 212, 228), (228, 238, 248), (248, 252, 255)]
WOOD = [(40, 26, 18), (68, 45, 30), (100, 70, 47), (132, 96, 67), (156, 118, 86)]
RUNE = [(70, 160, 236), (98, 196, 255), (150, 224, 255), (198, 240, 255), (236, 250, 255)]


def snapshot():
    names = ("PARTS", "PALETTE", "HEAD", "GRIP", "GRIP_Y", "STRAP", "decoration", "CORNER", "normal")
    return {n: getattr(cs, n) for n in names}


ORIGINAL = snapshot()


def restore():
    for n, v in ORIGINAL.items():
        setattr(cs, n, v)
    cs.CENTRES.clear()


def bearded(top, left0, right0, bottom, lean_left, lean_right, belly):
    """A bearded axe blade hanging below the head: its sides flare out as it
    goes down, more toward the haft (right) than away from it, and its cutting
    edge at the bottom bulges down in the middle."""
    def inside(px, py):
        if py < top:
            return False
        t = py - top
        x0, x1 = left0 - t * lean_left, right0 + t * lean_right
        if not (x0 <= px < x1):
            return False
        mid, half = (x0 + x1) / 2, max(0.5, (x1 - x0) / 2)
        u = (px - mid) / half
        return py < bottom - belly * u * u
    return inside


def edge_band(blade, depth):
    """Pixels of the blade within depth of its lower boundary: the honed edge."""
    def on(px, py):
        return blade(px, py) and not blade(px, py + depth)
    return on


def draft_s1():
    cs.HEAD = (4.0, 2.0, 12.0, 15.0)
    cs.GRIP = (18.0, 14.5, 25.0, 17.5)
    cs.GRIP_Y = (14.5, 17.5)
    cs.STRAP = (27.3, 16.0, 2.4, 2.3, 1.2, 1.0)
    blade = bearded(14.0, 3.5, 12.0, 30.0, 0.30, 0.55, 2.2)
    honed = edge_band(blade, 2.0)
    haft = cs.box(11.0, 14.5, 19.0, 17.5)
    cs.PARTS = [
        ("T", cs.strap, "solid"),
        ("H", haft, "solid"),
        ("S", blade, "solid"),
        ("S", cs.head, "facet"),
        ("W", cs.box(*cs.GRIP), "cyl"),
    ]
    cs.PALETTE = dict(ORIGINAL["PALETTE"], S=STEEL, X=EDGE, H=WOOD, R=RUNE)
    runes_head = {(7, 5), (8, 6), (7, 7), (8, 8), (7, 9), (8, 10), (7, 11)}
    runes_blade = {(7, 19), (8, 20), (9, 19), (8, 22), (8, 23)}

    def decoration(part, px, py):
        cell = (math.floor(px), math.floor(py))
        if part[2] == "facet":
            if cs.mitre(px, py):
                return "M"
            if min(cs.head_edges(px, py)[:2]) >= cs.FACET and cell in runes_head:
                return "R"
            return None
        if part[1] is blade:
            if honed(px, py):
                return "X"
            if cell in runes_blade:
                return "R"
        return None
    cs.decoration = decoration


def draft_s3():
    cs.HEAD = (1.0, 2.0, 14.0, 16.0)
    cs.GRIP = (14.0, 14.0, 23.5, 18.0)
    cs.GRIP_Y = (14.0, 18.0)
    blade = bearded(15.0, 2.5, 13.0, 30.0, 0.25, 0.60, 2.0)
    honed = edge_band(blade, 2.0)
    cs.PARTS = [
        ("T", cs.strap, "solid"),
        ("S", blade, "solid"),
        ("S", cs.head, "facet"),
        ("W", cs.box(*cs.GRIP), "cyl"),
    ]
    cs.PALETTE = dict(ORIGINAL["PALETTE"], S=STEEL, X=EDGE, R=RUNE)
    old = ORIGINAL["decoration"]

    def decoration(part, px, py):
        if part[1] is blade:
            return "X" if honed(px, py) else None
        mark = old(part, px, py)
        if mark == "N":
            return "R"     # the knotwork's raised strands glow
        if mark in ("pit", "scratch") or (mark == "E" and math.floor(py) > 15):
            return None
        return mark
    cs.decoration = decoration
    cs.BANDS_SAVED = cs.BANDS
    cs.BANDS = (6,)
    cs.MEDALLION_SAVED = cs.MEDALLION
    cs.MEDALLION = (7.5, 11.0, 1.1, 2.4)


HAMMER_STEEL = [(30, 31, 38), (58, 61, 71), (92, 96, 108), (134, 139, 152), (180, 185, 197)]
BLADE_STEEL = [(46, 49, 60), (86, 91, 106), (132, 138, 154), (178, 184, 199), (222, 228, 238)]
BARK = [(34, 20, 16), (58, 35, 26), (86, 54, 40), (112, 75, 56), (136, 95, 72)]
BARK_DARK = [(22, 13, 10), (40, 24, 18), (60, 37, 27), (80, 51, 37), (98, 65, 48)]


def poly(points):
    """Inside test for a polygon of (x, y) points (even-odd rule)."""
    def inside(px, py):
        hit = False
        for i in range(len(points)):
            (x0, y0), (x1, y1) = points[i], points[(i + 1) % len(points)]
            if (y0 > py) != (y1 > py) and px < x0 + (py - y0) * (x1 - x0) / (y1 - y0):
                hit = not hit
        return hit
    return inside


def bend(p0, p1, p2, n=6):
    """Points along a quadratic curve from p0 (left out) to p2, pulled toward p1."""
    out = []
    for i in range(1, n + 1):
        t = i / n
        out.append(((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
                    (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]))
    return out


def near_line(pts, width):
    def on(px, py):
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            vx, vy = x1 - x0, y1 - y0
            t = max(0.0, min(1.0, ((px - x0) * vx + (py - y0) * vy) / (vx * vx + vy * vy)))
            if math.hypot(px - x0 - vx * t, py - y0 - vy * t) < width:
                return True
        return False
    return on


# The user's reference ("이렇게 생김 스톰브레이커", the film's axe-hammer),
# "날쪽이 좀 간지나야함 비율 잘 맞추고" and, as the blade's back came out flat,
# "원본 굴곡으로 뼈대잡고 그이후에 도트로 다듬으면될듯": the reference's outline
# as the skeleton, our own pixels drawn over it. In the Idle direction the head
# stands on the left (axis x 9), the haft runs right: the hammer on top (so the
# icon turn puts its face up-right and the blade down-left, as in the
# reference), a root-wrapped socket, and the blade below.
#
# Proportions, after "날이 더 커야하지않나? 뒷부분 망치? 부분이 좀 많이 큰느낌",
# "뭉툭한부분이랑 날부분이 모이는부분이 좁혀져있고 날 크기에 비해서 뭉툭한
# 부분이 날씬해서 밸런스가 맞아보이거든 그리고 손잡이부분이 많이 긴편" and
# "뭉툭한게 너무 일자인데":
#   - the blade, L from the socket to the middle of its edge: shoulders 0.4 L
#     each side beside the wrap, straight sides spreading to horns 0.8 L each
#     side at 0.6 L out, the edge a broad arc between them;
#   - the hammer slim beside it, wider at its face than at the socket;
#   - the socket narrow, wrapped by roots; the haft long, thick at the head.
# Detail from the front view ("약간 이런느낌으로 손잡이 도끼날 디테일좀 살려봐"):
# see `decoration` in draft_storm.
AXIS = 9.0
L = 10.6                            # the blade, from the waist to the middle of its edge
NECK_Y = 17.4                       # where the blade leaves the waist
TIP_Y = NECK_Y + 0.6 * L
EDGE_Y = NECK_Y + L
TIP = 8.5                           # the horns each side of the axis (the cell's room)
NECK = 1.6                          # the socket in the wrap: hammer and blade meet narrow
SHOULDER = 4.2                      # the blade's base beside the wrap
# Each horn's point past the side: out and a little toward the edge, along
# the corner's own line (pointing it up toward the haft read as a curl, user:
# "뾰족한게아니라 오히려 말려들어간거같은데").
HORN_OUT, HORN_UP = 1.1, -0.6


def blade_points():
    """The front view (user: "약간 이런느낌으로 손잡이 도끼날 디테일좀 살려봐"):
    a fan whose straight sides spread from shoulders beside the wrap to the
    horns, its edge a broad arc."""
    a, t = AXIS, TIP
    # The horns cut sharp (user: "부채꼴 끝날 날카롭게 깎아줘"): the side runs
    # straight nearly to the corner, then on out to a point, and the edge
    # leaves it steeply, so the corner narrows to a spike instead of the blunt
    # rounded corner of a plain fan.
    horn = (a + t + HORN_OUT, TIP_Y - HORN_UP)
    right = ([(a + NECK, 14.0), (a + NECK, NECK_Y - 0.5), (a + SHOULDER, NECK_Y),
              (a + t - 1.0, TIP_Y - 0.2), horn]
             + bend(horn, (a + t - 0.4, TIP_Y + 2.2), (a + 0.62 * t, EDGE_Y - 0.5), 3)
             + bend((a + 0.62 * t, EDGE_Y - 0.5), (a + 0.3 * t, EDGE_Y + 0.1), (a, EDGE_Y), 3))
    left = [(2 * a - x, y) for (x, y) in reversed(right)]
    return right + left[1:]


BLADE_PTS = blade_points()
BLADE = poly(BLADE_PTS)
# The hammer: slim beside the blade (user: "날 크기에 비해서 뭉툭한 부분이
# 날씬해서 밸런스가 맞아"), a long octagonal block tapering to the waist.
HAMMER_TOP, HAMMER_END = 4.4, 13.4
# Wide at its face, it narrows clearly to the waist (user: "뭉툭한게 너무
# 일자인데"), the face's corners chamfered.
HAMMER_HALF = lambda py: (3.0 + (py - HAMMER_TOP) / 1.2 * 1.1 if py < HAMMER_TOP + 1.2
                          else 4.1 - (py - HAMMER_TOP - 1.2) / (HAMMER_END - HAMMER_TOP - 1.2) * 1.6)
HAMMER = lambda px, py: HAMMER_TOP <= py < HAMMER_END and abs(px - AXIS) < HAMMER_HALF(py)
# The waist: a narrow socket the haft's roots wrap.
HUB = poly([(AXIS - 2.3, 12.4), (AXIS + 2.3, 12.4), (AXIS + 3.1, 13.2), (AXIS + 3.1, 17.2),
            (AXIS + 2.3, 18.0), (AXIS - 2.3, 18.0), (AXIS - 3.1, 17.2), (AXIS - 3.1, 13.2)])
HAFT_Y = lambda px: 15.2 + max(0.0, px - 17.0) * 0.12
# A bundle of roots, thick at the head and thinner toward the hand.
HAFT_HALF = lambda px: 1.85 - max(0.0, min(1.0, (px - 12.0) / 14.0)) * 0.45
HAFT = lambda px, py: 11.0 <= px < 27.2 and abs(py - HAFT_Y(px)) < HAFT_HALF(px)
KNOB = lambda px, py: ((px - 27.8) / 2.0) ** 2 + ((py - HAFT_Y(27.8)) / 2.1) ** 2 < 1
# Roots of the haft's bark gripping the head past the hub.
ROOTS = near_line([(AXIS - 1.8, 13.0), (AXIS - 1.6, 11.0)], 0.45)
ROOTS2 = near_line([(AXIS + 1.7, 13.0), (AXIS + 1.2, 10.4)], 0.45)
ROOTS3 = near_line([(AXIS - 1.6, 17.6), (AXIS - 2.0, 19.4)], 0.45)
ROOTS4 = near_line([(AXIS + 1.8, 17.6), (AXIS + 2.6, 19.2)], 0.45)
# The lightning inlay runs down the blade's spine, as the reference's engraved
# channel does.
INLAY = near_line([(AXIS, 18.2), (AXIS + 1.1, 20.6), (AXIS - 0.9, 22.6), (AXIS + 0.7, 25.0)], 0.62)


def pit(px, py):
    """The hammered panels' pits: a fixed scatter, about one pixel in five."""
    x = math.sin(math.floor(px) * 12.9898 + math.floor(py) * 78.233) * 43758.5453
    return x - math.floor(x) < 0.2
OCT = {}


def side_inset(px, py):
    """How far a blade point lies in from the nearer flared side (in half pixels, up to 4 px)."""
    for i in range(1, 9):
        if not BLADE(px - i * 0.5, py) or not BLADE(px + i * 0.5, py):
            return i * 0.5
    return 9.0


def blade_depth(px, py):
    """How far a blade point lies above the cutting edge (in half pixels, up to 4 px)."""
    for i in range(1, 9):
        if not BLADE(px, py + i * 0.5):
            return i * 0.5
    return 9.0


# The club swings both ways: the vanilla Swing and SwingDown2 turn it
# counter-clockwise (its cells' turns 0, 1, 2, 3, 4), Swing2, SwingDown and
# Spin clockwise (4, 3, 2, 1, 0). The Idle sheet's blade (below the haft) leads
# the counter-clockwise ones; the flipped sheet mirrors the head across the
# haft's line so the blade leads the clockwise ones too (user: "날 항상
# 휘두르는 방향대로하는거지?"). The haft and its knob stay where they are, so
# the hand holds the same point in both sheets.
FLIP_Y = 15.1
FLIPPED = {}


def flipped(inside):
    def turned_over(px, py):
        return inside(px, 2 * FLIP_Y - py)
    FLIPPED[turned_over] = inside
    return turned_over


def storm_normal(part, px, py):
    """The hammer is an octagonal prism along the head: flat front, two
    side facets turned well away. The blade is a flat plate with a ground
    bevel at its edge; everything else uses club_sprite's normals."""
    if part[1] in FLIPPED:
        nx, ny, nz = storm_normal((part[0], FLIPPED[part[1]], part[2]), px, 2 * FLIP_Y - py)
        return nx, -ny, nz
    if part[2] == "oct":
        d = px - AXIS
        if abs(d) > HAMMER_HALF(py) * 0.55:
            return (0.85 if d > 0 else -0.85), 0.0, 1.0
        return 0.0, 0.0, 1.0
    if part[2] == "plate":
        depth = blade_depth(px, py)
        if depth <= 3.0:
            return 0.0, 0.55, 1.0          # the ground bevel turns toward the edge
        return 0.0, 0.0, 1.0
    return NORMAL0(part, px, py)


NORMAL0 = cs.normal


def draft_storm(inlay, flip=False):
    cs.HEAD = (AXIS - 5.0, HAMMER_TOP, AXIS + 5.0, HAMMER_END)
    cs.CORNER = 1.0
    cs.GRIP = (23.0, 14.5, 27.0, 17.5)
    cs.GRIP_Y = (14.5, 17.5)
    head = (lambda f: flipped(f)) if flip else (lambda f: f)
    cs.PARTS = [
        ("B", head(BLADE), "plate"),
        ("S", head(HAMMER), "oct"),
        ("H", HAFT, "solid"),
        ("H", KNOB, "solid"),
        ("H", head(ROOTS3), "solid"),
        ("H", head(ROOTS4), "solid"),
        ("H", head(HUB), "solid"),
        ("H", head(ROOTS), "solid"),
        ("H", head(ROOTS2), "solid"),
    ]
    cs.normal = storm_normal
    cs.PALETTE = dict(ORIGINAL["PALETTE"], S=HAMMER_STEEL, B=BLADE_STEEL, H=BARK)

    def decoration(part, px, py):
        if part[1] in FLIPPED:
            return decoration((part[0], FLIPPED[part[1]], part[2]), px, 2 * FLIP_Y - py)
        row = math.floor(py)
        if part[1] is BLADE:
            # The front view's parts, at a pixel each: the honed edge and its
            # smooth band, a groove where the band meets the hammered inner
            # panels, a raised rim along each side, the spine down the middle
            # with its channel (S5: rune-blue), and the chevrons spreading from
            # the socket.
            depth = blade_depth(px, py)
            v, u = px - AXIS, py - NECK_Y
            if depth <= 1.0:
                return "X2"                     # the honed line
            if depth <= 2.0:
                return "X1"
            if depth <= 3.0:
                return "band"
            if depth <= 3.5:
                return "Gb"                     # where the band meets the panels
            if u < -0.2:
                return "rim"                    # the base beside the wrap
            if side_inset(px, py) <= 1.0:
                return "rim"
            if abs(v) < 0.5:
                if inlay:
                    return "R" if row % 2 == 0 else "Gb"
                return "Gb"
            if -1.5 <= v < -0.5:
                return "rim"                    # the spine's lit side
            if 0.5 <= v < 1.5:
                return None                     # its shaded side, the plate's own tone
            if u < 3.8 and abs(abs(v) - 1.0 - u * 0.95) < 0.55:
                return "rim"                    # the chevrons
            return "Pd" if pit(px, py) else "P"
        if part[1] is HAMMER:
            top = math.floor(HAMMER_TOP)
            if row == top:
                return "face"
            if row in (top + 2, 12):
                return "R" if inlay else "G"    # the rings at the face and at the hub
            if top + 3 <= row <= 10:
                if abs(px - AXIS) < 0.6:
                    return "R" if (inlay and row in (top + 4, top + 6)) else "G"   # the rune channel
                if -1.6 <= px - AXIS < -0.6:
                    return "face"               # the channel's raised lip
            return None
        if part[0] == "H":
            fx, fy = math.floor(px), row
            if part[1] is HAFT:
                off = py - HAFT_Y(px)
                if -0.15 <= off < 0.85 and fx % 6 != 3:
                    return "Hd"                 # the groove between two roots
                if off < -HAFT_HALF(px) + 0.9:
                    return "Hl"                 # the upper root's light
                if (fx * 3 + fy * 5) % 7 == 0:
                    return "Hd"                 # bark
                return None
            if part[1] is HUB:
                if (fx + fy) % 3 == 0:
                    return "Hd"                 # roots wound round the socket
                if (fx - fy) % 4 == 0:
                    return "Hl"
                return None
            return "Hl" if (fx + fy) % 2 == 0 else None
        return None
    cs.decoration = decoration


# The blade's own pixels (the steel and its marks, not the hammer's or roots').
BLADE_CODES = {"B", "X2", "X1", "band", "Gb", "rim", "P", "Pd", "sheen"}


def trim_spurs(m):
    """Drop each blade pixel that touches the rest of the shape on one side or
    none: the single pixel a horn's point leaves sticking out past the corner,
    which the outline then notches (user: "약간 튀어나온것만 한픽셀정도
    없애면될듯"). One pass, judged on the grid as rasterised."""
    def touching(x, y):
        return sum((x + dx, y + dy) in m for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
    spurs = [q for q, v in m.items() if v[0] in BLADE_CODES and touching(*q) <= 1]
    return {q: v for q, v in m.items() if q not in spurs}


def paint_storm(m, trim=True):
    """Like club_sprite.paint (same outline), with the Stormbreaker's marks."""
    if trim:
        m = trim_spurs(m)
    img = cs.paint({q: ("H", lit, None, False) for q, (c, lit, f, h) in m.items()})
    p = img.load()
    for (x, y), (c, lit, facet, head) in m.items():
        if not (0 <= x < 32 and 0 <= y < 32):
            continue
        tone = cs.tone_of(lit)
        if c == "X2":
            col = EDGE[4] if tone >= 2 else EDGE[3]
        elif c == "X1":
            col = EDGE[2] if tone >= 2 else EDGE[1]
        elif c == "G":
            col = HAMMER_STEEL[max(0, tone - 2)]
        elif c == "Gb":
            col = BLADE_STEEL[max(0, tone - 2)]
        elif c == "R":
            col = RUNE[3] if tone >= 2 else RUNE[2]
        elif c == "sheen":
            col = BLADE_STEEL[min(4, tone + 1)]
        elif c == "face":
            col = HAMMER_STEEL[min(4, tone + 1)]
        elif c == "Hd":
            col = BARK_DARK[tone]
        elif c == "Hl":
            col = BARK[min(4, tone + 1)]
        elif c == "band":
            col = BLADE_STEEL[min(4, tone + 1)]
        elif c == "rim":
            col = BLADE_STEEL[min(4, tone + 2)]
        elif c == "P":
            col = BLADE_STEEL[max(0, tone - 1)]
        elif c == "Pd":
            col = BLADE_STEEL[max(0, tone - 2)]
        else:
            col = cs.PALETTE[c][tone]
        p[x, y] = col + (255,)
    return img


FITS = []


def placements():
    """Each sheet cell's turn and shift for the current parts, as club_sprite.main
    lays them: the vanilla club's fit, nudged back inside the cell."""
    vanilla = Image.open(cs.VANILLA).convert("RGBA")
    cell = lambda img, c: img.crop((c[0], c[1], c[0] + 32, c[1] + 32))
    if not FITS:
        base = cs.mask(cell(vanilla, cs.BASE_CELL))
        FITS.extend(cs.fit(base, cs.mask(cell(vanilla, c)))[1:] for c in cs.CELLS)
    # The Stormbreaker drafts are painted with their spurs trimmed
    # (paint_storm), so they are fitted by what is painted: fitted untrimmed,
    # a horn's spur widened the head a pixel past the cell and pushed the
    # knob onto the cell's edge, its outline cut off.
    trim = trim_spurs if cs.normal is storm_normal else (lambda m: m)
    out = []
    for c, (k, dx, dy) in zip(cs.CELLS, FITS):
        pts = trim(cs.rasterise(k, dx, dy, margin=8))
        xs, ys = [x for x, _ in pts], [y for _, y in pts]
        # inside 1..29 where it fits (the outline, heavier right and below);
        # a shape 30 across keeps its top and left outline and gives up only
        # the shadow's second pixel
        dx += max(max(0, 1 - min(xs)) - max(0, max(xs) - 29), 1 - min(xs))
        dy += max(max(0, 1 - min(ys)) - max(0, max(ys) - 29), 1 - min(ys))
        out.append((c, k, dx, dy))
    return out


def build_sheet(paint=None):
    paint = paint or cs.paint
    sheet = Image.new("RGBA", (64, 128), (0, 0, 0, 0))
    for c, k, dx, dy in placements():
        sheet.alpha_composite(paint(cs.rasterise(k, dx, dy)), c)
    pts = cs.rasterise(cs.ICON_TURN, 0, 0, margin=8)
    if paint is paint_storm:
        pts = trim_spurs(pts)
    xs, ys = [x for x, _ in pts], [y for _, y in pts]
    dx = round((31 - (max(xs) + 2) - (min(xs) - 1)) / 2)
    dy = round((31 - (max(ys) + 2) - (min(ys) - 1)) / 2)
    icon = paint(cs.rasterise(cs.ICON_TURN, dx, dy))
    return sheet, icon


def awakened():
    """S2: Mjolnir's runtime sheet recoloured: old silver to storm steel by
    tone, the knotwork's strands to rune blue, its recess to deep blue."""
    src = Image.open(MJOLNIR_SHEET).convert("RGBA").crop((0, 0, 64, 128))
    silver = ORIGINAL["PALETTE"]["S"]
    remap = {silver[i]: STEEL[i] for i in range(5)}
    remap[cs.KNOT] = RUNE[2]
    remap[cs.PANEL] = (22, 40, 78)
    remap[cs.ENGRAVE] = (40, 90, 150)
    remap[cs.CREASE] = (46, 52, 66)
    out = src.copy()
    p = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = p[x, y]
            if a and (r, g, b) in remap:
                p[x, y] = remap[(r, g, b)] + (a,)
    icon_src = Image.open(os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "mjolnir.png")).convert("RGBA")
    icon = icon_src.copy()
    q = icon.load()
    for y in range(32):
        for x in range(32):
            r, g, b, a = q[x, y]
            if a and (r, g, b) in remap:
                q[x, y] = remap[(r, g, b)] + (a,)
    return out, icon


ORIGINAL_PLACES = []
PLACES = {}
# Where the hand holds each draft in the Idle direction (on the grip, near its end).
HAND = {"M0": (21.5, 16.0), "S1": (22.0, 16.0), "S2": (21.5, 16.0), "S3": (21.5, 16.0),
        "S4": (24.5, 16.6), "S5": (24.5, 16.6), "S5b": (24.5, 16.6)}


def places(key):
    return PLACES.get(key, ORIGINAL_PLACES)


def drafts():
    out = {}
    restore()
    ORIGINAL_PLACES[:] = placements()
    mj = Image.open(MJOLNIR_SHEET).convert("RGBA").crop((0, 0, 64, 128))
    mj_icon = Image.open(os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "mjolnir.png")).convert("RGBA")
    out["M0"] = ("지금 묠니르", mj, mj_icon)
    restore()
    draft_s1()
    out["S1"] = ("S1 도끼망치",) + build_sheet()
    PLACES["S1"] = placements()
    restore()
    out["S2"] = ("S2 묠니르 각성",) + awakened()
    restore()
    draft_s3()
    out["S3"] = ("S3 묠니르 머리 + 도끼날",) + build_sheet()
    PLACES["S3"] = placements()
    cs.BANDS, cs.MEDALLION = cs.BANDS_SAVED, cs.MEDALLION_SAVED
    restore()
    draft_storm(False)
    out["S4"] = ("S4 레퍼런스형",) + build_sheet(paint_storm)
    PLACES["S4"] = placements()
    restore()
    draft_storm(True)
    out["S5"] = ("S5 레퍼런스형 + 번개 상감",) + build_sheet(paint_storm)
    PLACES["S5"] = placements()
    restore()
    draft_storm(True, flip=True)
    out["S5b"] = ("S5 시계 방향 시트",) + build_sheet(paint_storm)
    PLACES["S5b"] = placements()
    restore()
    return out


def compare(out):
    floor = (64, 48, 40, 255)
    z = 8
    cols = list(out.items())
    w = len(cols) * (2 * 32 * z + 24) + 16
    h = 32 * z + 90
    comp = Image.new("RGBA", (w, h), (24, 22, 26, 255))
    d = ImageDraw.Draw(comp)
    for i, (key, (label, sheet, icon)) in enumerate(cols):
        x0 = 8 + i * (2 * 32 * z + 24)
        d.text((x0, 4), key, fill=(230, 230, 230, 255))
        for j, img in enumerate((sheet.crop((32, 0, 64, 32)), icon)):
            tile = Image.new("RGBA", (32, 32), floor)
            tile.alpha_composite(img)
            comp.alpha_composite(tile.resize((32 * z, 32 * z), Image.NEAREST), (x0 + j * (32 * z + 8), 22))
            comp.alpha_composite(tile, (x0 + j * 40, 32 * z + 34))
            comp.alpha_composite(tile.resize((96, 96), Image.NEAREST), (x0 + 90 + j * 100, 32 * z + 34 - 30 + 30))
    return comp


def main():
    os.makedirs(TMP, exist_ok=True)
    out = drafts()
    for key, (label, sheet, icon) in out.items():
        sheet.save(os.path.join(TMP, "stormbreaker_%s.png" % key))
        icon.save(os.path.join(TMP, "stormbreaker_%s_icon.png" % key))
    compare(out).save(os.path.join(TMP, "stormbreaker_compare.png"))
    print("wrote", os.path.join(TMP, "stormbreaker_compare.png"))


# Planted, Stormbreaker stands in the ground by its blade with the haft toward
# 2 o'clock (user: "지금 박히는거 망치는 수직으로 박히는게 좋아보이는데,
# 스톰 브레이커는 시계로 봤을때 2시방향으로 손잡이가 가게? 날로 박혀있고?"):
# the same shapes turned 30 degrees counter-clockwise (2/3 of a sheet turn) and
# sampled afresh, never a turned bitmap. The frame's pivot is its bottom row
# under the lowest blade pixel; the game crops PLANTED_SINK rows off the bottom
# (the blade in the ground) and draws the cut on the hammer's spot.
PLANTED_TURN = 2 / 3
PLANTED_SINK = 3
PLANTED_PNG = os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_storm_planted.png")
PLANTED_ANM2 = os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_storm_planted.anm2")


def planted():
    """The planted picture (32 x 32) and its pivot."""
    restore()
    draft_storm(True)
    m = cs.rasterise(PLANTED_TURN, 0, 0, margin=16)
    xs, ys = [x for x, _ in m], [y for _, y in m]
    dx = round((31 - max(xs) - min(xs)) / 2)
    dy = 30 - max(ys)
    m = trim_spurs(cs.rasterise(PLANTED_TURN, dx, dy))
    img = paint_storm(m, trim=False)
    low = max(y for _, y in m)
    lowest = sorted(x for x, y in m if y == low)
    restore()
    return img, (lowest[len(lowest) // 2] + 0.5, 32)


def planted_anm2(pivot):
    frame = ('XPosition="0" YPosition="0" XScale="100" YScale="100" Delay="1" Visible="true" RedTint="255" '
             'GreenTint="255" BlueTint="255" AlphaTint="255" RedOffset="0" GreenOffset="0" BlueOffset="0" '
             'Rotation="0" Interpolated="false"')
    return """<AnimatedActor>
    <Info CreatedBy="conch_blessing stormbreaker.py" CreatedOn="" Fps="30" Version="1" />
    <Content>
        <Spritesheets>
            <Spritesheet Id="0" Path="%s" />
        </Spritesheets>
        <Layers>
            <Layer Id="0" Name="main" SpritesheetId="0" />
        </Layers>
        <Nulls />
        <Events />
    </Content>
    <Animations DefaultAnimation="Planted">
        <Animation Name="Planted" FrameNum="1" Loop="true">
            <RootAnimation>
                <Frame %s />
            </RootAnimation>
            <LayerAnimations>
                <LayerAnimation LayerId="0" Visible="true">
                    <Frame XPivot="%g" YPivot="%g" XCrop="0" YCrop="0" Width="32" Height="32" %s />
                </LayerAnimation>
            </LayerAnimations>
            <NullAnimations />
            <Triggers />
        </Animation>
    </Animations>
</AnimatedActor>
""" % (os.path.basename(PLANTED_PNG), frame, pivot[0], pivot[1], frame)


STORM_SHEETS = {
    False: os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_storm.png"),
    True: os.path.join(ROOT, "resources", "gfx", "effects", "conch_mjolnir_storm_cw.png"),
}


def install():
    base = Image.open(MJOLNIR_SHEET).convert("RGBA")
    for flip, path in STORM_SHEETS.items():
        restore()
        draft_storm(True, flip=flip)
        cells, _ = build_sheet(paint_storm)
        restore()
        sheet = base.copy()
        sheet.paste(Image.new("RGBA", (64, 128), (0, 0, 0, 0)), (0, 0))
        sheet.alpha_composite(cells, (0, 0))
        sheet.save(path)
        print("wrote", os.path.relpath(path, ROOT))
    img, pivot = planted()
    img.save(PLANTED_PNG)
    with open(PLANTED_ANM2, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(planted_anm2(pivot))
    print("wrote", os.path.relpath(PLANTED_PNG, ROOT), "pivot", pivot)


if __name__ == "__main__":
    import sys
    if "--install" in sys.argv:
        install()
    else:
        main()
