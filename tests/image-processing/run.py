#!/usr/bin/env python3
"""Run every sh block of the image-processing skill verbatim against generated fixtures, then
check the results. Usage: tests/image-processing/run.py [outdir]  (exit 0 = all passed)

Needs the tools the skill documents (ImageMagick 7, libvips, jpegoptim, pngquant, cwebp, avifenc,
heif-enc, rsvg-convert, potrace, exiftool for fixtures) and Pillow.
"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

SKILL = Path(__file__).resolve().parents[2] / "skills" / "image-processing"
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
out.mkdir(parents=True, exist_ok=True)
results = []


def sh(cmd, cwd, check=True):
    r = subprocess.run(["bash", "-c", cmd], cwd=cwd, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"{cmd}\n{r.stdout}{r.stderr}")
    return r


def record(name, ok, detail=""):
    results.append(ok)
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + detail}")


def fixtures(d):
    """Generated inputs named as in the docs."""
    d.mkdir(parents=True, exist_ok=True)
    cmds = [
        # landscape photo-like JPEG whose EXIF says "rotate 90° CW" (Orientation=6)
        "magick -size 1200x800 gradient:'#3366aa'-'#ffcc66' -fill white -draw 'circle 300,400 300,300' in.jpg",
        "exiftool -q -overwrite_original -Orientation=6 -n in.jpg",
        "magick -size 1000x600 plasma:fractal -seed 7 -bordercolor white -border 40 in.png",  # photo-like, uniform border
        "magick -size 900x600 plasma:fractal -seed 3 in-cmyk.jpg && magick in-cmyk.jpg -colorspace CMYK in-cmyk.jpg",
        "magick -size 640x480 gradient:red-blue tmp-heic.png && heif-enc -q 70 tmp-heic.png -o in.heic && rm tmp-heic.png",
        "magick -size 300x200 xc:'#88cc88' a.png && magick -size 300x200 xc:'#cc8888' b.png",
        "magick -size 1600x1000 gradient:'#224488'-'#88aacc' photo.jpg",
        "magick -size 400x200 xc:none -fill '#ffffff' -draw 'roundrectangle 0,0 399,199 30,30' -fill black -pointsize 60 -annotate +60+130 LOGO logo.png",
        "mkdir -p big && magick -size 3000x2000 gradient:green-yellow big/huge1.jpg && magick -size 2400x3600 gradient:navy-pink big/huge2.jpg",
        "mkdir -p frames && for i in 01 02 03 04 05 06 07 08; do magick -size 64x64 xc:none -fill '#3a7' -draw \"circle 32,32 32,$((4+${i#0}*3))\" frames/walk-$i.png; done",
        "magick -size 16x16 xc:none -fill '#e33' -draw 'rectangle 4,4 11,11' -fill '#fff' -draw 'point 6,6' sprite.png",
        "magick -size 300x200 xc:'#996633' tile.png",
        "magick -size 512x512 xc:white -fill black -draw 'circle 256,256 256,60' icon.png",
        "printf '<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 64 64\"><rect width=\"64\" height=\"64\" rx=\"12\" fill=\"#2a6\"/><circle cx=\"32\" cy=\"32\" r=\"16\" fill=\"#fff\"/></svg>' > icon.svg",
        "magick -size 900x700 xc:'#f4f4f4' -fill '#456' -draw 'rectangle 120,100 780,600' gen.png",
        "magick -size 800x600 gradient: in.tif && magick -size 4000x3000 gradient:gray20-gray80 huge.tif",
    ]
    for c in cmds:
        sh(c, d)


def blocks(md):
    text = md.read_text()
    return re.findall(r"```sh\n(.*?)```", text, re.S)


def run_doc(name, md):
    d = out / name
    fixtures(d)
    skipped = []
    for i, b in enumerate(blocks(md)):
        lines = []
        for line in b.splitlines():
            if "in.dng" in line:          # no RAW sample available
                skipped.append(line.strip()[:60])
                continue
            lines.append(line)
        r = sh("set -e\n" + "\n".join(lines), d, check=False)
        record(f"{name}: block {i + 1} runs verbatim", r.returncode == 0, (r.stderr or r.stdout)[-400:])
    for s in skipped:
        print(f"  skip  {name}: {s} (no RAW sample)")
    return d


def size(p):
    with Image.open(p) as im:
        return im.size


def has_alpha(p):
    with Image.open(p) as im:
        return "A" in im.getbands() or "transparency" in im.info


def identify(p, fmt):
    return subprocess.run(["magick", "identify", "-format", fmt, str(p)], capture_output=True, text=True).stdout


print("== SKILL.md")
d = run_doc("skill", SKILL / "SKILL.md")
w, h = size(d / "out/fit.jpg")
record("auto-orient: EXIF-rotated landscape becomes portrait", h > w, f"{w}x{h}")
record("fill + crop gives exactly 512x512", size(d / "out/square.jpg") == (512, 512))
record("crop 800x400", size(d / "out/crop.png") == (800, 400))
record("trim removed the uniform border", size(d / "out/trimmed.png")[0] < size(d / "in.png")[0])
record("CMYK → sRGB", "sRGB" in identify(d / "out/srgb.jpg", "%[colorspace]"))
record("HEIC read and converted", size(d / "out/from-heic.jpg") == (640, 480))
record("transparent PNG flattened for JPEG", not has_alpha(d / "out/flat.jpg"))
record("mogrify batch wrote into batch/, originals untouched", (d / "batch/in.jpg").exists() and size(d / "in.jpg") == (1200, 800))
record("vipsthumbnail batch ≤1600 px", all(max(size(p)) <= 1600 for p in [d / "out/huge1.jpg", d / "out/huge2.jpg"]))
record("side-by-side width = a + b", size(d / "out/side-by-side.png") == (600, 200))
record("watermark keeps photo size", size(d / "out/marked.jpg") == (1600, 1000))
sh("magick montage *.png -tile 4x -geometry 256x256+8+8 -background '#eeeeee' nolabel-sheet.png", d)
record("contact sheet has labels (taller than an unlabelled one)", size(d / "out/sheet.png")[1] > size(d / "nolabel-sheet.png")[1])
record("caption written", (d / "out/caption.jpg").exists())
record("colour key gives transparency", has_alpha(d / "out/cutout.png"))

print("== references/web-optimization.md")
d = run_doc("web", SKILL / "references/web-optimization.md")
record("jpegoptim wrote into opt/ (originals kept)", (d / "opt/photo.jpg").exists() and (d / "photo.jpg").exists())
record("pngquant output smaller than source", (d / "out/icon.png").stat().st_size < (d / "icon.png").stat().st_size)
record("WebP and AVIF smaller than PNG", (d / "out/in.webp").stat().st_size < (d / "in.png").stat().st_size and (d / "out/in.avif").stat().st_size < (d / "in.png").stat().st_size)
psnr = sh("magick compare -metric PSNR in.png out/in.webp null: 2>&1 || true", d).stdout.split()[0]
record(f"PSNR measurable ({psnr} dB)", 25 < float(psnr) < 120)

r_same = sh("magick compare -metric PSNR in.png in.png null:", d, check=False)
r_ae = sh("magick compare -metric AE in.png in.png null:", d, check=False)
print(f"  info  PSNR exit status for identical images on this build: {r_same.returncode} (differs between builds)")
record("AE identity check: prints 0 and exits 0 for identical images", r_ae.returncode == 0 and r_ae.stderr.strip().startswith("0"), f"ae={r_ae.returncode} {r_ae.stderr.strip()}")

print("== references/game-assets.md")
d = run_doc("game", SKILL / "references/game-assets.md")
record("sprite sheet 8 frames → 512x64", size(d / "out/walk-sheet.png") == (512, 64))
sh("for i in 1 2 3 4; do magick -size 64x64 xc:red f$i.png; done && magick montage f?.png -tile 8x -geometry +0+0 pad-sheet.png", d)
record("-tile 8x pads 4 frames to 8 tiles (documented)", size(d / "pad-sheet.png") == (512, 64))
record("sheet sliced back into 8 frames", len(list(d.glob("frames/split-*.png"))) == 8)
with Image.open(d / "sprite.png") as a, Image.open(d / "out/sprite-4x.png") as b:
    record("pixel art 4x keeps hard pixels (same colours)", b.size == (64, 64) and len(set(b.convert("RGBA").get_flattened_data())) == len(set(a.convert("RGBA").get_flattened_data())))
record("power-of-two pad 512x512 with alpha", size(d / "out/tile-512.png") == (512, 512) and has_alpha(d / "out/tile-512.png"))
record("animated GIF has 8 frames", identify(d / "out/walk.gif", "%n\n").splitlines()[0] == "8")
record("animated WebP written", (d / "out/walk.webp").stat().st_size > 0)

print("== references/icons.md")
d = run_doc("icons", SKILL / "references/icons.md")
record("SVG rendered at 1024", size(d / "out/icon-1024.png") == (1024, 1024))
record("size set 16..512", all(size(d / f"out/icon-{s}.png") == (s, s) for s in (16, 32, 48, 64, 128, 256, 512)))
ico = identify(d / "out/favicon.ico", "%wx%h\n").split()
record(f"favicon.ico holds 6 sizes ({' '.join(ico)})", len(ico) == 6)
record("apple-touch-icon 180", size(d / "out/apple-touch-icon.png") == (180, 180))
record("potrace produced SVG paths", "<path" in (d / "out/logo.svg").read_text())

print("== references/photos.md")
d = run_doc("photos", SKILL / "references/photos.md")
for f in ("levels", "wb", "punchy", "local-contrast", "denoised", "sharp"):
    w, h = size(d / f"out/{f}.jpg")
    record(f"photo {f}: written and auto-oriented", h > w, f"{w}x{h}")
record("generated image trimmed", size(d / "out/trimmed.png")[0] < 900)
record("generated image: exact 1200x630 and 1080x1080", size(d / "out/og-card.png") == (1200, 630) and size(d / "out/square-pad.png") == (1080, 1080))

print("== platform/linux.md")
d = run_doc("linux", SKILL / "platform/linux.md")
record("vips half of 4000x3000", size(d / "out/half.tif") == (2000, 1500))

print("== policy claims (Ubuntu 26.04)")
t = out / "policy"
t.mkdir(exist_ok=True)
r = sh("magick -size 40000x10 xc:red w.png", t, check=False)
record("32,000 px side limit", "exceeds limit" in r.stderr, r.stderr[-200:])
r = sh("magick -limit area 1GP -limit memory 4GiB -size 20000x20000 xc:red a.png", t, check=False)
record("-limit cannot raise the 256 MP ceiling", "cache resources exhausted" in r.stderr, r.stderr[-200:])
r = sh("echo hi > t.txt && magick -size 100x40 xc:white -annotate +5+20 @t.txt x.png", t, check=False)
record("@file text blocked by policy", "security policy" in r.stderr, r.stderr[-200:])
r = sh("vips black big.png 20000 20000", t, check=False)
hdr = sh("vipsheader big.png", t, check=False).stdout
record("libvips handles 400 MP", r.returncode == 0 and "20000x20000" in hdr, r.stderr[-200:] + hdr)
r = sh("magick -list format | grep -E '^ *HEIC'", t, check=False)
enc = sh("magick -size 8x8 xc:red r.png && heif-enc r.png -o r.heic", t, check=False).returncode == 0
record(f"HEIC write support consistent (heif-enc {'can' if enc else 'cannot'} write; magick lists {'rw' if 'rw' in r.stdout else 'r--'})", enc == ("rw" in r.stdout), r.stdout)

print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed   (outputs: {out})")
sys.exit(0 if all(results) else 1)
