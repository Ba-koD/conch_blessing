"""Pair an existing 16:9 Dragon water bench recording with its matching log.

Run python tests/check_dragon_water.py .tmp/<bench>.mp4 [...]. Requires ffmpeg
and numpy. Each .log contains just one sweep. Never capture the desktop here.
"""
import argparse
import csv
from pathlib import Path
import re
import subprocess

import numpy as np


def read_rooms(log):
    rows = {}
    for line in log.read_text(encoding="utf-8", errors="replace").splitlines():
        if "[DragonWater] ROOM " not in line:
            continue
        row = dict(re.findall(r"(\w+)=([^ ]+)", line))
        key = int(row["id"])
        if key in rows:
            raise ValueError(f"{log} contains multiple sweeps or a duplicate room id {key}")
        rows[key] = row
    if not rows:
        raise ValueError(f"No room measurements in {log}")
    return rows


def frames(video):
    # Keep the encoded frame numbers, including gaps in gdigrab timestamps.
    cmd = ["ffmpeg", "-loglevel", "error", "-threads", "3", "-i", str(video),
           "-vf", "scale=480:270", "-pix_fmt", "rgb24", "-fps_mode", "passthrough",
           "-f", "rawvideo", "-"]
    with subprocess.Popen(cmd, stdout=subprocess.PIPE) as proc:
        for n, raw in enumerate(iter(lambda: proc.stdout.read(480 * 270 * 3), b"")):
            image = np.frombuffer(raw, dtype=np.uint8).reshape(270, 480, 3)
            colors = image[12, 15:180:7].astype("int16")
            delta = colors[:, 0] - colors[:, 1]
            if np.abs(delta).min() < 80:
                continue
            marker = int.from_bytes(np.packbits(delta > 0).tobytes(), "big")
            if marker >> 16 == 0xA5:
                yield (marker & 65535) >> 1, marker & 1, n, image[:, :, 1]
    if proc.returncode:
        raise RuntimeError(f"ffmpeg failed for {video}")


def check(video):
    rows = read_rooms(video.with_suffix(".log"))
    for row in rows.values():
        row.update(wetframe="", dryframe="", reflection_px="", room_px="", status="unpaired")
    wet = {}
    for key, dry, n, channel in frames(video):
        if key not in rows:
            continue
        row = rows[key]
        if not dry:
            wet[key] = n, channel.copy()
        elif key in wet:
            start, flooded = wet.pop(key)
            x, y = round(float(row["x"])), round(float(row["y"]))
            diff = np.abs(channel.astype("int16") - flooded)
            feet = diff[max(0, y+2):min(268, y+33), max(0, x-13):min(480, x+13)]
            floor = diff[62:191, 90:390]
            small = int((feet >= 8).sum())
            broad = int((floor >= 5).sum())
            # This measures visibility, independent of the engine render pass.
            # Moving entities and rain also change pixels. Keep both checks.
            if row["type"] == "16":  # Vanilla crawlspace must be dry in both passes.
                visible = (float(row["level"]) == 0 and row["has"] == "false"
                           and all(row[phase].endswith(",0,0") for phase in ("wet", "dry")))
            else:
                visible = (float(row["level"]) >= 1 and row["has"] == "true"
                           and (small >= 30 or broad >= 1000))
            ok = row["ok"] == "true" and visible
            row.update(wetframe=start, dryframe=n, reflection_px=small, room_px=broad,
                       status="paired" if ok else "review")
    with video.with_suffix(".csv").open("w", newline="", encoding="utf-8") as out:
        writer = csv.DictWriter(out, fieldnames=next(iter(rows.values())).keys())
        writer.writeheader()
        writer.writerows(rows.values())
    issues = [key for key, row in rows.items() if row["status"] != "paired"]
    print(f"{video.stem}   paired {len(rows) - len(issues)}/{len(rows)}   review {issues}")
    return not issues


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("videos", type=Path, nargs="+")
    raise SystemExit(int(not all([check(video) for video in parser.parse_args().videos])))
