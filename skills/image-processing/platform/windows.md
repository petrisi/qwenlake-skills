## Windows: install

Ask before installing. `winget install --id <id> -e`:

| Tool | winget id | Notes |
|---|---|---|
| ImageMagick 7 | `ImageMagick.ImageMagick` | also covers AVIF (read/write), HEIC (read only) and SVG (built-in librsvg) |
| libvips | `libvips.libvips` | its `WinGet\Links` shims fail (exit `-1073741515`, DLL not found): see below |
| cwebp | `Google.Libwebp` | |
| jpegoptim | `TimoKokkonen.Jpegoptim` | |
| exiftool | `OliverBetz.ExifTool` | |

Not in winget: pngquant (zip from pngquant.org, version 2.17 from 2021) and potrace (zip from
potrace.sourceforge.net), both unsigned; Ghostscript (PDF input, ghostscript.com). Instead of `avifenc` and `rsvg-convert` use
`magick`: `magick in.png -quality 60 out\in.avif`,
`magick -background none -density 1536 icon.svg -resize 1024x1024 out\icon-1024.png`.
Pillow: `python -m pip install --user Pillow` (`pillow-heif` to write HEIC).

Each shell command is a new PowerShell, so put this line in front of every vips command:

```powershell
$env:Path = (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\libvips.libvips_*\vips-dev-*\bin" -Directory -ErrorAction Ignore | Select-Object -First 1 -ExpandProperty FullName) + ";$env:Path"
```

## Windows: ImageMagick differences

- Use **`magick`** only: `convert.exe` is a Windows filesystem tool (FAT → NTFS).
- The Windows build has **no security policy** and practically no size limits: the Ubuntu limits in
  §2 (32,000 px, 256 MP, `@file`, URLs) don't apply. Huge images then use lots of memory and disk;
  prefer libvips for them.
- Fonts are Windows font names (`-font Arial`); list them with `magick -list font | Select-String 'Font:'`.

## Windows: PowerShell

- **Quote colours**: an unquoted `#` starts a comment and drops the rest of the line (`'#eeeeee'`).
- Quote `'1600x1600>'` and use `'('` `')'` for parentheses; `^`, `%` and commas need no quotes.
- Wildcards: `magick`, `mogrify`, `montage` and jpegoptim expand `*.jpg` themselves; vips doesn't:
  pass `(Get-ChildItem big\*.jpg).FullName`. vipsthumbnail's `-o` needs an absolute path: `"$PWD\out\%s.jpg[Q=85,strip]"`.
- `magick compare` prints the metric on stderr: `magick compare -metric PSNR a.png b.png null: 2>&1 | Out-String`.
  In this build (7.1.2-36) PSNR and AE exit 0 for identical images and 1 when they differ; SSIM
  exits 1 either way. Judge by the printed value.

```powershell
New-Item -ItemType Directory -Force out | Out-Null
Get-ChildItem *.jpg | ForEach-Object { magick $_.FullName -auto-orient -resize '1600x1600>' "out\$($_.Name)" }
magick photo.jpg '(' logo.png -resize 20% ')' -gravity southeast -geometry +20+20 -composite out\marked.jpg
magick montage -label '%f' *.png -tile 4x -geometry 256x256+8+8 -background '#eeeeee' out\sheet.png
New-Item -ItemType Directory -Force opt | Out-Null
jpegoptim --strip-all --all-progressive --max=82 --dest=opt *.jpg     # --dest must not hold the files yet
```
