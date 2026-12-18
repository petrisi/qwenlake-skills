---
name: kicad
description: KiCad 10 electronics design (EDA) - install KiCad, edit schematics (.kicad_sch) and PCB boards (.kicad_pcb), run ERC and DRC with kicad-cli, export Gerbers, drill files, BOM, pick-and-place, PDF/SVG, STEP and 3D PNG renders, find footprints and symbols or add them from LCSC, SnapMagic or manufacturer libraries. Use for circuit boards, schematics, footprints, netlists, PCB fabrication files, or installing and repairing KiCad. Not for 3D mechanical CAD (build123d), SPICE-only work, or ordering boards.
metadata:
  platforms: linux, windows
  tags: kicad, eda, pcb, schematic, kicad-cli, erc, drc, gerber, drill, bom, footprint, symbol, netlist, electronics, circuit board
  verified-linux: "2026-12-14"
  verified-windows: "2026-12-14"
  sources: "KiCad 10.0.8 (winget KiCad.KiCad) and 10.0.9 (ppa:kicad/kicad-10.0-releases), kicad-cli --help, the bundled pic_programmer demo; checked 2026-12-14"
---

# KiCad

KiCad 10 keeps a design in plain-text files: `<name>.kicad_pro` (project), `.kicad_sch`
(schematic, one file per sheet), `.kicad_pcb` (board), `sym-lib-table`/`fp-lib-table` (project
libraries). `kicad-cli` checks and exports them without the GUI.

## Find kicad-cli

- Linux: `kicad-cli` on PATH (`/usr/bin/kicad-cli`).
- Windows: not on PATH. Per-user install (winget without admin) or all users:

```powershell
$kc = @("$env:LOCALAPPDATA\Programs\KiCad\10.0\bin\kicad-cli.exe", "C:\Program Files\KiCad\10.0\bin\kicad-cli.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
& $kc version
```

Not found, older than 10, or ERC/DRC report errors like "does not include the footprint
library" on every part: read `references/install.md` (the global library tables are missing).

## Changing a design

1. **Check first.**
   - The KiCad GUI must not have the files open (it overwrites them on save): a lock file
     `~<name>.kicad_pcb.lck` / `~<name>.kicad_sch.lck` next to them means it does, or that KiCad
     crashed. Ask the user to close KiCad; never delete a lock file yourself.
   - Back up: copy the project folder next to it (`<project>-backup`), not into it. Skip this
     when the project is in git with no uncommitted changes.
   - Run ERC and DRC (`references/cli.md`) and note the counts: the design may already have
     violations.
2. **Edit the text files directly.** Search for the part (`"Reference" "R18"`) or net and change
   only those lines; never rewrite or reformat a whole file. Formats and recipes:
   `references/editing.md`.
3. **Change the schematic and the board together.** kicad-cli cannot update the board from
   the schematic; a value, footprint, DNP flag or net name must be changed in both files.
4. **Check again:** ERC, and DRC with `--schematic-parity`. If you moved a pad, track or via on a
   board with copper zones, add `--refill-zones --save-board` to that DRC: the zone fill stored
   in the file is stale, and DRC on it reports clearance and solder-mask errors that a refill
   removes. kicad-cli can refill; don't leave it to the GUI. Done only when the counts are not
   higher than before and the parity list is empty. Fix what you broke; mention what was there
   before.
5. Report what changed, in which files, and the ERC/DRC counts before and after.

## A new board

**Before starting, tell the user what is realistic.** You can write the schematic and place the
parts. Routing every track by coordinates in text is slow and rarely converges; the KiCad GUI's
interactive router does it in minutes. Agree on the scope and the first step with the user.

Work in small steps. Each step ends with something the user can check, then wait for their go-ahead:

1. **Facts, once.** Parts, footprints (KiCad's own first: `references/libraries.md`), pin
   assignments. Write them to `notes.md` in the project. Later steps and sessions use the notes;
   don't research again what they already hold.
2. **Schematic.** Symbols, nets, ERC clean.
3. **Placement.** Board outline and footprints with their pads' nets, no tracks. Alternatively,
   the user runs "Update PCB from Schematic" (F8) in the GUI, which brings the footprints and
   nets in for them. DRC: only unconnected items expected.
4. **Routing, only if the user wants it from you.** A few nets at a time, DRC after each.

After each step show the user: what changed, the ERC/DRC counts, and a render
(`references/cli.md`). Check for lock files before every write: the user may have opened the
project in KiCad meanwhile. Never generate a whole board, routing included, in one script. If
the same problem survives two fixes, stop, show what you have and ask.

## Footprints, symbols and 3D models

Which footprint fits a part, a part KiCad doesn't have, or a downloaded library to add:
`references/libraries.md`. Search KiCad's own libraries first; add other libraries to the
project, not to the global tables.

## Outputs

Gerbers + drill for fabrication, BOM, pick-and-place, PDF/SVG of the schematic, STEP, and a PNG
render of the board (look at it with your image tool): `references/cli.md`.
