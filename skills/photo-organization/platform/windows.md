## Windows (unverified)

- exiftool: `winget install OliverBetz.ExifTool` (installer, adds `exiftool` to PATH), or the
  zip from exiftool.org: rename `exiftool(-k).exe` to `exiftool.exe` (the `(-k)` name waits for a
  key press after every run) and keep the `exiftool_files` folder next to it.
- PowerShell quoting: use single quotes for `'-FileName<DateTimeOriginal'` and `-d` patterns
  (`'%Y\%m\%Y%m%d_%H%M%S%%-c.%%le'` - `\` or `/` both work); in cmd.exe use double quotes and
  double every `%` again inside .bat files.
- Duplicates: `jdupes` has Windows builds (GitHub releases); rmlint does not.
  The Python scripts run with Python 3 + Pillow (`pip install pillow`; ImageMagick for HEIC/RAW).
- Explorer's "Date taken" column reads EXIF `DateTimeOriginal`; for videos it shows "Media created"
  from QuickTime `CreateDate` converted to local time.
- NTFS names are case-insensitive; avoid `:` and paths over 260 characters.
