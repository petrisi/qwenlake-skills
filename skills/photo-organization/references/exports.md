# Cloud and messenger exports

## Google Photos (Takeout)

What arrives: zip files with `Takeout/Google Photos/<album or "Photos from YYYY">/`, the media files
and a JSON sidecar per file. Photos usually keep their EXIF; the JSON matters for files without it
(screenshots, messenger images, scans, some videos) and for dates or places edited in Google Photos.

- Sidecar names: `IMG_1234.jpg.json` (older) or `IMG_1234.jpg.supplemental-metadata.json` (newer).
  **Long names are cut** at about 46-51 characters (reports differ by one), so the suffix may read
  `.supplemental-metada.json`, `.suppl.json` or just `.json`, and long media names are shortened
  too. The JSON's `"title"` keeps the original full name: match on that, not on the file name.
- Duplicates: the second `IMG_1234.jpg` becomes `IMG_1234(1).jpg` with sidecar
  `IMG_1234.jpg.supplemental-metadata(1).json` (the number moves to the end).
- Edited versions: `IMG_1234-edited.jpg` (localised: `-bearbeitet`, `-modifié`, …) without own sidecar.
- Live Photos / motion photos: `IMG_1234.HEIC` + `IMG_1234.MP4`, one sidecar.
- `photoTakenTime.timestamp` is **UTC seconds**; `geoData` is `0.0, 0.0` when unknown
  (`geoDataExif` may hold the camera's value). `metadata.json` files describe albums.
- Albums are folders holding copies of the same photos as `Photos from YYYY`: deduplicate (exact
  copies, `jdupes`) after merging.

```sh
python3 "<skill dir>/scripts/takeout-to-csv.py" --tz Europe/Helsinki Takeout > takeout.csv   # read-only; summary on stderr
exiftool -api QuickTimeUTC -csv=takeout.csv -overwrite_original -r Takeout 2> import.txt || true   # on a COPY of the export
exiftool -r -q -q -if 'not $DateTimeOriginal and (not $CreateDate or $CreateDate =~ /^0000/)' -p '$Directory/$FileName' --ext json Takeout || true   # still undated (exit 2 = none)
```

- `--tz`: the zone where the photos were taken (default: this computer's). Writes
  `DateTimeOriginal` + `OffsetTimeOriginal` for images, `QuickTime:CreateDate` (UTC) for videos,
  and GPS unless 0,0. Fills only missing values; `--overwrite` makes Google's values win.
- `-r` is required (the export is nested). The CSV's `SourceFile` paths must match the paths
  exiftool sees: run the import from the same folder, against the same folder name the CSV was
  made from. Copy the export first and generate the CSV from the copy; a renamed copy updates
  0 files and reports "No SourceFile … in imported CSV" for every file. With matching paths those
  lines mean files without a sidecar (the script lists them too).
- Then sort with the normal rename (SKILL.md section 5); leave the JSON files behind.

## iCloud Photos

- Downloading from iCloud.com or the Windows app gives originals with EXIF (HEIC + MOV); the file
  times are the download time. Use EXIF/QuickTime dates (with `-api QuickTimeUTC`).
- The data export (privacy.apple.com) ships `Photos/` plus `Photo Details.csv` files with columns
  reported as `imgName, fileChecksum, favorite, hidden, deleted, originalCreationDate, viewCount,
  importDate` (albums: separate CSVs). Not verified here: open one, check the date format, and
  convert it into an exiftool CSV (`SourceFile,DateTimeOriginal`) only for files without EXIF dates.

## Messengers and other copies

- WhatsApp/Signal/Telegram images: metadata removed, resized and recompressed; WhatsApp names carry
  the date only (`IMG-20230105-WA0001.jpg`, SKILL.md section 4). Prefer the original from the
  sender's phone; near-duplicate search finds the pairs.
- Screenshots: no EXIF; date in the name. PNG can hold EXIF dates (exiftool writes them).
- Scans: date unknown or approximate: set a convention with the user (e.g. `YYYY:01:01 00:00:00` for
  "some time in YYYY") and record it in a keyword (`date-approximate`).
