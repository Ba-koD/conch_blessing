import sys, os
from PIL import Image, ImageDraw
root, out = sys.argv[1], sys.argv[2]; names = sys.argv[3:]
S = 6; cw = 32*S*2 + 30; ch = 32*S + 24
cols = 2
sheet = Image.new("RGBA", (cols*cw, ((len(names)+cols-1)//cols)*ch), (40, 40, 44, 255))
d = ImageDraw.Draw(sheet)
for i, n in enumerate(names):
    p = n if os.path.isabs(n) or n.startswith("../") else None
    for sub in ("collectibles", "trinkets"):
        q = os.path.join(root, "resources/gfx/items", sub, n + ".png")
        if os.path.exists(q): p = q
    if p is None: p = os.path.join(root, n)
    im = Image.open(p).convert("RGBA").crop((0, 0, 32, 32))
    big = im.resize((32*S, 32*S), Image.NEAREST)
    cx, cy = (i % cols)*cw, (i//cols)*ch
    light = Image.new("RGBA", big.size, (214, 206, 190, 255)); light.alpha_composite(big)
    darkb = Image.new("RGBA", big.size, (24, 24, 28, 255)); darkb.alpha_composite(big)
    sheet.alpha_composite(darkb, (cx+4, cy+4)); sheet.alpha_composite(light, (cx+8+32*S, cy+4))
    d.text((cx+4, cy+32*S+6), os.path.basename(n), fill=(255, 255, 255, 255))
sheet.save(out)
