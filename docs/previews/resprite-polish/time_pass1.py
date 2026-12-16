import os, colorsys
from PIL import Image
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
SP = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, ".tmp", "resprite-polish", "pass1"); os.makedirs(OUT, exist_ok=True)
BLACK = (0, 0, 0)
# hourglass rows: inclusive x range of the body, shared by the three trinkets
GLASS = {7: (11, 20), 8: (10, 21), 9: (10, 21), 10: (11, 20), 11: (11, 20), 12: (11, 20), 13: (11, 20),
         14: (12, 19), 15: (13, 18), 16: (13, 18), 17: (13, 18), 18: (12, 19), 19: (11, 20), 20: (11, 20),
         21: (11, 20), 22: (11, 20), 23: (10, 21), 24: (10, 21)}
def hsv(p):
    return colorsys.rgb_to_hsv(*(c / 255 for c in p[:3]))
def in_glass(x, y):
    r = GLASS.get(y); return r is not None and r[0] <= x <= r[1]
def edge_of_glass(x, y):
    r = GLASS.get(y); return r is not None and x in r
def run(name, src, hue_lo, hue_hi, ramp, cuts, body=in_glass, edge=edge_of_glass):
    im = Image.open(os.path.join(ROOT, src)).convert("RGBA"); px = im.load()
    out = Image.new("RGBA", (32, 32), (0, 0, 0, 0)); po = out.load()
    for y in range(32):
        for x in range(32):
            p = px[x, y]; a = p[3]
            if a == 0: continue
            h, s, v = hsv(p); h *= 360
            if body(x, y):
                if a < 80: continue
                if edge(x, y) and (s > 0.4 and (hue_lo <= h <= hue_hi or hue_lo > hue_hi and (h >= hue_lo or h <= hue_hi)) and v < 0.75 or v < 0.2):
                    po[x, y] = BLACK + (255,)   # tinted outline blend -> outline
                else:
                    po[x, y] = p[:3] + (255,)
            else:
                for lim, col in zip(cuts, ramp):
                    if a >= lim:
                        po[x, y] = col + (255,); break
    out.save(os.path.join(OUT, name + ".png"))
CYAN = [(0, 208, 255), (0, 120, 178)]
if __name__ == "__main__":
  run("time_tear", "resources/gfx/items/trinkets/time_tear.png", 170, 215, CYAN, (165, 80))
  run("money_tear", "resources/gfx/items/collectibles/money_tear.png", 170, 215, CYAN, (165, 80),
    body=lambda x, y: False, edge=lambda x, y: False)
  RED = [(176, 8, 8), (104, 0, 4)]
  run("time_power", "resources/gfx/items/trinkets/time_power.png", 340, 15, RED, (165, 80))
  GREEN = [(40, 230, 104), (16, 140, 64)]
  run("time_luck", "resources/gfx/items/trinkets/time_luck.png", 100, 160, GREEN, (190, 70))
  print("done")
