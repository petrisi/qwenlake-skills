## Linux: install

| Family | Packages |
|---|---|
| Debian, Ubuntu | `imagemagick libvips-tools jpegoptim pngquant webp libavif-bin libheif-examples librsvg2-bin potrace`; HEIC: `libheif-plugin-libde265` (read), `libheif-plugin-x265` (write) |
| Fedora | `ImageMagick vips-tools jpegoptim pngquant libwebp-tools libavif-tools libheif-tools librsvg2-tools potrace` |
| Arch | `imagemagick libvips jpegoptim pngquant libwebp libavif libheif librsvg potrace` |

Ask before installing. Check versions: `magick -version` (7.x expected; Debian/Ubuntu releases before
2025 shipped ImageMagick 6 — there use `convert`, `mogrify`, `identify`, `montage`, `compare`
with the same options), `vips --version`.

## Linux: ImageMagick policy

The system policy is `/etc/ImageMagick-7/policy.xml` (`/etc/ImageMagick-6/` on older releases).
Distributions differ: older Debian/Ubuntu policies blocked PDF/PS/EPS ("not authorized"); Ubuntu
26.04 allows PDF (through Ghostscript) but blocks `@file` and URL inputs and caps size and memory.
`magick -list policy` shows what applies. Changing it needs root and loosens protection against
malicious files: ask the user, or use libvips (`vips`, `vipsthumbnail`) and `pdftoppm -png` (PDF
pages) instead.

## Linux: libvips

```sh
mkdir -p out                                    # vips (like magick) does not create folders
vips copy in.tif out/in.png                     # convert
vipsthumbnail in.jpg --size 800x800 -o "$PWD/out/%s.webp[Q=80]"   # -o is relative to the input's folder
vips resize huge.tif out/half.tif 0.5
vipsheader -a in.jpg | head                     # dimensions and metadata
```

libvips streams images: it handles hundreds of megapixels in little memory and is several times
faster than ImageMagick for thumbnails.
