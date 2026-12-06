---
name: image-processing
description: Change images with command-line tools - resize, convert formats (PNG, JPEG, WebP, AVIF, HEIC, ICO, SVG), crop and trim, rotate, compose (side-by-side, contact sheets, watermarks, text), fix transparency and colour, optimise file size for the web, and batch-process folders without touching the originals. Covers post-processing generated images, game assets (sprite sheets, pixel art, atlases), icons and favicons, and improving photographs. ImageMagick 7, libvips, jpegoptim/pngquant/cwebp/avifenc, rsvg-convert, Pillow. Not for sorting photo collections by date, metadata or duplicates (photo-organization), screenshots (screen-capture), or generating new images (image-generation).
compatibility: ImageMagick 7 (magick) recommended; libvips for very large images or big batches; Pillow as a fallback.
metadata:
  platforms: linux, windows
  requires-bins: magick|convert|vips|python3
  requires-bins-windows: magick|vips|python
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-06"
  tags: image, resize, convert, crop, trim, rotate, thumbnail, imagemagick, magick, mogrify, vips, webp, avif, heic, png, jpeg, transparency, watermark, montage, contact sheet, sprite sheet, pixel art, icon, favicon, ico, svg, optimize images, compress, batch, generated images, game assets, photo enhance
  sources: "ImageMagick 7.1.2 docs and Ubuntu 26.04 policy.xml, libvips 8.18, libwebp 1.5, libavif 1.3, libheif 1.21, jpegoptim 1.4.7, pngquant 2.18; all recipes tested 2026-12-06. Windows 11 23H2, PowerShell 7.7: ImageMagick 7.1.2-36, libvips 8.18.8, libwebp 1.6.0, jpegoptim 1.5.6 (winget), pngquant 2.17 and potrace 1.16 (official zips); recipes tested in PowerShell 2026-12-06"
---

# Image processing

## 1. Before changing anything

1. **Never overwrite originals.** Write results to a new folder (`out/`), or keep a copy. `mogrify`
   rewrites files in place unless given `-path out`.
2. **Inspect** what you have — size, format, colour space, alpha, orientation, quality:
   `magick identify -format '%f %wx%h %m %[colorspace] alpha=%A q=%Q orient=%[orientation]\n' *.jpg`
3. **Pick the tool**: ImageMagick (`magick`) for almost everything; **libvips** (`vips`,
   `vipsthumbnail`) for huge images or thousands of files (fast, low memory); specialised encoders
   for the smallest web files (references/web-optimization.md); Pillow when nothing is installed
   (it refuses images above ~179 megapixels as a "decompression bomb": for trusted files set
   `Image.MAX_IMAGE_PIXELS = None`, or use libvips).
4. **Look at the result** (`read` the output, or a downscaled copy) before reporting success.

## 2. ImageMagick 7 essentials

- The command is **`magick`** (`magick in.png out.webp`); `magick identify|mogrify|montage|compare`
  for the others. ImageMagick 6 used `convert`/`mogrify`; under 7 `convert` still runs but with
  legacy behaviour. On Windows `convert.exe` is an unrelated system tool: always `magick`.
- Order matters: read input, then operations in sequence, then the output file.
- Quote geometries in the shell: `'1600x1600>'` (`>` only shrinks, `<` only enlarges, `^` fills,
  `!` ignores aspect ratio, `%` scales).
- **Security policy limits** (`magick -list resource`, `magick -list policy`): Ubuntu 26.04 allows
  at most 32,000 px per side and 256 megapixels ("width or height exceeds limit", "cache resources
  exhausted"), forbids reading text from `@file` and images from URLs. `-limit` and `MAGICK_*_LIMIT`
  can only lower these, not raise them: use libvips for bigger images (or ask an administrator to
  change the policy file).
- Format support depends on installed codecs: `magick -list format | grep -E 'HEIC|AVIF|WEBP|JXL'`
  (`rw` = read and write, `r` = read only) — but the list is not the whole story: **HEIC (iPhone
  photos) needs libheif's HEVC plugins**, Debian/Ubuntu `libheif-plugin-libde265` to read ("No
  decoding plugin installed for this compression format" otherwise, although the list says `r`) and
  `libheif-plugin-x265` to write ("No HEVC encoder available"). Test with one real file. JPEG XL was
  not available in Ubuntu 26.04's build.

## 3. Core operations

```sh
mkdir -p out
magick in.jpg -auto-orient -resize '1600x1600>' -quality 85 out/fit.jpg     # fit inside, never enlarge
magick in.jpg -auto-orient -resize 512x512^ -gravity center -extent 512x512 out/square.jpg   # fill + crop
magick in.png -resize 50% out/half.png
magick in.png -crop 800x400+120+60 +repage out/crop.png                      # WxH+X+Y
magick in.png -fuzz 8% -trim +repage out/trimmed.png                         # cut a (near-)uniform border
magick in.jpg -rotate 90 out/rotated.jpg
magick in.png out/in.webp                                                    # convert by extension
magick in.png -background white -alpha remove -alpha off out/flat.jpg        # transparency → white for JPEG
magick in-cmyk.jpg -colorspace sRGB out/srgb.jpg                             # print CMYK → screen sRGB
magick in.heic -quality 90 out/from-heic.jpg                                 # HEIC → JPEG (needs the HEVC decoder plugin)
mkdir -p batch && magick mogrify -path batch -auto-orient -resize '1600x1600>' -quality 85 *.jpg  # batch into batch/
vipsthumbnail big/*.jpg --size 1600x1600 -o "$PWD/out/%s.jpg[Q=85,strip]"   # big batches (auto-rotates)
```

- **`-auto-orient` before resizing** photos: phones store rotation in EXIF; removing metadata
  (`-strip`, or tools that drop it) without auto-orienting first turns photos sideways.
- `vipsthumbnail -o` paths are relative to **each input file's folder**: give an absolute path
  (`"$PWD/out/…"`), or the results land in `big/out/` (or fail if that folder doesn't exist).
- JPEG has no transparency: flatten (`-background colour -alpha remove -alpha off`) or the
  transparent areas turn black.
- Keep a profile-aware sRGB result for the web (`-colorspace sRGB`); convert CMYK inputs.

## 4. Composing

```sh
magick a.png b.png +append out/side-by-side.png                 # -append for top/bottom
magick montage -label '%f' *.png -tile 4x -geometry 256x256+8+8 -background '#eeeeee' out/sheet.png
magick photo.jpg \( logo.png -resize 20% \) -gravity southeast -geometry +20+20 -composite out/marked.jpg
magick photo.jpg -gravity south -font DejaVu-Sans -pointsize 36 -fill white -stroke black -strokewidth 1 -annotate +0+30 'Caption' out/caption.jpg
magick in.png -fuzz 10% -transparent white out/cutout.png         # flat background → transparent
```

`montage` settings such as `-label` apply to the files read **after** them: put them before the
file list (after it, the sheet silently has no labels). Fonts: `magick -list font | grep Font:`
lists usable names. Removing complex backgrounds needs a
segmentation model (e.g. `rembg`), not colour keying.

## 5. Task guides (read the one you need)

- `references/web-optimization.md` — smallest JPEG/PNG/WebP/AVIF at a chosen quality, measuring it.
- `references/game-assets.md` — sprite sheets and slicing, pixel-art scaling, power-of-two
  textures, animated GIF/WebP.
- `references/icons.md` — app icons in many sizes, favicon.ico, SVG → PNG, PNG → SVG.
- `references/photos.md` — improve photographs (levels, colour, sharpen, noise), RAW files,
  post-processing generated images.

## 6. Checking results

- Dimensions/format: `magick identify out/x.jpg`; file sizes: `ls -l out/`.
- Visual difference: `magick compare -metric PSNR a.png b.png null:` (dB on stderr; 120 = identical;
  the exit status differs between ImageMagick builds, so read the value; `-metric AE` prints 0 and
  exits 0 only for identical images) or a diff image (`magick compare a.png b.png diff.png`).
  Details in references/web-optimization.md.
- Look at it: `read` the image (downscale big ones first) and describe what changed.
