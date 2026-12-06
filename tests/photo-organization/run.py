#!/usr/bin/env python3
"""Run every sh block of the photo-organization skill verbatim, in order, against a generated phone
dump / album / archive / Takeout export, and check the state after each relevant block.
Usage: tests/photo-organization/run.py [outdir]   (exit 0 = all passed)

Needs exiftool, ImageMagick 7, ffmpeg, jdupes, rmlint, Pillow. Writes only inside outdir.
"""
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SKILL = Path(__file__).resolve().parents[2] / "skills" / "photo-organization"
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
out.mkdir(parents=True, exist_ok=True)
results = []


def sh(cmd, cwd, check=True):
    r = subprocess.run(["bash", "-c", cmd], cwd=cwd, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"{cmd}\n{r.stdout}{r.stderr}")
    return r


def record(name, ok, detail=""):
    results.append(bool(ok))
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + str(detail)[-300:]}")


def tag(path, *names, utc=False):
    args = ["exiftool", "-j"] + (["-api", "QuickTimeUTC"] if utc else []) + [f"-{n}" for n in names] + [str(path)]
    r = subprocess.run(args, capture_output=True, text=True)
    return json.loads(r.stdout or "[{}]")[0]


def video(path, cwd, when=None):
    meta = f"-metadata creation_time={when}" if when else ""
    sh(f"ffmpeg -loglevel error -f lavfi -i testsrc=size=160x120:rate=5 -t 1 {meta} -c:v libx264 -pix_fmt yuv420p {path}", cwd)


PHOTO = "magick -size 1600x1200 gradient:'#246'-'#fc8' -fill '#363' -draw 'ellipse 500,900 400,200 0,360' -fill '#ffd' -draw 'circle 1200,300 1200,200' -fill '#432' -draw 'rectangle 900,600 1100,1200' -attenuate 0.4 +noise Gaussian"


def phone_dump(d):
    """A phone dump with every date situation the skill covers."""
    d.mkdir(parents=True)
    ex = "exiftool -q -overwrite_original"
    sh(f"{PHOTO} p1.jpg && {ex} -DateTimeOriginal='2023:01:05 14:22:33' -CreateDate='2023:01:05 14:22:33' -OffsetTimeOriginal='+02:00' -Model=Phone -GPSLatitude=1.5 -GPSLatitudeRef=N -GPSLongitude=1.5 -GPSLongitudeRef=E p1.jpg", d)
    sh(f"magick -size 800x600 gradient:red-blue IMG_0001.HEIC && {ex} -DateTimeOriginal='2023:01:05 14:22:35' IMG_0001.HEIC", d)
    (d / "IMG_0001.aae").write_text('<?xml version="1.0"?><plist version="1.0"><dict><key>adjustmentFormatVersion</key><integer>1</integer></dict></plist>')
    video("IMG_0001.MOV", d, "2023-01-05T12:22:34Z")  # Live Photo video: 1 s off, UTC
    sh(f"magick -size 800x600 gradient:green-black IMG_0002.JPG && {ex} -DateTimeOriginal='2023:01:05 15:00:00' IMG_0002.JPG", d)
    video("IMG_0002.MOV", d, "2023-01-05T13:00:01Z")
    sh("magick -size 300x200 xc:gray Screenshot_20230105-142233.png && magick -size 300x200 xc:tan PXL_20230105_122233123.jpg", d)
    sh("magick p1.jpg -resize 50% -quality 70 -strip IMG-20230106-WA0002.jpg", d)  # messenger copy
    video("VID-20230107-WA0003.mp4", d)
    sh("magick -size 300x200 xc:olive nodate.jpg && touch -t 202107011000 nodate.jpg", d)
    sh(f"magick -size 300x200 xc:red burst_a.jpg && magick -size 300x200 xc:blue burst_b.jpg && {ex} -DateTimeOriginal='2023:02:01 10:00:00' burst_a.jpg burst_b.jpg", d)
    sh("mkdir -p sub && cp p1.jpg sub/p1-copy.jpg", d)


def fixtures(d):
    d.mkdir(parents=True, exist_ok=True)
    phone_dump(d / "dump")
    phone_dump(d / "phone")
    ex = "exiftool -q -overwrite_original"
    for s in ("share", "album"):
        (d / s).mkdir()
        sh(f"magick -size 300x200 xc:red s1.jpg && {ex} -GPSLatitude=60.17 -GPSLatitudeRef=N -GPSLongitude=24.94 -GPSLongitudeRef=E -XMP:City=Helsinki -Model=Phone -SerialNumber=123 -Orientation=6 -n s1.jpg", d / s)
        video("s2.mov", d / s)
        sh(f"{ex} -UserData:GPSCoordinates='60.17 24.94' s2.mov", d / s)
    (d / "track.gpx").write_text(
        '<?xml version="1.0"?><gpx version="1.1" creator="t" xmlns="http://www.topografix.com/GPX/1/1"><trk><trkseg>'
        '<trkpt lat="60.1600" lon="24.9300"><time>2023-01-05T12:00:00Z</time></trkpt>'
        '<trkpt lat="60.1700" lon="24.9500"><time>2023-01-05T13:30:00Z</time></trkpt></trkseg></trk></gpx>')
    (d / "archive").mkdir()
    (d / "incoming").mkdir()
    sh(f"{PHOTO} archive/old.jpg && cp archive/old.jpg incoming/old-again.jpg && magick archive/old.jpg -resize 40% -quality 60 incoming/IMG-20200101-WA0001.jpg && magick -size 400x300 xc:purple incoming/new.jpg", d)
    t = d / "Takeout/Google Photos/Photos from 2023"
    t.mkdir(parents=True)

    def j(title, ts, lat, lon, name):
        (t / name).write_text(json.dumps({"title": title, "photoTakenTime": {"timestamp": str(ts)}, "geoData": {"latitude": lat, "longitude": lon}}))
    sh("magick -size 64x64 xc:red IMG_0005.jpg && magick -size 64x64 xc:blue 'IMG_0005(1).jpg'", t)
    j("IMG_0005.jpg", 1673094153, 60.1699, 24.9384, "IMG_0005.jpg.supplemental-metadata.json")
    j("IMG_0005.jpg", 1673180553, -33.86, 151.21, "IMG_0005.jpg.supplemental-metadata(1).json")
    long = "Screenshot_20230105-142233_Some Very Long Application Name.png"
    sh(f"magick -size 64x64 xc:gray '{long}'", t)
    j(long, 1672921353, 0.0, 0.0, (long + ".supplemental-metadata")[:46] + ".json")
    sh("magick -size 64x64 xc:green IMG_0007.HEIC", t)
    video("IMG_0007.MP4", t)
    j("IMG_0007.HEIC", 1673000000, 60.2, 24.9, "IMG_0007.HEIC.supplemental-metadata.json")
    sh("magick -size 64x64 xc:navy cam.jpg && exiftool -q -overwrite_original -DateTimeOriginal='2023:01:01 09:00:00' cam.jpg", t)
    j("cam.jpg", 1700000000, 1.0, 1.0, "cam.jpg.supplemental-metadata.json")
    (t / "metadata.json").write_text('{"title":"Trip"}')


def blocks(md):
    return [b.replace("<skill dir>", str(SKILL)) for b in re.findall(r"```sh\n(.*?)```", md.read_text(), re.S)]


def run_doc(name, md, d, after):
    for i, b in enumerate(blocks(md), 1):
        r = sh("set -e\n" + b, d, check=False)
        record(f"{name}: block {i} runs verbatim", r.returncode == 0, r.stderr or r.stdout)
        if i in after:
            after[i](r)


def files(p):
    return sorted(str(x.relative_to(p)) for x in p.rglob("*") if x.is_file())


d = out / "work"
fixtures(d)
dump, srt = d / "dump", d / "sorted"
n_dump = len(files(dump))


def after_fill(r):
    record("filename date: Screenshot_…-142233 → 14:22:33", tag(dump / "Screenshot_20230105-142233.png", "DateTimeOriginal").get("DateTimeOriginal") == "2023:01:05 14:22:33")
    record("filename date: PXL_…_122233123 → 12:22:33", tag(dump / "PXL_20230105_122233123.jpg", "DateTimeOriginal").get("DateTimeOriginal") == "2023:01:05 12:22:33")
    record("WhatsApp name → date at noon (not 00:01)", tag(dump / "IMG-20230106-WA0002.jpg", "DateTimeOriginal").get("DateTimeOriginal") == "2023:01:06 12:00:00")
    v = tag(dump / "VID-20230107-WA0003.mp4", "QuickTime:CreateDate", utc=True).get("CreateDate", "")
    record(f"WhatsApp video (date 0000…) gets a date ({v})", v.startswith("2023:01:07 12:00:00"))
    record("existing capture date untouched", tag(dump / "p1.jpg", "DateTimeOriginal").get("DateTimeOriginal") == "2023:01:05 14:22:33")


def after_sort(r):
    got = files(srt)
    record(f"nothing lost: {n_dump} files → {len(got)}", len(got) == n_dump, got)
    record("copies are byte-identical (same content printed)", "same content" in r.stdout, r.stdout)
    record("all extensions lower-case", all(Path(f).suffix == Path(f).suffix.lower() for f in got), got)
    record("Live Photo HEIC + MOV + AAE share one name (MOV 1 s off, UTC)", {"2023/01/20230105_142235.heic", "2023/01/20230105_142235.mov", "2023/01/20230105_142235.aae"} <= set(got), got)
    record("JPG + MOV pair share one name", {"2023/01/20230105_150000.jpg", "2023/01/20230105_150000.mov"} <= set(got), got)
    record("burst: same second gets -1", {"2023/02/20230201_100000.jpg", "2023/02/20230201_100000-1.jpg"} <= set(got), got)
    record("no capture date → file time month (2021/07)", any(f.startswith("2021/07/") for f in got), got)
    plan = (d / "plan.txt").read_text()
    record("dry run wrote a plan with one line per file", plan.count("-->") == n_dump, plan[-300:])
    record("originals still in dump/", len(files(dump)) == n_dump + 0)


def after_fix(r):
    p = tag(dump / "p1.jpg", "DateTimeOriginal", "FileModifyDate")
    record(f"p1 shifted +1:00 ({p.get('DateTimeOriginal')})", p.get("DateTimeOriginal") == "2023:01:05 15:22:33")
    q = tag(dump / "IMG_0002.JPG", "DateTimeOriginal")
    record(f"IMG_0002 shifted +1:00 then -0:15:30 → 15:44:30 ({q.get('DateTimeOriginal')})", q.get("DateTimeOriginal") == "2023:01:05 15:44:30")
    record("file time set from capture time", p.get("FileModifyDate", "").startswith("2023:01:05 15:22:33"))
    v = sh("exiftool -a -s -s -s -QuickTime:Time:All IMG_0001.MOV", dump).stdout.split("\n")
    record(f"video: all QuickTime dates shifted ({len([x for x in v if '13:22:34' in x])} of {len([x for x in v if x])})", all("13:22:34" in x for x in v if x), v)


def after_location(r):
    left = sh("exiftool -r -a -G1 -s -location:all share", d).stdout
    record("share/: no location tags left (photo XMP City, video UserData)", "GPS" not in left and "City" not in left, left)
    s1 = tag(d / "share/s1.jpg", "Orientation", "Model", "SerialNumber")
    record("share/: orientation kept, camera data removed", s1.get("Orientation") == "Rotate 90 CW" and "Model" not in s1, s1)
    g = tag(dump / "p1.jpg", "GPSLatitude")
    record("geotag: p1 (13:22 UTC after the shift) gets the track position", str(g.get("GPSLatitude", "")).startswith("60 deg"), g)
    record("geotag: photo 4 weeks off-track stays untagged", "GPSLatitude" not in tag(dump / "burst_a.jpg", "GPSLatitude"))


def after_dupes(r):
    ex = (d / "exact-dupes.txt").read_text()
    record("jdupes: p1 and sub/p1-copy grouped", "p1.jpg" in ex and "p1-copy.jpg" in ex, ex)
    rev = files(d / "review") if (d / "review").exists() else []
    record(f"rmlint: one exact copy moved to review/ ({rev})", len(rev) == 1 and (dump / "p1.jpg").exists() != (dump / "sub/p1-copy.jpg").exists(), rev)
    record("near-dupes: messenger copy grouped with the original", re.search(r"keep .*p1(-copy)?\.jpg.*\n(.*\n)*?.*dup .*IMG-20230106-WA0002\.jpg", r.stdout) is not None, r.stdout)


def after_keywords(r):
    k = tag(dump / "IMG_0002.JPG", "XMP-dc:Subject", "IPTC:Keywords", "XMP:Rating")
    record("keywords in XMP and IPTC, rating 4", k.get("Subject") == ["Holiday", "Beach"] and k.get("Keywords") == ["Holiday", "Beach"] and k.get("Rating") == 4, k)


print("== SKILL.md")
# block numbers follow the order of sh blocks in SKILL.md
run_doc("skill", SKILL / "SKILL.md", d, {2: after_fill, 3: after_sort, 4: after_fix, 5: after_location, 6: after_dupes, 7: after_keywords})

print("== references/recipes.md")


def after_dump_recipe(r):
    last = r.stdout.strip().splitlines()[-1]
    record(f"recipe: work and library counts equal ({last})", re.fullmatch(r"work: (\d+)  library: \1", last) is not None, r.stdout)
    record("recipe: phone/ untouched", tag(d / "phone/Screenshot_20230105-142233.png", "DateTimeOriginal") .get("DateTimeOriginal") is None)
    record("recipe: import log written", (d / "import-log.txt").read_text().count("-->") >= 10)


def after_share_recipe(r):
    left = sh("exiftool -r -a -G1 -s -location:all -Model -SerialNumber share", d).stdout
    record("recipe: shared album has no location or camera data", "GPS" not in left and "Model" not in left and "Serial" not in left, left)


def after_merge_recipe(r):
    moved = files(d / "already-in-archive") if (d / "already-in-archive").exists() else []
    record(f"recipe: exact copy of an archive photo moved aside ({moved})", moved == ["old-again.jpg"], moved)
    record("recipe: archive untouched", files(d / "archive") == ["old.jpg"])
    near = (d / "near.txt").read_text()
    record("recipe: messenger copy of an archive photo reported", "IMG-20200101-WA0001.jpg" in near and "old.jpg" in near, near)


run_doc("recipes", SKILL / "references/recipes.md", d, {1: after_dump_recipe, 2: after_share_recipe, 3: after_merge_recipe})

print("== references/exports.md")


def after_takeout(r):
    t = d / "Takeout/Google Photos/Photos from 2023"
    a = tag(t / "IMG_0005.jpg", "DateTimeOriginal", "OffsetTimeOriginal", "GPSLatitude#")
    record("takeout: UTC timestamp → Helsinki local time + offset", a.get("DateTimeOriginal") == "2023:01:07 14:22:33" and a.get("OffsetTimeOriginal") == "+02:00", a)
    b = tag(t / "IMG_0005(1).jpg", "DateTimeOriginal", "GPSLatitudeRef")
    record("takeout: (1) duplicate matched to its own sidecar (southern hemisphere)", b.get("DateTimeOriginal") == "2023:01:08 14:22:33" and b.get("GPSLatitudeRef") == "South", b)
    c = tag(t / "Screenshot_20230105-142233_Some Very Long Application Name.png", "DateTimeOriginal", "GPSLatitude")
    record("takeout: cut-off sidecar name matched by title; 0,0 location skipped", c.get("DateTimeOriginal") == "2023:01:05 14:22:33" and "GPSLatitude" not in c, c)
    v = tag(t / "IMG_0007.MP4", "QuickTime:CreateDate", utc=True)
    record("takeout: Live Photo video gets the photo's time", str(v.get("CreateDate", "")).startswith("2023:01:06 12:13:20"), v)
    record("takeout: existing camera date kept", tag(t / "cam.jpg", "DateTimeOriginal").get("DateTimeOriginal") == "2023:01:01 09:00:00")
    record("takeout: nothing left undated", r.stdout.strip() == "", r.stdout)


run_doc("exports", SKILL / "references/exports.md", d, {1: after_takeout})

print("== scripts/near-dupes.py distances (claims in SKILL.md section 8)")
nd = d / "near"
nd.mkdir()
sh(f"{PHOTO} photo.jpg && magick photo.jpg -resize 50% -quality 70 -strip messenger.jpg && magick photo.jpg -modulate 110,130 edited.jpg"
   " && magick photo.jpg -crop 1400x1050+100+75 +repage crop10.jpg && magick photo.jpg -resize 60% photo.heic"
   " && magick -size 1600x1200 gradient:'#622'-'#8cf' -fill '#336' -draw 'circle 400,400 400,100' other.jpg"
   " && magick -size 1600x1200 gradient:'#246'-'#fc8' -fill '#363' -draw 'ellipse 1100,300 400,200 0,360' similar-scene.jpg", nd)
import importlib.util
spec = importlib.util.spec_from_file_location("nd", SKILL / "scripts/near-dupes.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
base = m.dhash(nd / "photo.jpg")[0]
dist = {f.name: (m.dhash(f)[0] ^ base).bit_count() for f in sorted(nd.iterdir())}
record(f"distances {dist}", dist["messenger.jpg"] <= 2 and dist["edited.jpg"] <= 4 and dist["crop10.jpg"] <= 12 and dist["photo.heic"] <= 6
       and dist["other.jpg"] >= 20 and dist["similar-scene.jpg"] >= 20)

print("== platform/linux.md, windows.md: no sh blocks (prose)")
print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed   (outputs: {out})")
sys.exit(0 if all(results) else 1)
