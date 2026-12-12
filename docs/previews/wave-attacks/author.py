"""파동 (Wave) item icon, authored on the native 32x32 grid.

A round tear at the lower left sends three sound-wave arcs up and to the
right, the item's 70-degree fan: the tear that became a wave. Shapes are laid
out on the native grid (no resampling) and then corrected cluster by cluster
in FIX below.

    python docs/previews/wave-attacks/author.py          # write the runtime PNG
    python docs/previews/wave-attacks/author.py preview  # also an enlarged sheet
"""
import math
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "resources", "gfx", "items", "collectibles", "wave.png")

PAL = {
    ".": None,
    "K": (8, 0, 0),          # Isaac's near-black ink
    "a": (246, 252, 255),    # tear highlight
    "b": (178, 214, 250),    # tear light
    "c": (112, 158, 226),    # tear mid
    "d": (58, 92, 168),      # tear shade
    "w": (232, 248, 255),    # wave core
    "x": (150, 208, 252),    # wave body
    "y": (82, 132, 214),     # wave shade
    "m": (120, 170, 228),    # faded wave body (the far arc)
    "n": (70, 110, 186),     # faded wave shade
}

N = 32
CX, CY = 7.5, 24.5           # the tear's centre (pixel corners)
FAN = (16.0, 74.0)           # degrees, measured up from the right
# radius, half thickness at the middle, and the arc's palette (near to far:
# the wave fades as it spreads, the item's falloff)
ARCS = [(10.0, 1.3, "wxy"), (15.5, 1.3, "wxy"), (21.0, 1.15, "xmn")]


def lay():
    grid = [["." for _ in range(N)] for _ in range(N)]
    # arcs: body inside, shade on the outer edge, core on the inner edge
    mid, span = (FAN[0] + FAN[1]) / 2, (FAN[1] - FAN[0]) / 2
    for radius, half, keys in ARCS:
        for y in range(N):
            for x in range(N):
                px, py = x + 0.5 - CX, CY - (y + 0.5)
                d = math.hypot(px, py)
                a = math.degrees(math.atan2(py, px))
                off = abs(a - mid) / span
                if off > 1:
                    continue
                h = half * (1 - 0.55 * off ** 3)   # thinner toward the ends
                t = d - radius
                if abs(t) <= h:
                    grid[y][x] = keys[0] if t < -h / 3 else (keys[1] if t < h / 2 else keys[2])
    # the tear: a round drop, lit from the upper left
    for y in range(N):
        for x in range(N):
            px, py = x + 0.5 - CX, y + 0.5 - CY
            d = math.hypot(px, py)
            if d <= 4.7:
                lit = (-px - py) / 6.6
                grid[y][x] = "b" if lit > 0.15 else ("c" if lit > -0.55 else "d")
    return grid


def outline(grid):
    """A one-pixel ink ring round every coloured cluster, two pixels on the
    tear's straight lower edges (Isaac's heavier exterior)."""
    out = [row[:] for row in grid]
    for y in range(N):
        for x in range(N):
            if grid[y][x] != ".":
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < N and 0 <= ny < N and grid[ny][nx] != ".":
                    out[y][x] = "K"
                    break
    return out


# Hand corrections (x, y, key) after looking at the enlarged sheet.
FIX = [
    # tear highlight: a small bright cluster at the upper left
    (5, 22, "a"), (6, 22, "a"), (5, 23, "a"),
]


def build():
    grid = outline(lay())
    for x, y, key in FIX:
        grid[y][x] = key
    image = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    for y in range(N):
        for x in range(N):
            colour = PAL[grid[y][x]]
            if colour:
                image.putpixel((x, y), colour + (255,))
    return image, grid


def preview(image, path):
    big = 8
    sheet = Image.new("RGBA", (N * big * 2 + 16, N * big), (96, 84, 74, 255))
    sheet.alpha_composite(image.resize((N * big, N * big), Image.NEAREST), (0, 0))
    dark = Image.new("RGBA", (N * big, N * big), (28, 24, 22, 255))
    dark.alpha_composite(image.resize((N * big, N * big), Image.NEAREST))
    sheet.alpha_composite(dark, (N * big + 16, 0))
    sheet.save(path)


if __name__ == "__main__":
    image, grid = build()
    image.save(OUT)
    print("wrote", OUT)
    for row in grid:
        print("".join(row))
    if len(sys.argv) > 1 and sys.argv[1] == "preview":
        target = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, ".tmp", "wave_icon.png")
        os.makedirs(os.path.dirname(target), exist_ok=True)
        preview(image, target)
        print("preview", target)
