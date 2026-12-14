# Installing KiCad 10

Ask the user before installing. The download is large (Windows 4.5 GB installed, most of it 3D
models). Check what is there first: `kicad-cli version` (Windows: the `$kc` lookup in SKILL.md).

## Windows

```powershell
winget install --id KiCad.KiCad --exact --accept-source-agreements --accept-package-agreements --silent --disable-interactivity
```

- Without admin rights it installs for the current user only, in
  `%LOCALAPPDATA%\Programs\KiCad\10.0`; from an elevated shell in `C:\Program Files\KiCad\10.0`.
- `bin\kicad-cli.exe` is not added to PATH: call it by full path.
- Takes about 2 minutes. The installer includes the libraries, 3D models and demos.

## Linux (Ubuntu, Debian-based)

The distribution's own package may be older (Ubuntu 26.04: KiCad 9). For KiCad 10, the
official PPA:

```sh
sudo add-apt-repository -y ppa:kicad/kicad-10.0-releases
sudo apt-get install -y --no-install-recommends kicad kicad-symbols kicad-footprints kicad-templates
```

- `--no-install-recommends` leaves out the 3D models (`kicad-packages3d`, 3.3 GB). Add it for
  realistic renders and STEP files with parts. `kicad-demos` has example projects.
- Other distributions and Flatpak: kicad.org/download. Flatpak runs the CLI as
  `flatpak run --command=kicad-cli org.kicad.KiCad`; its config, library tables, footprints and
  demos are inside the Flatpak (config under `~/.var/app/org.kicad.KiCad/config/kicad`), not at
  the paths below. This skill was not tested with Flatpak.

## Global library tables (needed once, also after an install)

KiCad writes its global symbol and footprint library tables when the GUI first starts. Without
them kicad-cli reports every part as "library not found" in ERC and DRC. Copy them from the
template folder if they are missing:

```sh
mkdir -p ~/.config/kicad/10.0
for t in fp-lib-table sym-lib-table; do [ -f ~/.config/kicad/10.0/$t ] || cp /usr/share/kicad/template/$t ~/.config/kicad/10.0/; done
```

```powershell
$k = Split-Path (Split-Path $kc)
New-Item -ItemType Directory -Force "$env:APPDATA\kicad\10.0" | Out-Null
foreach ($t in 'fp-lib-table','sym-lib-table') { if (-not (Test-Path "$env:APPDATA\kicad\10.0\$t")) { Copy-Item "$k\share\kicad\template\$t" "$env:APPDATA\kicad\10.0\" } }
```

Never overwrite existing tables: the user may have added libraries to them. (The first start of
the KiCad GUI shows a "KiCad Setup" wizard; kicad-cli doesn't need it.)

## Verify

Copy a demo project and run the checks on it (Linux `/usr/share/kicad/demos`, Windows
`<KiCad>\10.0\share\kicad\demos`):

```sh
rm -rf /tmp/kicad-check && cp -r /usr/share/kicad/demos/pic_programmer /tmp/kicad-check && cd /tmp/kicad-check
kicad-cli version
kicad-cli sch erc -o erc.rpt pic_programmer.kicad_sch
kicad-cli pcb drc --schematic-parity -o drc.rpt pic_programmer.kicad_pcb
kicad-cli pcb render -o top.png pic_programmer.kicad_pcb
```

Expected: `10.0.x`, `Found 0 violations` from both checks, and a PNG of the board. Dozens of
library errors (one per part): the tables above are missing.

## Remove

Windows: `winget uninstall --id KiCad.KiCad`. Linux: `sudo apt-get remove kicad kicad-symbols
kicad-footprints kicad-templates` and `sudo add-apt-repository --remove ppa:kicad/kicad-10.0-releases`.
