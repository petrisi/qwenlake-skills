# Web optimisation

Goal: the smallest file that still looks right at the size it is shown. Resize first (a 4000 px
photo shown at 800 px wastes most of its bytes), then encode.

```sh
mkdir -p out
magick in.jpg -auto-orient -resize '1600x1600>' -strip -quality 82 -sampling-factor 4:2:0 -interlace JPEG out/in.jpg
mkdir -p opt && jpegoptim --strip-all --all-progressive --max=82 --dest=opt *.jpg   # re-encode JPEGs into opt/
pngquant --quality=65-85 --skip-if-larger --output out/icon.png icon.png  # lossy PNG (palette), keeps alpha
cwebp -q 80 in.png -o out/in.webp                                     # WebP; -lossless for UI/line art
avifenc -q 60 -s 6 in.png out/in.avif                                 # AVIF: smaller, slower to encode
```

- Photos: JPEG quality 75–85, WebP 75–82, AVIF 50–65. UI, text, icons, pixel art: PNG (or lossless
  WebP); JPEG blurs sharp edges.
- `--max` in jpegoptim only lowers quality; files already below it are just optimised losslessly.
  With `--dest` it refuses to replace a file that already exists there ("target file already
  exists", non-zero exit): use an empty folder, or add `--overwrite`.
- `pngquant` exits with status 98/99 when it skips a file (`--skip-if-larger`, quality not reachable):
  not an error, the original is the better file.
- Strip metadata for the web (`-strip`, `--strip-all`) but auto-orient photos first.

Measure, don't guess:

```sh
ls -l in.png out/in.webp out/in.avif
magick compare -metric PSNR in.png out/in.webp null: 2>&1 || true; echo   # dB; prints to stderr
```

- PSNR in dB: identical images print 120; ~40 and above is very hard to tell apart; 30–35 shows
  on close inspection (measured: JPEG quality 95 → 36 dB, quality 60 → 31 dB on a detailed image).
- `magick compare` exit status is not a reliable "same/different" signal and **differs between
  builds**: 2 = error; for identical images PSNR exits 1 on Ubuntu's 7.1.2-18 (it prints `120 (1)`)
  but 0 on 7.1.2-36 (Windows), and SSIM exits 1 there even for identical images. Judge by the
  printed value; for a yes/no identity check use `-metric AE` (prints `0 (0)` and exits 0 only when
  identical, in both builds). In scripts with `set -e` add `|| true`.
- In ImageMagick 7.1.2 `-metric SSIM` prints a **dissimilarity**, not the usual SSIM where 1.0
  means identical: the normalised value in parentheses is 0 for identical images, and the leading
  number is the same value scaled by 65535 (Q16 builds).

Serve several formats with `<picture>` (AVIF, WebP, JPEG fallback) when the site supports it.
