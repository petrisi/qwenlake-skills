# Photographs and generated images

Start from the original, work on a copy, and compare before/after side by side
(`magick before.jpg after.jpg +append compare.jpg`), then look at it.

```sh
mkdir -p out
magick in.jpg -auto-orient -auto-level out/levels.jpg                    # stretch to full tonal range
magick in.jpg -auto-orient -white-balance out/wb.jpg                     # neutralise a colour cast
magick in.jpg -auto-orient -auto-gamma -modulate 100,112 out/punchy.jpg  # brightness,saturation (%)
magick in.jpg -auto-orient -clahe 25x25%+128+2 out/local-contrast.jpg     # local contrast (dull/hazy)
magick in.jpg -auto-orient -enhance out/denoised.jpg                     # light noise reduction
magick in.jpg -auto-orient -resize '2000x2000>' -unsharp 0x0.8+0.8+0.02 out/sharp.jpg   # sharpen after resizing
magick in.dng -auto-orient out/from-raw.jpg                              # RAW via libraw (basic development)
```

- Do one adjustment at a time and look; automatic operators can overdo it on already good photos.
- Sharpen last, after resizing, and gently: halos at edges mean too much.
- RAW (`.dng .cr2 .nef .arw`): ImageMagick gives a neutral, basic conversion. For real development
  use darktable-cli or rawtherapee-cli if installed.

## Generated images (post-processing)

```sh
mkdir -p out
magick gen.png -fuzz 6% -trim +repage out/trimmed.png                                  # remove borders/padding
magick gen.png -resize 1200x630^ -gravity center -extent 1200x630 out/og-card.png       # exact size: fill + crop
magick gen.png -resize 1080x1080 -background '#ffffff' -gravity center -extent 1080x1080 out/square-pad.png  # exact size: pad
magick gen.png -strip -quality 80 out/gen.webp                                         # web format, no metadata
```

- Generators often embed their parameters (prompt, seed, model) in PNG text chunks or EXIF:
  `-strip` removes them; check with `exiftool gen.png` before publishing.
- Check for artefacts at 100% zoom (hands, text, edges) before publishing; enlarging does not add
  detail — use a dedicated upscaler model if the user wants more resolution.
