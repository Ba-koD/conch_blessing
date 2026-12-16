# time_tear / money_tear: hand-placed swirl (B base, S shadow) under the hardened centre object
import os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from time_pass1 import ROOT, GLASS
SP = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(SP, "drafts"); os.makedirs(OUT, exist_ok=True)
# x ranges per row: (row, x0, x1, tone)
SWIRL = [
    (4, 13, 16, "S"), (5, 10, 12, "S"), (6, 7, 9, "S"), (7, 6, 6, "S"), (8, 7, 9, "S"),
    (9, 22, 25, "S"), (10, 26, 26, "B"), (10, 27, 27, "S"), (11, 22, 26, "B"), (12, 21, 22, "S"),
    (13, 5, 5, "S"), (13, 6, 10, "B"), (14, 3, 5, "B"), (14, 6, 6, "S"), (15, 2, 2, "B"), (15, 3, 3, "S"),
    (16, 2, 2, "B"), (17, 3, 5, "B"), (17, 6, 9, "S"), (18, 10, 11, "S"),
    (17, 19, 19, "S"), (17, 20, 28, "B"), (18, 29, 29, "B"), (19, 25, 25, "S"), (19, 26, 28, "B"),
    (20, 20, 25, "B"), (21, 20, 22, "S"),
    (22, 9, 10, "B"), (23, 6, 8, "B"), (24, 5, 5, "B"), (24, 6, 6, "S"),
    (25, 6, 24, "B"), (25, 25, 25, "S"), (26, 26, 26, "B"), (27, 24, 25, "B"), (28, 9, 23, "B"), (29, 3, 8, "S"),
]
TONES = {"B": (0, 208, 255), "S": (0, 120, 178), "L": (170, 244, 255)}
def swirl_layer(swirl=SWIRL, tones=TONES):
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0)); p = im.load()
    for y, x0, x1, t in swirl:
        for x in range(x0, x1 + 1): p[x, y] = tones[t] + (255,)
    return im
def compose(body, swirl):
    out = swirl.copy(); out.alpha_composite(body); return out
if __name__ == "__main__":
    import subprocess; subprocess.run([sys.executable, os.path.join(SP, "time_pass1.py")], check=True)
    p1 = Image.open(os.path.join(ROOT, ".tmp", "resprite-polish", "pass1", "time_tear.png")).convert("RGBA"); pp = p1.load()
    body = Image.new("RGBA", (32, 32), (0, 0, 0, 0)); pb = body.load()
    for y, (x0, x1) in GLASS.items():
        for x in range(x0, x1 + 1):
            if pp[x, y][3]: pb[x, y] = pp[x, y]
    compose(body, swirl_layer()).save(os.path.join(OUT, "time_tear.png"))
    print("ok")

MARKS = {(15, 17), (16, 17), (15, 18)}        # the tear marks inside the coin (red in Money Is Power)
EDGE_BLACK = {(24, 12)}                        # swirl-tinted outline blend
def money_body(cut=80):
    import colorsys
    im = Image.open(os.path.join(ROOT, "resources/gfx/items/collectibles/money_tear.png")).convert("RGBA"); px = im.load()
    out = Image.new("RGBA", (32, 32), (0, 0, 0, 0)); po = out.load()
    for y in range(32):
        for x in range(32):
            p = px[x, y]
            if p[3] < cut: continue
            h, s, v = colorsys.rgb_to_hsv(*(c / 255 for c in p[:3]))
            cyan = s > 0.5 and 0.45 < h < 0.6
            if cyan and (x, y) not in MARKS: continue   # swirl, drawn by its own layer
            po[x, y] = (0, 0, 0, 255) if (x, y) in EDGE_BLACK else p[:3] + (255,)
    return out
if __name__ == "__main__":

    compose(money_body(), swirl_layer()).save(os.path.join(OUT, "money_tear.png"))
