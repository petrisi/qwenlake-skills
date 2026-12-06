# Complete workflows

Each runs on copies and ends with a check. Adapt folder names; read the dry-run output before the
real run.

## Phone dump → `library/YYYY/MM`, with a log

```sh
mkdir -p work && cp -a phone/. work/                       # never write into the original dump
exiftool -q -overwrite_original -ext jpg -ext png -ext heic -if 'not $DateTimeOriginal and $FileName =~ /20\d{6}[_-]?\d{6}/' '-DateTimeOriginal<FileName' -r work
exiftool -q -overwrite_original -ext jpg -if 'not $DateTimeOriginal and $FileName =~ /-WA\d+/' '-DateTimeOriginal<${FileName;s/.*?(20\d\d[01]\d[0-3]\d).*/$1/} 12:00:00' -r work
exiftool -r -api QuickTimeUTC -ext+ aae -d 'library/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' \
  '-testname<FileModifyDate' '-testname<CreateDate' '-testname<DateTimeOriginal' \
  -tagsfromfile %d%f.HEIC '-testname<DateTimeOriginal' -tagsfromfile %d%f.JPG '-testname<DateTimeOriginal' \
  work > import-log.txt 2>/dev/null || true
exiftool -r -api QuickTimeUTC -ext+ aae -o library/ -d 'library/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' \
  '-FileName<FileModifyDate' '-FileName<CreateDate' '-FileName<DateTimeOriginal' \
  -tagsfromfile %d%f.HEIC '-FileName<DateTimeOriginal' -tagsfromfile %d%f.JPG '-FileName<DateTimeOriginal' \
  work 2> import-warnings.txt
echo "work: $(find work -type f | wc -l)  library: $(find library -type f | wc -l)"
```

Files that got only a file-time date sort into the copy date's month: list them first (SKILL.md
section 2) and ask the user. `import-log.txt` maps old to new names; keep it with the library.

## Prepare an album for sharing

```sh
mkdir -p share && cp album/* share/
exiftool -q -overwrite_original -all= --icc_profile:all -tagsfromfile @ -Orientation -ext jpg -ext jpeg -ext heic -ext png share
exiftool -q -overwrite_original -location:all= share       # also covers videos
exiftool -r -a -G1 -s -location:all -Model -SerialNumber share   # expect no tag lines ("No writable tags set" above is harmless)
```

To keep the capture date (but nothing personal): add `-tagsfromfile @ -DateTimeOriginal` after
`-Orientation`. Resizing for the web is image-processing's job; do it before stripping (or strip
after, since some tools copy metadata).

## Merge a new folder into an archive without duplicates

```sh
rmlint incoming // archive -k -m -o sh:already-there.sh -o summary:stdout -c sh:cmd='mkdir -p "$REVIEW" && mv --backup=numbered -- "$1" "$REVIEW/"'
REVIEW="$PWD/already-in-archive" bash already-there.sh -d   # after reading the script
python3 "<skill dir>/scripts/near-dupes.py" incoming archive > near.txt
```

Then sort what is left in `incoming` into the archive with the dump workflow. Near-duplicates in
`near.txt` are for the user to decide (often messenger copies of archive photos).
