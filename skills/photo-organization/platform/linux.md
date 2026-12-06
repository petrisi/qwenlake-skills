## Linux: install

| Family | Packages |
|---|---|
| Debian, Ubuntu | `libimage-exiftool-perl jdupes rmlint python3-pil` (the near-duplicate script reads HEIC and RAW through ImageMagick when Pillow can't) |
| Fedora | `perl-Image-ExifTool jdupes rmlint python3-pillow` |
| Arch | `perl-image-exiftool jdupes rmlint python-pillow` |

Ask before installing. Distribution exiftool versions lag (Ubuntu 26.04: 13.50); new camera models
and Takeout quirks are handled in newer releases: `exiftool -ver`, upstream tarball from exiftool.org
runs without installing (`perl exiftool …`).

## Linux: file systems

- Memory cards and USB disks are often **exFAT/FAT32**: no `:` `?` `*` `"` in names (the naming
  patterns here use none), names are case-insensitive (`%%le` avoids `.JPG`/`.jpg` clashes), FAT
  stores file times in local time with 2-second steps. Sort onto the Linux disk, then copy.
- Folders shared with Windows (NTFS via ntfs3, SMB): same name rules; keep paths under 260
  characters.
- `cp -a` keeps file times (useful as a last-resort date); plain `cp` resets them.
