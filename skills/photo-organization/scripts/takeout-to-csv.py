#!/usr/bin/env python3
"""Google Photos Takeout: turn the JSON sidecars into a CSV that exiftool imports. Read-only.

Usage: takeout-to-csv.py [--tz ZONE] [--overwrite] TAKEOUT_DIR > takeout.csv
       exiftool -api QuickTimeUTC -csv=takeout.csv -overwrite_original TAKEOUT_DIR   (on a COPY)

Matching: each JSON is matched to its media file through the "title" field, not the JSON's own
name (Takeout cuts long sidecar names, e.g. "IMG_1234.jpg.supplemental-metada.json"). A "(N)"
before ".json" means the N-th file with that title ("IMG_1234(1).jpg"). "-edited" copies and
same-name videos (Live Photo / motion photo parts) get the same data. Media files whose name
Takeout also shortened are matched by prefix within the folder.

Data: photoTakenTime (UTC seconds) is written as local time in --tz (default: this computer's
zone; give the zone where the photos were taken, e.g. Europe/Helsinki or +02:00) together with
OffsetTimeOriginal; videos get QuickTime:CreateDate in UTC. geoData (or geoDataExif) becomes GPS
when it is not 0,0. By default only files without a capture date / location are filled;
--overwrite replaces existing values (Google's date wins, e.g. after fixing dates in Google Photos).

Needs exiftool (to read existing dates). Prints a summary and unmatched files on stderr.
"""
import argparse
import csv
import json
import os
import re
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

VIDEO = {".mp4", ".mov", ".m4v", ".3gp", ".mkv", ".avi", ".mts", ".webm"}
MEDIA = VIDEO | {".jpg", ".jpeg", ".png", ".heic", ".heif", ".gif", ".webp", ".tif", ".tiff", ".dng", ".raw", ".cr2", ".nef", ".arw", ".bmp"}


def zone(spec):
    if not spec:
        return datetime.now().astimezone().tzinfo
    m = re.fullmatch(r"([+-])(\d\d):?(\d\d)", spec)
    if m:
        d = timedelta(hours=int(m[2]), minutes=int(m[3]))
        return timezone(-d if m[1] == "-" else d)
    from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

    try:
        return ZoneInfo(spec)
    except ZoneInfoNotFoundError:
        # Windows Python has no time zone database of its own.
        sys.exit(f"time zone {spec!r} not found: install the database (python -m pip install --user tzdata) "
                 "or give a fixed offset such as +02:00 (no daylight saving changes)")


def numbered(title, n):
    stem, ext = os.path.splitext(title)
    return f"{stem}({n}){ext}" if n else title


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dir")
    ap.add_argument("--tz", help="zone the photos were taken in (IANA name or +HH:MM); default: local")
    ap.add_argument("--overwrite", action="store_true", help="replace existing dates/locations")
    a = ap.parse_args()
    tz = zone(a.tz)

    media, sidecars = {}, []
    for root, _, files in os.walk(a.dir):
        for f in files:
            p = os.path.join(root, f)
            if f.lower().endswith(".json"):
                sidecars.append(p)
            elif os.path.splitext(f)[1].lower() in MEDIA:
                media.setdefault(root, []).append(f)

    # existing metadata, one exiftool call
    have = {}
    if media:
        cmd = ["exiftool", "-j", "-q", "-q", "-api", "QuickTimeUTC", "-DateTimeOriginal", "-QuickTime:CreateDate", "-GPSLatitude", "-GPSCoordinates"]
        argfile = None
        if os.name == "nt":
            # exiftool for Windows can't scan folders with non-ASCII names: give it the list in a UTF-8 argfile.
            import tempfile
            argfile = tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".txt", delete=False)
            argfile.write("\n".join(os.path.join(r, f) for r, fs in media.items() for f in fs) + "\n")
            argfile.close()
            cmd += ["-charset", "FileName=utf8", "-@", argfile.name]
        else:
            cmd += ["-r", a.dir]
        out = subprocess.run(cmd, capture_output=True, encoding="utf-8", errors="replace").stdout
        if argfile:
            os.unlink(argfile.name)
        for r in json.loads(out or "[]"):
            dated = bool(r.get("DateTimeOriginal")) or (bool(r.get("CreateDate")) and not str(r.get("CreateDate")).startswith("0000"))
            have[os.path.normpath(r["SourceFile"])] = (dated, "GPSLatitude" in r or "GPSCoordinates" in r)

    rows, matched, unmatched = [], set(), []
    for sc in sorted(sidecars):
        try:
            j = json.load(open(sc, encoding="utf-8"))
        except Exception:
            continue
        title, taken = j.get("title"), (j.get("photoTakenTime") or {}).get("timestamp")
        if not title or not taken:
            continue  # album metadata.json, print-subscriptions.json, ...
        root = os.path.dirname(sc)
        n = re.search(r"\((\d+)\)\.json$", sc)
        want = numbered(title, n[1] if n else "")
        files = media.get(root, [])
        stem, ext = os.path.splitext(want)
        hits = [f for f in files if f == want]
        if not hits:  # Takeout shortened the media name too: unique prefix match, same extension
            pre = [f for f in files if f.lower().endswith(ext.lower()) and len(os.path.splitext(f)[0]) >= 20 and stem.startswith(os.path.splitext(f)[0])]
            hits = pre if len(pre) == 1 else []
        if not hits:
            unmatched.append(sc)
            continue
        base = os.path.splitext(hits[0])[0]
        # the photo itself, its "-edited" copy, and same-name videos (Live Photo / motion photo)
        group = [f for f in files if os.path.splitext(f)[0] in (base, base + "-edited")]
        geo = j.get("geoData") or {}
        if not geo.get("latitude") and not geo.get("longitude"):
            geo = j.get("geoDataExif") or {}
        lat, lon = geo.get("latitude") or 0.0, geo.get("longitude") or 0.0
        utc = datetime.fromtimestamp(int(taken), timezone.utc)
        loc = utc.astimezone(tz)
        off = loc.strftime("%z")
        off = off[:3] + ":" + off[3:]
        for f in group:
            p = os.path.join(root, f)
            if p in matched:
                continue
            matched.add(p)
            dated, located = have.get(os.path.normpath(p), (False, False))
            row = {"SourceFile": p.replace(os.sep, "/")}  # exiftool matches forward slashes, also on Windows
            if a.overwrite or not dated:
                if os.path.splitext(f)[1].lower() in VIDEO:
                    row["QuickTime:CreateDate"] = utc.strftime("%Y:%m:%d %H:%M:%S+00:00")
                else:
                    row["DateTimeOriginal"] = loc.strftime("%Y:%m:%d %H:%M:%S")
                    row["OffsetTimeOriginal"] = off
            if (lat or lon) and (a.overwrite or not located):
                if os.path.splitext(f)[1].lower() in VIDEO:
                    row["Keys:GPSCoordinates"] = f"{lat} {lon}"
                else:
                    row.update({"GPSLatitude": abs(lat), "GPSLatitudeRef": "N" if lat >= 0 else "S", "GPSLongitude": abs(lon), "GPSLongitudeRef": "E" if lon >= 0 else "W"})
            if len(row) > 1:
                rows.append(row)

    cols = ["SourceFile", "DateTimeOriginal", "OffsetTimeOriginal", "QuickTime:CreateDate", "GPSLatitude", "GPSLatitudeRef", "GPSLongitude", "GPSLongitudeRef", "Keys:GPSCoordinates"]
    sys.stdout.reconfigure(encoding="utf-8", newline="")  # UTF-8 for exiftool; no \r\r\n rows on Windows
    w = csv.DictWriter(sys.stdout, fieldnames=cols)
    w.writeheader()
    w.writerows(rows)
    total = sum(len(v) for v in media.values())
    without = [os.path.join(r, f) for r, fs in media.items() for f in fs if os.path.join(r, f) not in matched]
    print(f"time zone {tz}; {total} media files, {len(matched)} matched to a sidecar, {len(rows)} rows to write; "
          f"{len(unmatched)} sidecars without media, {len(without)} media without sidecar", file=sys.stderr)
    for s in unmatched[:20]:
        print(f"  sidecar without media: {s}", file=sys.stderr)
    for m in without[:20]:
        print(f"  media without sidecar: {m}", file=sys.stderr)


if __name__ == "__main__":
    main()
