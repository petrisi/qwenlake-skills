# Game assets

```sh
mkdir -p out frames
magick montage frames/walk-*.png -tile 8x -geometry +0+0 -background none out/walk-sheet.png   # frames → sheet
magick out/walk-sheet.png -crop 64x64 +repage frames/split-%02d.png                           # sheet → 64×64 frames
magick sprite.png -filter point -resize 400% out/sprite-4x.png                                # pixel art: sharp pixels
magick tile.png -gravity center -background none -extent 512x512 out/tile-512.png             # pad to power of two
magick -delay 8 -loop 0 -dispose previous frames/walk-*.png out/walk.gif                      # animated GIF
magick -delay 8 -loop 0 frames/walk-*.png -define webp:lossless=true out/walk.webp            # animated WebP
magick in.png -alpha extract out/alpha-mask.png                                               # inspect the alpha channel
```

- Pixel art: always `-filter point` (nearest neighbour) and whole-number scales (200%, 400%); any
  other filter blurs. Don't save pixel art as JPEG.
- `montage` sorts files as given: name frames with zero-padded numbers (`walk-01.png`) so `*`
  expands in order. `-geometry +0+0` keeps the frames' own size with no gaps; add `+2+2` and
  `-background none` for padding between tiles.
- `-tile 8x` always makes rows 8 tiles wide: with fewer frames (or a last row that isn't full) the
  sheet is padded with empty tiles, and `-crop` gives those back as blank frames. Use `-tile Nx`
  with N = frame count for a single row, or ignore the blank frames when splitting.
- Engines often want power-of-two (256, 512, 1024) or multiple-of-4 sizes for compressed textures;
  pad (`-extent`), don't stretch.
- Keep transparency: `-background none` when extending/padding; check with
  `magick identify -format '%[channels]\n' file.png` (`srgba` has alpha).
- Fringes around cut-out sprites usually come from premultiplied/unpremultiplied alpha mixing or
  JPEG sources; re-export from the source with straight alpha, or erode the edge slightly.
