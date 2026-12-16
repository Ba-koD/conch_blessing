import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGBA"); px = im.load()
mode = sys.argv[2] if len(sys.argv) > 2 else "a"
print("    " + "".join(f"{x:>4}" for x in range(32)))
for y in range(32):
    row = []
    for x in range(32):
        r, g, b, a = px[x, y]
        if a == 0: row.append("   .")
        elif mode == "a": row.append(f"{a:>4}")
        else: row.append(" " + "%02x%02x%02x"[0:0] + f"{r//16:x}{g//16:x}{b//16:x}")
    print(f"{y:>3} " + "".join(row))
