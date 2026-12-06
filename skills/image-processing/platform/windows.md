## Windows (not yet verified on a Windows machine)

Install: `winget install ImageMagick.ImageMagick` (adds `magick`), libvips from its GitHub release
zip, encoders `winget install Google.Libwebp` or the libavif release; Pillow via `pip install Pillow`.

- Use **`magick`** only: `convert.exe` is a Windows filesystem tool (FAT → NTFS), not ImageMagick.
- PowerShell quoting: geometry and parentheses are special — `'1600x1600>'` and `'('` / `')'`
  in single quotes (instead of `\(` `\)`), e.g.
  `magick photo.jpg '(' logo.png -resize 20% ')' -gravity southeast -composite out\marked.jpg`.
- Batches: `Get-ChildItem *.jpg | ForEach-Object { magick $_.FullName -auto-orient -resize '1600x1600>' "out\$($_.Name)" }`
  or `magick mogrify -path out ...` (create `out` first).
- Fonts are named as Windows fonts (`-font Arial`); list them with `magick -list font`.
