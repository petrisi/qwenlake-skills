## Windows: install

Ask before installing. exiftool: `winget install --id OliverBetz.ExifTool -e`. The scripts need
Python 3 with Pillow (`python -m pip install --user Pillow`), and `tzdata` for `--tz` zone names
(`python -m pip install --user tzdata`; Windows Python has no time zone database of its own).
rmlint has no Windows build and jdupes is not in winget: find exact duplicates with PowerShell
(below); `winget install qarmin.czkawka.cli` gives czkawka (`czkawka_cli`, not tested here).

## Windows: non-ASCII file names (ä, ö, CJK, emoji)

exiftool for Windows gets command-line names in the ANSI code page and **can't scan folders that
hold non-ASCII names**: with `-r DIR` such files are skipped ("Invalid filename encoding") or
handled under their 8.3 short name (`BIRD~1.JPG`), so a sorted copy silently misses files or gets
`BIRD~1.JPG` names. Check: `Get-ChildItem -Recurse -File dump | Where-Object Name -match '[^ -~]'`.
If anything is listed, pass the files in a UTF-8 argfile with `-charset FileName=utf8` instead of
`-r dump`, in every recipe (`-ext` still filters):

```powershell
$media = '.jpg', '.jpeg', '.png', '.heic', '.heif', '.dng', '.mov', '.mp4', '.aae', '.xmp'
Get-ChildItem -Recurse -File dump | Where-Object { $media -contains $_.Extension.ToLower() } | ForEach-Object FullName | Set-Content files.txt -Encoding utf8NoBOM
exiftool -charset FileName=utf8 -api QuickTimeUTC -d 'sorted/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' '-testname<FileModifyDate' '-testname<CreateDate' '-testname<DateTimeOriginal' -tagsfromfile '%d%f.HEIC' '-testname<DateTimeOriginal' -tagsfromfile '%d%f.JPG' '-testname<DateTimeOriginal' -@ files.txt > plan.txt 2>$null
exiftool -charset FileName=utf8 -api QuickTimeUTC -o sorted/ -d 'sorted/%Y/%m/%Y%m%d_%H%M%S%%-c.%%le' '-FileName<FileModifyDate' '-FileName<CreateDate' '-FileName<DateTimeOriginal' -tagsfromfile '%d%f.HEIC' '-FileName<DateTimeOriginal' -tagsfromfile '%d%f.JPG' '-FileName<DateTimeOriginal' -@ files.txt 2> sort-warnings.txt
```

## Windows: PowerShell

- Keep exiftool's `$Tag`, `${FileName;…}`, `-if` conditions and `-d` patterns in single quotes
  (`%%-c` stays as written). `2>/dev/null` is `2>$null`; no `|| true` needed, but `-if` exits 2
  when no file matched.
- **Quote every `-Tag=value` that contains a dot**: PowerShell splits such an argument at the dot
  (`-csv=takeout.csv` reaches exiftool as `-csv=takeout` `.csv`, `-GPSLatitude=60.17` as
  `-GPSLatitude=60` `.17`). Write `'-csv=takeout.csv'`, `'-GPSLatitude=60.17'`. Quote a lone `@`
  too: `-tagsfromfile '@'`.
- Counting and checksums instead of `find | wc`, `sha256sum` (after the sort above):

```powershell
"listed: $((Get-Content files.txt).Count)  sorted: $((Get-ChildItem -Recurse -File sorted).Count)"
$a = Get-Content files.txt -Encoding utf8 | ForEach-Object { (Get-FileHash -LiteralPath $_).Hash } | Sort-Object
$b = Get-ChildItem -Recurse -File sorted | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash } | Sort-Object
if (-not (Compare-Object $a $b)) { 'same content' }
Get-ChildItem -Recurse -File dump | Get-FileHash | Group-Object Hash | Where-Object Count -gt 1 | ForEach-Object { $_.Group.Path; '' } | Set-Content exact-dupes.txt
```

- **Non-ASCII values** (keywords, captions, place names) on the command line arrive as `?`. Put
  them in a UTF-8 argfile, one argument per line:

```powershell
Set-Content tags.txt '-XMP-dc:Subject+=Mökki', '-XMP-dc:Subject+=日本', '-IPTC:Keywords+=Mökki', '-codedcharacterset=utf8' -Encoding utf8NoBOM
exiftool -q -overwrite_original -@ tags.txt dump/plain.jpg
```

- Photos per year: `exiftool -r -q -q -d %Y -p '$DateTimeOriginal' dump | Group-Object | Select-Object Count, Name`;
  file types: `Get-ChildItem -Recurse -File dump | Group-Object Extension`.
- Moving duplicates to a review folder instead of rmlint's script: `Move-Item -LiteralPath <file> review\`
  for the files the user chose (never the first of a group without asking).

## Windows: Google Takeout import

The import (references/exports.md) needs the same argfile, with paths relative to the folder the
CSV was made from:

```powershell
python "<skill dir>\scripts\takeout-to-csv.py" --tz Europe/Helsinki Takeout > takeout.csv
Get-ChildItem -Recurse -File Takeout | Where-Object Extension -ne '.json' | ForEach-Object { [IO.Path]::GetRelativePath($PWD, $_.FullName).Replace('\', '/') } | Set-Content takeout-files.txt -Encoding utf8NoBOM
exiftool -charset FileName=utf8 -api QuickTimeUTC '-csv=takeout.csv' -overwrite_original -@ takeout-files.txt 2> import.txt
```

## Windows: Explorer and NTFS

- Explorer's "Date taken" column shows EXIF `DateTimeOriginal`; for videos "Media created" is the
  QuickTime `CreateDate` (UTC) shown in local time.
- NTFS ignores case (`%%le` avoids `.JPG`/`.jpg` clashes) and forbids `:` `?` `*` `"` in names;
  keep paths under 260 characters.
