#!/usr/bin/env python3
"""Find near-duplicate photos (resized, recompressed, messenger copies, light edits). Read-only.

Usage: near-dupes.py [--threshold N] [--csv out.csv] DIR [DIR ...]

Each image is auto-oriented, converted to greyscale, downscaled with a proper filter and reduced
to a 64-bit difference hash (dHash). Rotated, mirrored or strongly cropped copies are not detected.
Pairs whose hashes differ in at most --threshold bits
(default 10 of 64) are grouped. For each group the suggested keeper is the copy with the most
pixels, then one with a capture date (EXIF DateTimeOriginal), then the oldest file (edits and
re-saves are newer). It is a suggestion: an edited copy may be the one the user wants.
Nothing is moved or deleted: review the report, then act on it.

Needs Pillow (python3-pil). Formats Pillow can't open (HEIC without pillow-heif, camera RAW) are
decoded through ImageMagick (`magick`) when it is installed.
"""
import argparse
import csv
import io
import os
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageOps

try:  # optional HEIC support
    from pillow_heif import register_heif_opener  # type: ignore

    register_heif_opener()
except Exception:
    pass

Image.MAX_IMAGE_PIXELS = None  # local, trusted photos; large panoramas are normal
EXT = {".jpg", ".jpeg", ".png", ".webp", ".tif", ".tiff", ".bmp", ".gif", ".heic", ".heif", ".avif", ".dng", ".cr2", ".cr3", ".nef", ".arw", ".orf", ".rw2", ".raf"}
MAGICK = shutil.which("magick")


def via_magick(path):
    """Pixels/date for files Pillow can't open: magick decodes an upright 256 px preview."""
    info = subprocess.run([MAGICK, "identify", "-format", "%w %h %[exif:DateTimeOriginal]\n", f"{path}[0]"], capture_output=True, text=True, check=True).stdout.split()
    png = subprocess.run([MAGICK, f"{path}[0]", "-auto-orient", "-thumbnail", "256x256", "png:-"], capture_output=True, check=True).stdout
    return Image.open(io.BytesIO(png)), int(info[0]) * int(info[1]), len(info) > 2


def dhash(path):
    try:
        im = Image.open(path)
    except Exception:
        if not MAGICK:
            raise
        im, pixels, dated = via_magick(path)
    else:
        exif = im.getexif()
        dated = bool(exif.get_ifd(0x8769).get(0x9003) or exif.get(0x0132))
        pixels = im.size[0] * im.size[1]
        im = ImageOps.exif_transpose(im)
    with im:
        im.draft("L", (64, 64))  # fast JPEG decode at reduced size
        g = im.convert("L").resize((9, 8), Image.Resampling.LANCZOS)
    px = g.tobytes()  # 72 greyscale bytes, row by row
    bits = 0
    for row in range(8):
        for col in range(8):
            bits = (bits << 1) | (px[row * 9 + col] > px[row * 9 + col + 1])
    return bits, pixels, dated


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dirs", nargs="+")
    ap.add_argument("--threshold", type=int, default=10, help="max differing bits of 64 (default 10)")
    ap.add_argument("--csv", help="also write group,path,keep,pixels,bytes,dated,distance rows")
    a = ap.parse_args()

    items = []
    for d in a.dirs:
        for root, _, files in os.walk(d):
            for f in sorted(files):
                p = Path(root) / f
                if p.suffix.lower() not in EXT:
                    continue
                try:
                    h, px, dated = dhash(p)
                except Exception as e:  # unreadable or unsupported: report, continue
                    print(f"skip {p}: {e}", file=sys.stderr)
                    continue
                st = p.stat()
                items.append((p, h, px, dated, st.st_size, st.st_mtime))

    # union-find over close pairs
    parent = list(range(len(items)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for i in range(len(items)):
        for j in range(i + 1, len(items)):
            if (items[i][1] ^ items[j][1]).bit_count() <= a.threshold:
                parent[find(i)] = find(j)
    groups = {}
    for i in range(len(items)):
        groups.setdefault(find(i), []).append(i)
    groups = [g for g in groups.values() if len(g) > 1]

    rows = []
    for n, g in enumerate(groups, 1):
        g.sort(key=lambda i: (-items[i][2], not items[i][3], items[i][5]))
        keep = items[g[0]]
        print(f"group {n}:")
        for i in g:
            p, h, px, dated, size, _ = items[i]
            dist = (h ^ keep[1]).bit_count()
            mark = "keep" if i == g[0] else "dup "
            print(f"  {mark} {p}  {px / 1e6:.1f} MP  {size // 1024} KiB  {'dated' if dated else 'no date'}  distance {dist}")
            rows.append([n, str(p), i == g[0], px, size, dated, dist])
    print(f"{len(items)} images, {len(groups)} groups of near-duplicates (threshold {a.threshold}/64)")
    if a.csv:
        with open(a.csv, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["group", "path", "keep", "pixels", "bytes", "dated", "distance"])
            w.writerows(rows)


if __name__ == "__main__":
    main()
