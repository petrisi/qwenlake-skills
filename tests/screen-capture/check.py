#!/usr/bin/env python3
"""Validate screen-capture outputs: images have the expected size and are not blank; videos exist."""
import subprocess
import sys
from pathlib import Path

out = Path(sys.argv[1])
expect = {
    "x11-import-root.png": (1280, 800),
    "x11-maim-root.png": (1280, 800),
    "x11-scrot-root.png": (1280, 800),
    "x11-import-window.png": None,
    "x11-maim-window.png": None,
    "x11-maim-region.png": (400, 200),
    "wl-grim-root.png": (1280, 800),
    "wl-grim-window.png": None,
    "wl-grim-output.png": (1280, 800),
    "web-chromium.png": (1024, 600),
    "post-small.png": (640, 400),
    "post-crop.png": (400, 200),
    "post-redact.png": (1280, 800),
    "post-side.png": (800, 200),
    "post-diff.png": (1280, 800),
    "post-frame-001.png": (640, 400),
    "post-at1s.png": (1280, 800),
}
videos = ["x11-record.mp4", "x11-record-odd.mp4", "x11-record.gif", "wl-record.mp4"]
bad = 0


def blank(path):
    from PIL import Image

    im = Image.open(path).convert("L")
    lo, hi = im.getextrema()
    return hi - lo < 20, im.size


try:
    import PIL  # noqa: F401
except ImportError:
    print("python3-pil missing on the host; checking sizes inside the container instead")
    sys.exit(subprocess.call(["podman", "run", "--rm", "-v", f"{out}:/out:Z", "-v", f"{Path(__file__).parent}:/t:ro,Z", "qwenlake-test-screen-capture", "python3", "/t/check.py", "/out"]))

for name, size in expect.items():
    p = out / name
    if not p.exists():
        print(f"  MISSING {name}")
        bad += 1
        continue
    is_blank, got = blank(p)
    if is_blank or (size and got != size):
        print(f"  BAD     {name}: size {got}{' (blank)' if is_blank else ''}, expected {size}")
        bad += 1
    else:
        print(f"  ok      {name} {got[0]}x{got[1]}")
for v in videos:
    p = out / v
    if p.exists() and p.stat().st_size > 1000:
        print(f"  ok      {v} {p.stat().st_size // 1024} KB")
    else:
        print(f"  MISSING {v}")
        bad += 1
print("check:", "all passed" if bad == 0 else f"{bad} problem(s)")
sys.exit(1 if bad else 0)
