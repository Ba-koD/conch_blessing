"""Draws the scene Job's Blessing plays before its R Key (user design
2026-12-08) as a GIF, from vanilla art read in place (nothing is copied):
the game slows and stops, everything but Isaac darkens, light comes down, a
halo descends onto his head, and both rise out of the screen.

    python docs/previews/jobs_blessing/halo_scene.py [frame ...]

writes .tmp/jobs_blessing/halo_scene.gif; with frame numbers (render frames,
60 a second) it writes those stills side by side to halo_scene.png instead.
The phase lengths come from Scene.data in jobs_blessing_scene.lua when it has
them.
"""
import math
import re
import sys
from pathlib import Path

from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parents[3]
VANILLA = ROOT.parents[1] / 'extracted_resources/resources/gfx'
OUT = ROOT / '.tmp/jobs_blessing'
LUA = ROOT / 'scripts/items/collectibles/jobs_blessing_scene.lua'

W, H = 480, 270
STEP = 3                        # render frames per GIF frame (20 a second)
PHASES = {'slow': 90, 'hush': 20, 'dark': 60, 'light': 60, 'halo': 90, 'rest': 36, 'rise': 120, 'fade': 30}
if LUA.is_file():
    text = LUA.read_text(encoding='utf-8')
    for name in PHASES:
        found = re.search(r'^\s+%s\s*=\s*(\d+)\s*,' % name, text, re.M)
        if found:
            PHASES[name] = int(found.group(1))
START, total = {}, 0
for name, length in PHASES.items():
    START[name] = total
    total += length
TOTAL = total

FEET = (240, 168)               # Isaac's position on the screen
VEIL, VEIL_ALPHA = (5, 5, 13), 0.95
HOLE_UP = 14                    # the hole's centre above his feet
HOLE_FROM = 2.6                 # its scale as the dark begins, easing to 1
BEAM_FOOT = 6                   # the light ends this far below his feet
# the same light drawn twice, (width, alpha): a wide shaft and a brighter core
BEAMS = ((0.9, 0.34), (0.5, 0.36))
BEAM_TINT = (1, 0.88, 0.72)     # its pale yellow turns olive over the dark without this
HALO_LIFT = 5                   # above the costume's own place, so it floats clear of the head


def art(path):
    return Image.open(VANILLA / path).convert('RGBA')


def phase(name, t):
    return max(0.0, min(1.0, (t - START[name]) / PHASES[name]))


def smooth(p):
    return p * p * (3 - 2 * p)


def faded(img, alpha):
    out = img.copy()
    out.putalpha(img.getchannel('A').point(lambda a: round(a * alpha)))
    return out


def put(canvas, img, x, y, pivot):
    x, y = round(x - pivot[0]), round(y - pivot[1])
    sx, sy = max(0, -x), max(0, -y)
    if sx < img.width and sy < img.height and x < W and y < H:
        canvas.alpha_composite(img.crop((sx, sy, img.width, img.height)), (x + sx, y + sy))


def backdrop():
    """The basement room as docs/previews/jangseung/placement.py composes it."""
    quarter = art('backdrop/01_basement.png').crop((0, 0, 234, 156))
    room, k = Image.new('RGBA', (468, 312), (0, 0, 0, 255)), 15
    for img, at in ((quarter.transpose(Image.ROTATE_180), (234 - k, 156 - k)),
                    (quarter.transpose(Image.FLIP_TOP_BOTTOM), (k, 156 - k)),
                    (quarter.transpose(Image.FLIP_LEFT_RIGHT), (234 - k, k)), (quarter, (k, k))):
        room.alpha_composite(img, at)
    canvas = Image.new('RGBA', (W, H), (0, 0, 0, 255))
    canvas.alpha_composite(room.crop((0, 21, 468, 291)), (6, 0))
    return canvas


def isaac_sprite():
    """Standing, facing down: WalkDown's first body under HeadDown's first head."""
    sheet, out = art('characters/costumes/character_001_isaac.png'), Image.new('RGBA', (32, 48))
    out.alpha_composite(sheet.crop((0, 32, 32, 64)), (0, 40 + 2 - 25))
    head = Image.new('RGBA', (32, 48))
    head.paste(sheet.crop((0, 0, 32, 32)), (0, 40 - 5 - 28))
    out.alpha_composite(head)
    return out, (16, 40)


ROOM, ISAAC = backdrop(), isaac_sprite()
SHADOW = art('shadow.png')
BULLETS = art('bulletatlas.png')
TEAR, SHOT = BULLETS.crop((160, 0, 192, 32)), BULLETS.crop((160, 64, 192, 96))
POOTERS = art('monsters/classic/monster_001_pooter.png')
HEART = art('ui/ui_hearts.png').crop((0, 0, 16, 16))
HALO = art('characters/costumes/costume_119_halo.png').crop((0, 0, 32, 64)), (16, 44 + 5)
LIGHT = art('effects/effect_light.png')
LIGHT = Image.merge('RGBA', [c.point(lambda v, k=k: round(v * k)) for c, k in zip(LIGHT.split(), BEAM_TINT + (1,))])
SPOT = Image.open(ROOT / 'resources/gfx/effects/conch_upgrade_spotlight.png').convert('RGBA').getchannel('A')


def shadow(canvas, x, y, width):
    put(canvas, faded(SHADOW.resize((width, max(1, width * 49 // 120))), 0.45), x, y, (width / 2, width * 49 / 240))


def clock():
    """Game updates run by each render frame: the rate eases from 1 to 0."""
    run, acc, out = 0, 0.0, []
    for t in range(TOTAL + 1):
        if t % 2 == 0:
            acc += (1 - phase('slow', t)) ** 1.5 if t < START['hush'] else 0
            while acc >= 1:
                run, acc = run + 1, acc - 1
        out.append(run)
    return out


def room_frame(u):
    """The room after `u` game updates."""
    canvas = ROOM.copy()
    for x, y, wobble, flip in ((120, 92, 0, False), (372, 104, 2, True), (332, 206, 4, True)):
        x += math.cos(u / 7 + wobble) * 7 + (u * 0.5 if not flip else -u * 0.5)
        y += math.sin(u / 5 + wobble) * 5
        shadow(canvas, x, y, 18)
        fly = POOTERS.crop((u % 2 * 32, 0, u % 2 * 32 + 32, 32))
        put(canvas, fly.transpose(Image.FLIP_LEFT_RIGHT) if flip else fly, x, y, (16, 30))
    for x, y, dx, dy in ((322, 112, -3.1, 1.5), (365, 118, -3.1, 1.5), (150, 108, 3.0, 1.7), (306, 196, -2.6, -0.9)):
        x, y = x + dx * u * 0.8, y + dy * u * 0.8
        shadow(canvas, x, y + 8, 9)
        put(canvas, SHOT, x, y - 4, (16, 16))
    for i in range(3):
        x = FEET[0] - 18 - i * 46 - u * 4.5
        if x > 60:
            shadow(canvas, x, FEET[1], 9)
            put(canvas, TEAR, x, FEET[1] - 14, (16, 16))
    return canvas


def veil(canvas, alpha, scale):
    size = max(2, round(160 * scale))
    mask = Image.new('L', (W, H), 255)
    mask.paste(SPOT.resize((size, size), Image.BILINEAR),
               (round(FEET[0] - size / 2), round(FEET[1] - HOLE_UP - size / 2)))
    canvas.paste(Image.new('RGBA', (W, H), VEIL + (255,)), (0, 0), mask.point(lambda a: round(a * alpha)))


def beam(canvas, foot, alpha):
    # 222 is the row where the light has all but faded on the floor
    tall = max(1.0, (foot + 20) / 222)
    for width, share in BEAMS:
        img = LIGHT.resize((round(96 * width), round(256 * tall)), Image.BILINEAR)
        put(canvas, faded(img, alpha * share), FEET[0], foot, (img.width / 2, 222 * tall))


def motes(canvas, t, foot, alpha):
    for i in range(16):
        life = 110 + i * 37 % 60
        p = ((t + i * 53) % life) / life
        x = FEET[0] + ((i * 41) % 53 - 26) * 0.95 + math.sin(t / 22 + i) * 3
        y = FEET[1] + 2 - p * (FEET[1] + 10)
        size = 1 + (i % 3 == 0)
        a = alpha * math.sin(math.pi * p) * 0.9
        if y < foot and a > 0.02:
            put(canvas, Image.new('RGBA', (size, size), (255, 250, 220, round(255 * a))), x, y, (0, 0))


def glow(canvas, x, y, radius, alpha):
    size = radius * 2
    img = Image.new('RGBA', (size, size))
    img.putdata([(255, 244, 170, round(255 * alpha * max(0, 1 - math.hypot(i % size + .5 - radius, (i // size + .5 - radius) * 1.5)
                                                        / radius) ** 2)) for i in range(size * size)])
    put(canvas, img, x, y, (radius, radius))


UPDATES = clock()


def frame(t):
    canvas = room_frame(UPDATES[t])
    rise = phase('rise', t) ** 2 * (FEET[1] + 14)
    end = 1 - phase('fade', t)
    shadow(canvas, *FEET, 22)
    if t < START['rise']:
        put(canvas, ISAAC[0], *FEET, ISAAC[1])
    for i in range(3):
        put(canvas, HEART, 48 + i * 12, 12, (0, 0))
    dark = smooth(phase('dark', t))
    if dark <= 0:
        return canvas
    veil(canvas, VEIL_ALPHA * dark, HOLE_FROM + (1 - HOLE_FROM) * dark)
    light = smooth(phase('light', t))
    foot = light * (FEET[1] + BEAM_FOOT)
    if light > 0:
        beam(canvas, foot, end)
        motes(canvas, t, foot, end)
    put(canvas, ISAAC[0], FEET[0], FEET[1] - rise, ISAAC[1])
    halo = phase('halo', t)
    if halo > 0:
        y = FEET[1] - HALO_LIFT - rise - (1 - halo) ** 3 * (FEET[1] + 8)
        flash = math.sin(math.pi * phase('rest', t))
        glow(canvas, FEET[0], y - 34, 26 + round(8 * flash), 0.45 + 0.5 * flash)
        put(canvas, ImageEnhance.Brightness(HALO[0]).enhance(1 + 0.6 * flash), FEET[0], y, HALO[1])
    if end < 1:
        canvas.alpha_composite(Image.new('RGBA', (W, H), (0, 0, 0, round(255 * (1 - end)))))
    return canvas


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    if sys.argv[1:]:
        shots = [frame(int(a)) for a in sys.argv[1:]]
        sheet = Image.new('RGB', (W * 2, (H + 4) * ((len(shots) + 1) // 2)))
        for i, shot in enumerate(shots):
            sheet.paste(shot.convert('RGB'), (i % 2 * W, i // 2 * (H + 4)))
        sheet.save(OUT / 'halo_scene.png')
        return
    shots = [frame(t).convert('RGB').resize((W * 2, H * 2), Image.NEAREST) for t in range(0, TOTAL + 1, STEP)]
    shots = [s.quantize(128, dither=Image.Dither.NONE) for s in shots]
    durations = [STEP * 1000 // 60] * (len(shots) - 1) + [900]
    shots[0].save(OUT / 'halo_scene.gif', save_all=True, append_images=shots[1:], duration=durations, loop=0)
    path = OUT / 'halo_scene.gif'
    print(path, f'{path.stat().st_size / 1e6:.1f} MB', len(shots), 'frames', f'{TOTAL / 60:.1f} s')


if __name__ == '__main__':
    main()
