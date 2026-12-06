---
name: photo-organization
description: Organise photo and phone-video collections with exiftool - find the real capture date (EXIF vs QuickTime UTC vs file names vs file times), fill missing dates, rename and sort into year/month folders without losing files, keep Live Photo pairs and sidecars together, fix wrong camera clocks and time zones, remove location before sharing, add locations from a GPS track, find exact and near-duplicate photos, write keywords and ratings, and repair Google Takeout exports (iCloud export guidance). Not for changing pixels - resize, convert, crop, enhance (image-processing) - or editing videos (media-processing).
compatibility: exiftool 12+ (13.50 tested); jdupes or rmlint for exact duplicates; Python 3 with Pillow for the scripts.
metadata:
  platforms: linux, windows
  requires-bins: exiftool
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-06"
  tags: photos, photo library, organize photos, sort photos by date, rename photos, exif, exiftool, DateTimeOriginal, capture date, wrong date, time zone, camera clock, live photo pairs, sidecar, xmp, gps, location, geotag, gpx, privacy, remove location, duplicates, near duplicates, jdupes, rmlint, google takeout, icloud export, whatsapp images, keywords, rating
  sources: "exiftool 13.50 docs (filename.html, faq), rmlint 2.10.2, jdupes 1.31, czkawka 10.0; Takeout/iCloud export formats from community reports; all recipes tested 2026-12-06. Windows 11 23H2, PowerShell 7.7: exiftool 13.64 (winget), Python 3.15 + Pillow + tzdata; recipes tested in PowerShell 2026-12-06"
---

# Photo organization

## 1. Safety first

- **Never work on the only copy.** Copy into the new structure (`exiftool -o`, below) and keep the
  source until the result is verified, or work on a backup. Ask before touching the user's library
  in place.
- **Dry run first**: `-testname` instead of `-FileName` prints `old --> new` without changing
  anything; save that output as the plan/log.
- exiftool writes `name_original` backups when it changes metadata; `-overwrite_original` skips
  them (fine on a copy). Delete backups only after checking: `exiftool -delete_original! DIR`.
- **Verify afterwards** (end of section 5): same number of files, same checksums.

## 2. Inspect the collection

```sh
exiftool -r -T -FileName -FileType -DateTimeOriginal -CreateDate -OffsetTimeOriginal -Model -GPSPosition dump | head -20
exiftool -r -q -q -d %Y -p '$DateTimeOriginal' dump | sort | uniq -c        # photos per year
exiftool -r -q -q -if 'not $DateTimeOriginal and (not $CreateDate or $CreateDate =~ /^0000/)' -p '$Directory/$FileName' dump   # no capture date
find dump -type f | sed 's/.*\.//' | sort | uniq -c                         # file types
```

## 3. Which date is the real one

1. **Photos**: `DateTimeOriginal` (capture), then `CreateDate`. `OffsetTimeOriginal` (if present)
   says which time zone that local time was in.
2. **Phone videos** (MOV/MP4) store `CreateDate` in **UTC**; exiftool shows it raw unless given
   **`-api QuickTimeUTC`**. Without it, videos sort hours away from the photos taken with them
   (a Live Photo's MOV lands 2 h before its HEIC in UTC+2). iPhone videos also have
   `Keys:CreationDate` with the zone included. Videos without a date show `0000:00:00 00:00:00`
   (not empty): test `$CreateDate =~ /^0000/` as well as `not $CreateDate`.
3. **File names** when metadata is missing: `IMG_20230105_142233`, `PXL_20230105_122233123`
   (Pixel names are reported to be in UTC: compare with the EXIF date of a photo from that phone),
   `Screenshot_20230105-142233`, WhatsApp `IMG-20230105-WA0001` (**date only**).
4. **File times** (`FileModifyDate`) last: copying, messaging and downloads reset them, so files
   without metadata otherwise get "today".

In exiftool, **later assignments win**: `'-FileName<FileModifyDate' '-FileName<CreateDate'
'-FileName<DateTimeOriginal'` uses the best date each file has.

## 4. Fill in missing dates

On a copy, before sorting. `-if` keeps existing dates; check the result with section 2.

```sh
# names with date and time (Screenshot_20230105-142233, PXL_20230105_122233123, IMG_20230105_142233)
exiftool -q -overwrite_original -ext jpg -ext png -ext heic -if 'not $DateTimeOriginal and $FileName =~ /20\d{6}[_-]?\d{6}/' '-DateTimeOriginal<FileName' -r dump
# WhatsApp-style names: date only. The naive '<FileName' turns "WA0001" into 00:01, so use noon
exiftool -q -overwrite_original -ext jpg -if 'not $DateTimeOriginal and $FileName =~ /-WA\d+/' '-DateTimeOriginal<${FileName;s/.*?(20\d\d[01]\d[0-3]\d).*/$1/} 12:00:00' -r dump
# videos named like that (stored as UTC; the given time is read as this computer's local time)
exiftool -q -overwrite_original -api QuickTimeUTC -ext mp4 -ext mov -if '(not $CreateDate or $CreateDate =~ /^0000/) and $FileName =~ /20\d{6}/' '-QuickTime:CreateDate<${FileName;s/.*?(20\d\d[01]\d[0-3]\d).*/$1/} 12:00:00' -r dump
```

With `-if`, exiftool **exits 2 when no file matched** ("files failed condition"): not an error,
but it stops `set -e` scripts. Inside `${FileName;...}` don't use `{n}` repetition (`\d{6}`): the braces end the expression early
("Invalid date/time"). Write `\d\d…` or character classes. In `-if` conditions braces are fine.

## 5. Rename and sort (copying)

```sh
exiftool -r -api QuickTimeUTC -ext+ aae -d 'sorted/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' \
  '-testname<FileModifyDate' '-testname<CreateDate' '-testname<DateTimeOriginal' \
  -tagsfromfile %d%f.HEIC '-testname<DateTimeOriginal' -tagsfromfile %d%f.JPG '-testname<DateTimeOriginal' \
  dump > plan.txt 2>/dev/null || true                       # dry run: review plan.txt
exiftool -r -api QuickTimeUTC -ext+ aae -o sorted/ -d 'sorted/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' \
  '-FileName<FileModifyDate' '-FileName<CreateDate' '-FileName<DateTimeOriginal' \
  -tagsfromfile %d%f.HEIC '-FileName<DateTimeOriginal' -tagsfromfile %d%f.JPG '-FileName<DateTimeOriginal' \
  dump 2> sort-warnings.txt
find dump -type f | wc -l; find sorted -type f | wc -l     # same count: nothing lost
(cd dump && find . -type f -exec sha256sum {} + | cut -d' ' -f1 | sort) > a.sum
(cd sorted && find . -type f -exec sha256sum {} + | cut -d' ' -f1 | sort) > b.sum
cmp a.sum b.sum && echo "same content"                    # renaming copies bytes unchanged
```

- `-o sorted/` **copies**; without it the files are moved and renamed in place.
- exiftool only handles file types it knows and **silently skips the rest** in folder scans:
  Apple's `.aae` edit files need `-ext+ aae`; other strays (`.txt`, `.json`, `.thm`) stay behind.
  The count check below catches that; list candidates before sorting with
  `find dump -type f | grep -viE '\.(jpe?g|png|heic|heif|dng|mov|mp4|aae|xmp)$'`.
- `%%-c` adds `-1`, `-2` on name collisions (bursts, same second); `%%le` = lower-case extension
  (exFAT/FAT/Windows ignore case, so `.JPG` and `.jpg` would collide).
- The two `-tagsfromfile %d%f.HEIC|JPG` lines give **Live Photo videos and sidecars** (`.MOV`,
  `.xmp`, `.aae` next to `IMG_0001.HEIC`) their photo's date and therefore the same new name; the
  video's own date is often a second off. Files without such a partner print "Error opening file"
  warnings (expected; that's why they go to `sort-warnings.txt`). Check pairs afterwards: in bursts
  the `-1` suffixes can pair up differently.
- `%Y/%m` folders; for events use `%Y/%Y-%m-%d` and rename the folders by hand later.

## 6. Fix wrong dates

```sh
exiftool -q -overwrite_original '-AllDates+=1:00' -ext jpg -ext heic -r dump           # camera clock 1 h slow
exiftool -q -overwrite_original -api QuickTimeUTC '-QuickTime:Time:All+=1:00' -ext mov -ext mp4 -r dump
exiftool -q -overwrite_original '-AllDates-=0:0:0 0:15:30' dump/IMG_0002.JPG            # Y:M:D h:m:s form
exiftool -q -overwrite_original '-FileModifyDate<DateTimeOriginal' -ext jpg -r dump     # file time = capture time
```

- `AllDates` = `DateTimeOriginal`, `CreateDate`, `ModifyDate`. **On videos it shifts only 2 of 6
  dates**; use `-QuickTime:Time:All` there (it includes `Keys:CreationDate`).
- Find the offset from a photo of a clock, or a phone photo of the same moment. Shifting by time
  zone after travel: also set `-OffsetTimeOriginal='+09:00'`.

## 7. Location and privacy

```sh
exiftool -q -overwrite_original -location:all= share/                                  # remove every location tag
exiftool -q -overwrite_original -all= --icc_profile:all -tagsfromfile @ -Orientation share/   # remove all metadata
exiftool -r -a -G1 -s -location:all share/                                             # verify: no tag lines, only the summary
exiftool -q -overwrite_original -geotag track.gpx '-geotime<${DateTimeOriginal}+02:00' -ext jpg -r dump   # add GPS
```

- **`-gps:all=` is not enough**: it leaves video locations (`UserData`/`Keys:GPSCoordinates`) and
  XMP place names (`City`). `-location:all=` removes all of them and keeps orientation.
- Removing all metadata must keep `Orientation` (else phone photos turn sideways) and the ICC
  profile (else colours shift): the second line does both. Do it on copies made for sharing.
  Files without an orientation tag print "No writable tags set" there: harmless, still stripped.
- `-geotag` matches photo times to the track's UTC times; without `-geotime` it assumes this
  computer's time zone, so give the zone the photos were taken in. Points more than 30 min from a
  track point are left untagged (`-api GeoMaxIntSecs`).

## 8. Duplicates

Never delete automatically: report, let the user decide, move duplicates to a review folder.

```sh
jdupes -r dump > exact-dupes.txt                         # identical files (byte for byte), groups
rmlint dump -o sh:review.sh -o summary:stdout -c sh:cmd='mkdir -p "$REVIEW" && mv --backup=numbered -- "$1" "$REVIEW/"'
REVIEW="$PWD/review" bash review.sh -d                   # after reading review.sh: moves duplicates, keeps originals
python3 "<skill dir>/scripts/near-dupes.py" dump            # near-duplicates (read-only)
```

- rmlint's default script **deletes**; `-c sh:cmd=…` replaces that with a move. Which copy stays
  is ranked by `-S` (default `pOma`: in the first path given, then the oldest, then alphabetical):
  list the folder to keep first. Merging into an archive: `rmlint new // archive -k -m` (`-k`
  keeps everything after `//`, `-m` lists only files in `new` that already exist in `archive`).
- `scripts/near-dupes.py` (Pillow, read-only) finds resized, recompressed (messenger) and lightly
  edited copies: 64-bit difference hashes, threshold 10. Example measurements (they vary with image content): half-size quality-70 copy
  distance 0-1, colour edit 2, HEIC at 60 % size 4, 10 % crop 10, different photos 28-30. Not rotated or heavily cropped
  copies. It suggests a keeper (most pixels, has capture date, oldest); `--csv` for a table.
- czkawka (`czkawka_cli image`) is faster on huge libraries, but its results depend on the
  images: in two test sets its presets missed messenger copies, and the flags that fixed one set
  (`-z Triangle -s Medium`) did not fix the other (`-c 8` did). Use it only as a first pass and
  check pairs with `near-dupes.py`.
- Keep the original resolution with full metadata; messenger copies (`-WA`, `IMG-…`) lost both.

## 9. Keywords and ratings

```sh
exiftool -q -overwrite_original -sep ', ' '-XMP-dc:Subject+=Holiday, Beach' '-IPTC:Keywords+=Holiday, Beach' -codedcharacterset=utf8 dump/IMG_0002.JPG
exiftool -q -overwrite_original -XMP:Rating=4 dump/IMG_0002.JPG
```

- Photo managers read XMP `Subject` and IPTC `Keywords` (Lightroom, digiKam, Windows); write both
  and `-codedcharacterset=utf8` for non-ASCII IPTC. `Rating` 0-5. RAW files: write to a sidecar
  (`exiftool -o %d%f.xmp -tagsfromfile @ -XMP-dc:Subject=… raw.dng`) instead of the RAW.
- The checksum check in section 5 holds because sorting copies files unchanged; files whose
  metadata you change later (sections 6, 7, 9) get new checksums.

## 10. Exports and complete workflows

- `references/exports.md` — Google Photos Takeout (JSON sidecars, cut-off names, `scripts/takeout-to-csv.py`),
  iCloud Photos export, phone/messenger copies.
- `references/recipes.md` — phone dump → `YYYY/MM` with log, preparing an album for sharing, merging
  two archives without duplicates.

GUI managers for browsing and tagging the result: digiKam (database, faces, keywords), Shotwell
(simple), both read the tags written here.
