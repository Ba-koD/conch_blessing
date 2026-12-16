# render PNGs at 14x on a checker background with a pixel grid and coordinates
import sys, os
from PIL import Image, ImageDraw
out = sys.argv[1]; paths = sys.argv[2:]
S = 14; pad = 18
W = len(paths)*(32*S+pad*2)
img = Image.new("RGBA", (W, 32*S+pad*2), (30, 30, 34, 255))
d = ImageDraw.Draw(img)
for i, p in enumerate(paths):
    im = Image.open(p).convert("RGBA").crop((0, 0, 32, 32))
    ox = i*(32*S+pad*2)+pad; oy = pad
    for y in range(32):
        for x in range(32):
            c = (70, 70, 76) if (x+y) % 2 else (58, 58, 64)
            d.rectangle([ox+x*S, oy+y*S, ox+x*S+S-1, oy+y*S+S-1], fill=c+(255,))
    big = im.resize((32*S, 32*S), Image.NEAREST)
    img.alpha_composite(big, (ox, oy))
    for k in range(33):
        col = (0, 0, 0, 90) if k % 4 else (255, 255, 255, 60)
        d.line([ox+k*S, oy, ox+k*S, oy+32*S], fill=col)
        d.line([ox, oy+k*S, ox+32*S, oy+k*S], fill=col)
    for k in range(0, 32, 4):
        d.text((ox+k*S+2, 2), str(k), fill=(255, 255, 255, 255))
        d.text((ox-pad+2, oy+k*S+2), str(k), fill=(255, 255, 255, 255))
    d.text((ox, oy+32*S+3), os.path.basename(p), fill=(255, 255, 0, 255))
img.save(out)
