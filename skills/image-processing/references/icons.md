# Icons

Start from the biggest, sharpest source: an SVG, or a square PNG of at least 1024 px.

```sh
mkdir -p out
rsvg-convert -w 1024 -h 1024 icon.svg -o out/icon-1024.png                     # SVG → PNG (best renderer)
for s in 16 32 48 64 128 256 512; do magick out/icon-1024.png -resize ${s}x${s} out/icon-$s.png; done
magick out/icon-1024.png -define icon:auto-resize=256,128,64,48,32,16 out/favicon.ico   # multi-size ICO
magick out/icon-1024.png -resize 180x180 out/apple-touch-icon.png                # iOS home screen
magick logo.png -alpha remove -threshold 50% out/logo.pbm && potrace -s out/logo.pbm -o out/logo.svg  # PNG → SVG
```

- Small sizes (16–32 px) often need a simplified design; scaling a detailed 1024 px icon down can
  turn to mush. Check them at 100% zoom.
- `rsvg-convert` (librsvg) renders SVG more faithfully than ImageMagick's built-in SVG reader; use it
  for icons.
- `potrace` vectorises **black-and-white** shapes (logos, glyphs): threshold first; photos and
  gradients don't vectorise sensibly. Colour logos: one potrace pass per colour.
- Square and transparent: pad non-square art with `-gravity center -background none -extent NxN`.
- Platform icon sets (Android adaptive icons, iOS asset catalogs) have their own size tables:
  generate them from the 1024 px master with the loop above.
