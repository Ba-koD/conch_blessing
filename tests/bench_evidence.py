"""Read a game log for Lua headroom, or extract a LOOK window from its recording.

Only analyzes local files. Run from the repo root. See docs/workflows/run_bench.md.
"""
import argparse
from collections import defaultdict
from pathlib import Path
import re
import subprocess
from tempfile import mkdtemp


def memory(lines):
    reserved = used = None
    reloads = 0
    fault = False
    for line in lines:
        if "Logging started at" in line:
            reserved = used = None
            reloads, fault = 0, False
        if m := re.search(r"Successfully reserved (\d+) bytes of memory for Lua", line):
            reserved = int(m[1]) // 1024
        if m := re.search(r"Lua mem usage: (\d+) KB", line):
            used = int(m[1])
        if "Executing command: luamod conch_blessing" in line:
            reloads += 1
        if "not enough memory" in line.lower():
            fault = True
    detail = f"Lua last logged {used}/{reserved} KiB, reloads={reloads}"
    if fault:
        return False, detail + " (memory error in this process)"
    if not reserved or used is None:
        return False, detail + " (missing log evidence)"
    # Bench restarts allocate additional temporary state. The game can fail
    # before exhausting its nominal reservation. This is a test budget only.
    return used * 10 < reserved * 7, detail


def windows(lines):
    result = {}
    current = None
    for line in lines:
        if m := re.search(r"\bVISUAL (\d+) BEGIN (.*)", line):
            number = int(m[1])
            if current or number in result or not 1 <= number <= 65535:
                raise ValueError("overlapping or reused window id, use one recording and its own log")
            current = number
            result[number] = dict(title=m[2].strip(), criteria=[], frames=None)
        elif current and "   LOOK: " in line:
            result[current]["criteria"].append(line.split("   LOOK: ", 1)[1].strip())
        elif m := re.search(r"\bVISUAL (\d+) (END frames=(\d+)|UNAVAILABLE)", line):
            if int(m[1]) != current:
                raise ValueError("unmatched visual marker")
            if m[3] is None:
                result[current]["error"] = True
            else:
                result[current]["frames"] = int(m[3])
                current = None
    if not result or current:
        raise ValueError("missing or unfinished visual windows")
    return result


def marker(sample):
    # Reject ambiguous colours instead of guessing a missing bit.
    code = 0
    for red, green, blue in sample:
        if min(abs(red - green), abs(blue - green)) < 80 or (red > green) != (blue > green):
            return None
        code = (code << 1) | int(red > green)
    if code >> 24 == 0xB6:
        return (code >> 8) & 65535, code & 255
    return None


def ring_rgb(frame):
    # Interior play area at 480x270. Exclude HUD, test labels and room banner.
    # A thick ring has thousands of bright pixels even at minimum charge.
    import numpy as np
    area = np.frombuffer(frame, np.uint8).reshape(270, 480, 3)[49:220, 80:374]
    r, g, b = area.transpose(2, 0, 1)
    bright = area[(r > 93) & (g > 100) & (b > 122)]
    if len(bright) < 900:
        return None
    return tuple(bright.mean(axis=0))


def ring_flicker(samples):
    # Compare the two renders of the SAME update. A constant lighting cast
    # cancels. Do not pair across a missing frame or across two updates.
    from statistics import median
    if any(value is None for value in samples.values()):
        raise ValueError("blood ring lost its bright band")
    pairs = [(samples[n], samples[n+1]) for n in samples if n % 2 == 0 and n+1 in samples]
    if len(pairs) < 12:
        raise ValueError("too few consecutive renders to assess blood ring flicker")
    jumps = [max(abs(x-y) for x,y in zip(a,b)) for a,b in pairs]
    # The escaped alternating tint shifted green and blue by 15-38 levels
    # even at rest. Allow small sampling changes from the moving background.
    detail = f"{len(pairs)} pairs, median RGB jump {median(jumps):.1f}, maximum {max(jumps):.1f}"
    return bool(median(jumps) <= 8 and max(jumps) <= 14), detail


def marks(video, colours=None):
    # Sample the same 480x270 Isaac render grid as check_dragon_water.py.
    size, start = (480*270*3, 12*480*3) if colours else (240*2*3, 0)
    scale = "scale=480:270" if colours else "scale=480:270,crop=240:2:0:12"
    args = ["ffmpeg", "-loglevel", "error", "-i", str(video), "-vf", scale, "-fps_mode", "passthrough",
            "-pix_fmt", "rgb24", "-f", "rawvideo", "-"]
    with subprocess.Popen(args, stdout=subprocess.PIPE) as proc:
        for index, raw in enumerate(iter(lambda: proc.stdout.read(size), b"")):
            if len(raw) != size:
                raise ValueError("partial video frame")
            tag = marker(raw[start+x*3:start+x*3+3] for x in range(15, 239, 7))
            if tag:
                number, frame = tag
                # techLinks waits 20 updates, holds for 40 and recalls at 90.
                # Sample established spin through flight and settled plant.
                if colours and number in colours and 72 <= frame < 192 and frame not in colours[number]:
                    colours[number][frame] = ring_rgb(raw)
                yield index, tag
    if proc.returncode:
        raise RuntimeError("ffmpeg could not decode recording")


def select_frames(rows, tags, count):
    by_id = defaultdict(list)
    last_index = -1
    previous = None
    for index, (number, frame) in tags:
        if number not in rows:
            raise ValueError("video and log do not match")
        if index <= last_index or (number != previous and number in by_id):
            raise ValueError("out of order visual evidence")
        previous, last_index = number, index
        seen = by_id[number]
        if not seen or seen[-1][1] != frame:
            seen.append((index, frame))
    if list(by_id) != list(rows):
        raise ValueError("missing or misordered visual windows")
    for number, row in rows.items():
        seen = by_id[number]
        if row.get("error") or not row["criteria"] or not row["frames"] or not seen:
            raise ValueError(f"window {number} has missing evidence")
        length = min(len(seen), count)
        chosen = [seen[round(i*(len(seen)-1)/max(1,length-1))][0] for i in range(length)]
        row["indices"] = chosen
        row["captured"] = len(seen)
        row["gaps"] = (len(seen) != row["frames"]
                       or any(i % 256 != n for i, (_, n) in enumerate(seen)))
    return rows


def review(video, log, count):
    rows = windows(log.read_text(encoding="utf-8-sig", errors="replace").splitlines())
    colours = {n: {} for n, row in rows.items()
               if any("@blood-ring" in line for line in row["criteria"])}
    select_frames(rows, marks(video, colours), count)
    # Never let screenshots left over from another run stand in for a
    # missing frame. Decode all requested scenes in one pass.
    folder = Path(mkdtemp(prefix=video.stem + "-review-", dir=video.parent))
    indices = [index for row in rows.values() for index in row["indices"]]
    select = "+".join(f"eq(n\\,{i})" for i in indices)
    subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-i", str(video),
                    "-vf", "select=" + select, "-fps_mode", "passthrough",
                    str(folder / "%06d.png")], check=True)
    files = sorted(folder.glob("*.png"))
    if len(files) != len(indices):
        raise ValueError("failed to extract the selected frames")
    files = iter(files)
    for number, row in rows.items():
        prefix = folder / f"scene-{number}-"
        for n, _ in enumerate(row["indices"], 1):
            next(files).rename(folder / f"scene-{number}-{n:03d}.png")
        print(f"REVIEW {number} {row['title']} {row['captured']}/{row['frames']} frames"
              + (" (gaps, inspect motion in game)" if row["gaps"] else ""))
        print(*row["criteria"], sep="\n")
        print(prefix, row["indices"])
    for number, samples in colours.items():
        ok, detail = ring_flicker(samples)
        print(f"PIXELS {number} {detail}")
        if not ok:
            raise ValueError(f"window {number} blood ring colour alternates or flashes")
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--video", type=Path)
    parser.add_argument("--frames", type=int, default=9, choices=range(1, 61), metavar="N")
    args = parser.parse_args()
    if args.video:
        review(args.video, args.log, args.frames)
    else:
        with args.log.open(encoding="utf-8-sig", errors="replace") as stream:
            ok, diagnostic = memory(stream)
        print("READY" if ok else "STOP", diagnostic)
        raise SystemExit(0 if ok else 1)
