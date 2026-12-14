"""Offline picture of how Wave's fronts are drawn in game (2026-12-13 Isaac-like
look): the same styles, widths, opacity steps and layer order as
scripts/items/collectibles/wave.lua's drawFront / drawField / drawRings, drawn
at the game's own screen pixels (26 per 40 world units) over the basement floor
read in place from extracted_resources, then enlarged 3x nearest-neighbour.
Keep STYLES in step with M.styles. It is a reference, not the game's renderer:
the engine draws each segment as a rotated, scaled 1-pixel sprite.

    python docs/previews/wave-attacks/look.py   -> docs/previews/wave-attacks/look.png
"""
import math
from functools import lru_cache
from pathlib import Path
from xml.etree import ElementTree
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FLOOR = ROOT.parent.parent / 'extracted_resources' / 'resources' / 'gfx' / 'backdrop' / '01_basement_nfloor.png'
SCALE = 26 / 40

BASE = dict(outline=(0.37, 0.47, 0.69), body=(0.73, 0.81, 0.99), core=(1, 1, 1), rippleBody=(0.52, 0.67, 0.98),
            outlineAlpha=0.5, bodyAlpha=0.8, bodyWidth=4, coreWidth=2, spread=0.7, taper=0.35, solid=0.7, ripples=2,
            rippleGap=12, rippleFade=0.55, pulse=0, swirl=0, swirlColor=(0.61, 0, 0), zap=0, forks=0, forkLength=14, flicker=0, ringRadius=16,
            arc=(0.84, 0.95, 1.0), arcOutline=(0.37, 0.47, 0.69))
QUIET = dict(outlineAlpha=0.15, bodyAlpha=0.53, core=(0.72, 0.79, 0.88), coreAlpha=0.28, bodyWidth=3,
             coreWidth=1, spread=0.32, solid=0.48, ripples=1, rippleFade=0.45)
LAYERS = {
    'brimstone': dict(outline=(0.33, 0, 0), body=(1, 0, 0), core=(1, 1, 0.75), rippleBody=(0.61, 0, 0),
                      outlineAlpha=0.6, bodyAlpha=0.85, bodyWidth=9, coreWidth=3, spread=0.5, pulse=0.14, swirl=3, ripples=3, rippleGap=9,
                      rippleFade=0.75, ringRadius=22, arc=(1, 1, 0.75), arcOutline=(0.33, 0, 0), beamWall=True),
    'laser': dict(outline=(0.06, 0.16, 0.35), body=(0.37, 0.78, 1.0), core=(0.84, 0.95, 1.0),
                  rippleBody=(0.25, 0.5, 0.8), outlineAlpha=0.5, bodyWidth=2, coreWidth=1, zap=4, forks=0.35, forkLength=14,
                  flicker=0.3),
    'zap': dict(zap=4, forks=0.35, forkLength=16, flicker=0.25),
}


def style(key, ring=False):
    st = dict(BASE)
    if key == 'sonic' and not ring:
        st.update(QUIET)
    for name in key.split('+')[1:]:
        st.update(LAYERS[name])
    return st


def jitter(a, b):
    v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
    return (v - math.floor(v)) * 2 - 1


def stepped(a):
    return math.ceil(max(0, min(1, a)) * 4) / 4


def rgba(rgb, alpha):
    return tuple(round(c * 255) for c in rgb) + (round(255 * alpha),)


class Canvas:
    def __init__(self, w, h):
        self.base = Image.new('RGBA', (w, h))

    def line(self, pts, color, width):
        layer = Image.new('RGBA', self.base.size)
        ImageDraw.Draw(layer).line(pts, fill=color, width=max(1, int(width)))
        self.base.alpha_composite(layer)


@lru_cache(maxsize=12)
def beam_tile(frame_number):
    effects = ROOT / 'resources' / 'gfx' / 'effects'
    try:
        actor = ElementTree.parse(effects / 'conch_wave_brimstone_wall.anm2')
        frames = actor.findall('.//LayerAnimation[@LayerId="0"]/Frame')
        frame = frames[frame_number // 2]
        sheet = actor.find('.//Spritesheet').get('Path')
        x, y, w, h = (int(frame.get(key)) for key in ('XCrop', 'YCrop', 'Width', 'Height'))
        with Image.open(effects / sheet) as image:
            tile = image.convert('RGBA').crop((x, y, x + w, y + h))
    except FileNotFoundError:
        return None
    tinted = [
        channel.point(lambda value: value * int(frame.get(name)) // 255)
        for channel, name in zip(tile.split(), ('RedTint', 'GreenTint', 'BlueTint', 'AlphaTint'))
    ]
    return Image.merge('RGBA', tinted)


def beam_stretch(canvas, tile, a, b, width, alpha):
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    if length < 1:
        return
    piece = tile.resize((max(1, round(width)), round(length) + 1), Image.Resampling.NEAREST)
    piece.putalpha(piece.getchannel('A').point(lambda value: round(value * alpha)))
    piece = piece.rotate(90 - math.degrees(math.atan2(dy, dx)), expand=True)
    canvas.base.alpha_composite(piece, (
        round((a[0] + b[0] - piece.width) / 2), round((a[1] + b[1] - piece.height) / 2)
    ))


def bolt(c, a, b, seed, amp, steps, color, width, tick):
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dy)
    if length < 1:
        return
    nx, ny = -dy / length, dx / length
    pts = [a]
    for i in range(1, steps + 1):
        f = i / steps
        off = amp * jitter(seed + i, tick) if i < steps else 0
        pts.append((round(a[0] + dx * f + nx * off), round(a[1] + dy * f + ny * off)))
    c.line(pts, color, width)


def rays_fan(ox, oy, aim, half, spacing=5):
    n = max(2, math.ceil(2 * half / math.radians(spacing)))
    step = 2 * half / n
    return [(ox, oy, math.cos(aim - half + i * step), math.sin(aim - half + i * step), 2 * i / n - 1)
            for i in range(n + 1)], step, False


def rays_ring(ox, oy, aim, radius, spacing=5):
    n = max(8, math.ceil(360 / spacing))
    out = []
    for i in range(n):
        a = i * 2 * math.pi / n
        out.append((ox + math.cos(a) * radius, oy + math.sin(a) * radius, math.cos(aim), math.sin(aim), 0))
    return out, 2 * math.pi / n, True


def front(c, rays, spacing, closed, s, travel, st, k, ox, tick=0):
    """drawFront for crest k of a wave whose crest is at s (world units)."""
    tile = beam_tile(tick % 12) if st.get('beamWall') else None
    width = min(s, 40)
    if tile is not None:
        if k > 0:
            return
        s -= width / 2
    x01 = s / travel
    # smooth fade and a fade-in over the first 16 units, as wave.lua draws it
    bright = min(1, (1 - x01) / max(0.01, 1 - st['solid'])) * st['rippleFade'] ** k * min(1, s / 16)
    if st['flicker'] > 0:
        bright *= 1 - st['flicker'] * 0.5 + st['flicker'] * 0.5 * jitter(k + 3, tick)
    bright = max(0.0, min(1.0, bright))
    if bright <= 0.01:
        return
    grow = 1 + st['spread'] * x01
    body_w = max(1, round(st['bodyWidth'] * grow * (0.6 if k else 1)))
    core_w = max(1, min(body_w - 1, round(st['coreWidth'] * body_w / st['bodyWidth'])))
    pts = []
    for i, (rx, ry, dx, dy, t) in enumerate(rays):
        w = st['zap'] / SCALE * jitter(i + 1 + k * 31, tick) if st['zap'] else 0
        pts.append((round(ox[0] + (rx + dx * (s + w)) * SCALE), round(ox[1] + (ry + dy * (s + w)) * SCALE), t,
                    dx, dy))
    n = len(pts)
    passes = [(st['outline'], 2, st['outlineAlpha']), (st['rippleBody'] if k else st['body'], 0, st['bodyAlpha'])]
    if k == 0:
        passes.append((st['core'], 0, st.get('coreAlpha', st['bodyAlpha'])))
    if tile is not None:
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            tm = (pts[i][2] + pts[j][2]) / 2
            beam_stretch(c, tile, pts[i][:2], pts[j][:2], width * SCALE * (1 - 0.4 * tm * tm), bright)
        passes = []
    for pi, (tint, pad, alpha) in enumerate(passes):
        color = rgba(tint, alpha * bright)
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            tm = (pts[i][2] + pts[j][2]) / 2
            body = st['taper'] + (1 - st['taper']) * (1 - tm * tm)
            w = max(1, round(core_w * body)) if pi == 2 else max(1, round(body_w * body)) + pad
            c.line([pts[i][:2], pts[j][:2]], color, w)
        if pi == 1 and k == 0 and st['swirl']:
            streak = rgba(st['swirlColor'], st['bodyAlpha'] * bright)
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                if (i + 1 + tick) % st['swirl'] == 0:
                    mx, my = (pts[i][0] + pts[j][0]) / 2, (pts[i][1] + pts[j][1]) / 2
                    tx, ty = pts[j][0] - pts[i][0], pts[j][1] - pts[i][1]
                    tl = math.hypot(tx, ty) or 1
                    tx, ty = tx / tl, ty / tl
                    half = body_w * 0.45
                    nx, ny = pts[i][3], pts[i][4]
                    c.line([(round(mx - nx * half - tx * 2), round(my - ny * half - ty * 2)),
                            (round(mx + nx * half + tx * 2), round(my + ny * half + ty * 2))], streak, 2)
    if k == 0 and st['forks'] > 0:
        core, edge = rgba(st['core'], bright), rgba(st['outline'], st['outlineAlpha'] * bright)
        for i, p in enumerate(pts):
            if jitter((i + 1) * 3.7, tick) > 1 - 2 * st['forks']:
                turn = jitter((i + 1) * 5.1, tick) * 0.9
                back = -1 if jitter((i + 1) * 2.3, tick) > 0.3 else 1
                cs, sn = math.cos(turn), math.sin(turn)
                dx, dy = (p[3] * cs - p[4] * sn) * back, (p[3] * sn + p[4] * cs) * back
                length = st['forkLength'] * (0.6 + 0.4 * jitter((i + 1) * 7.9, tick))
                b = (round(p[0] + dx * length), round(p[1] + dy * length))
                bolt(c, p[:2], b, (i + 1) * 11, 3, 3, edge, 3, tick)
                bolt(c, p[:2], b, (i + 1) * 11, 3, 3, core, 1, tick)


def wave(c, key, origin, s, travel, half=math.radians(16.5), ring=None, tick=3):
    st = style(key, ring=ring is not None)
    if ring:
        rays, spacing, closed = rays_ring(ring, 0, 0, ring)
    elif half >= math.pi:
        rays, spacing, _ = rays_fan(0, 0, 0, math.pi)
        rays, closed = rays[:-1], True
    else:
        rays, spacing, closed = rays_fan(0, 0, 0, half)
    for k in range(st['ripples'], -1, -1):
        sk = s - k * st['rippleGap']
        if 0 < sk <= travel:
            front(c, rays, spacing, closed, sk, travel, st, k, origin, tick)
    return st, rays


def field(c, key, origin, s_old, s_new, half=math.radians(16.5), tick=3, ring=None):
    st = style(key)
    if ring:
        rays, _, _ = rays_ring(ring, 0, 0, ring)
    elif half >= math.pi:
        rays, _, _ = rays_fan(0, 0, 0, math.pi)
    else:
        rays, _, _ = rays_fan(0, 0, 0, half)
    closed = bool(ring) or half >= math.pi
    if closed and not ring:
        rays = rays[:-1]
    strips = 16 if closed else 8
    def at(q, s):
        n = len(rays)
        r = rays[int(q * n + 0.5) % n] if closed else rays[min(n - 1, int(q * (n - 1) + 0.5))]
        return (round(origin[0] + (r[0] + r[2] * s) * SCALE), round(origin[1] + (r[1] + r[3] * s) * SCALE))
    edges = [(at(k / strips, s_old), at(k / strips, s_new)) for k in range(strips + 1)]
    flick = stepped(0.75 + 0.25 * jitter(1, tick))
    core, edge, fill = rgba(st['arc'], 0.85 * flick), rgba(st['arcOutline'], 0.5 * flick), rgba(st['arc'], 0.1)
    for t in (0.25, 0.5, 0.75):
        for k in range(strips):
            (a1, b1), (a2, b2) = edges[k], edges[k + 1]
            a = (b1[0] + (a1[0] - b1[0]) * t, b1[1] + (a1[1] - b1[1]) * t)
            b = (b2[0] + (a2[0] - b2[0]) * t, b2[1] + (a2[1] - b2[1]) * t)
            c.line([a, b], fill, 10)
            bolt(c, a, b, k * 13 + t * 100, 4, 4, edge, 3, tick)
            bolt(c, a, b, k * 13 + t * 100, 4, 4, core, 1, tick)
    for k in range(0, strips + 1, 2):
        a_old, a_new = edges[k]
        bolt(c, a_new, a_old, k * 7, 6, 6, edge, 4, tick)
        bolt(c, a_new, a_old, k * 7, 6, 6, core, 2, tick)


def strike(c, key, x, y, age):
    st = style(key)
    f = age / 9
    alpha = stepped(1 - f)
    radius = round(st['ringRadius'] * (0.3 + 0.7 * f))
    for pi in range(2):
        color = rgba(st['outline'], st['outlineAlpha'] * alpha) if pi == 0 else rgba(st['body'], st['bodyAlpha'] * alpha)
        pts = [(round(x + math.cos(a / 12 * 2 * math.pi) * radius), round(y + math.sin(a / 12 * 2 * math.pi) * radius))
               for a in range(13)]
        c.line(pts, color, 4 if pi == 0 else 2)


def panel(title, draw):
    w, h = 230, 140
    floor = Image.open(FLOOR).convert('RGBA')
    bg = Image.new('RGBA', (w, h))
    for y in range(0, h, floor.height):
        for x in range(0, w, floor.width):
            bg.alpha_composite(floor, (x, y))
    c = Canvas(w, h)
    c.base = bg
    draw(c)
    ImageDraw.Draw(c.base).text((4, 3), title, fill=(255, 255, 255, 255))
    return c.base


def main():
    travel = 520  # Isaac's 260 range, doubled
    o = (14, 70)
    panels = [
        panel('Wave (tears)', lambda c: (wave(c, 'sonic', o, 230, travel), strike(c, 'sonic', 150, 62, 3))),
        panel('+ Brimstone', lambda c: (wave(c, 'sonic+brimstone', o, 230, travel), strike(c, 'sonic+brimstone', 150, 62, 3))),
        panel('+ Technology', lambda c: wave(c, 'sonic+laser', o, 230, travel)),
        panel('+ Brimstone + Technology', lambda c: wave(c, 'sonic+brimstone+zap', o, 230, travel)),
        panel('+ Tech X (ring)', lambda c: wave(c, 'sonic', (o[0] + 20, o[1]), 110, travel, ring=60)),
        panel('+ Technology Zero', lambda c: (wave(c, 'sonic', o, 260, travel), wave(c, 'sonic', o, 170, travel),
                                              field(c, 'sonic', o, 170, 260))),
        panel('Orbit + Technology Zero', lambda c: (wave(c, 'sonic', (115, 70), 130, travel, half=math.pi),
                                                    wave(c, 'sonic', (115, 70), 70, travel, half=math.pi),
                                                    field(c, 'sonic', (115, 70), 70, 130, half=math.pi))),
        panel('Tech X + Technology Zero', lambda c: (wave(c, 'sonic', (o[0] + 20, o[1]), 170, travel, ring=50),
                                                     wave(c, 'sonic', (o[0] + 20, o[1]), 90, travel, ring=50),
                                                     field(c, 'sonic', (o[0] + 20, o[1]), 90, 170, ring=50))),
        panel('far: fading out', lambda c: wave(c, 'sonic', (o[0] - 200, o[1]), 470, travel)),
        panel('Brimstone far', lambda c: wave(c, 'sonic+brimstone', (o[0] - 200, o[1]), 470, travel)),
    ]
    cols = 2
    W, H = panels[0].size
    rows = (len(panels) + cols - 1) // cols
    sheet = Image.new('RGBA', (W * cols + 4 * (cols - 1), H * rows + 4 * (rows - 1)), (20, 20, 20, 255))
    for i, p in enumerate(panels):
        sheet.alpha_composite(p, ((i % cols) * (W + 4), (i // cols) * (H + 4)))
    sheet = sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST)
    out = HERE / 'look.png'
    sheet.convert('RGB').save(out)
    print(out)


if __name__ == '__main__':
    main()
