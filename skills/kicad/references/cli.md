# kicad-cli: checks and exports

`kicad-cli` (Windows: `& $kc`, see SKILL.md). Run it in the project folder; pass the
`.kicad_sch` of the **root** sheet (same name as the `.kicad_pro`) and the `.kicad_pcb`.
`kicad-cli <command> --help` lists every option.

## ERC and DRC

```sh
kicad-cli sch erc --format json -o erc.json project.kicad_sch
kicad-cli pcb drc --format json --schematic-parity -o drc.json project.kicad_pcb
```

- Both exit 0 even when they find violations; the console line says `Found N violations`.
  Add `--exit-code-violations` for exit code 5 when there are any.
- Counts from the JSON (Python is installed with KiCad: Linux `python3`, Windows
  `<KiCad>\10.0\bin\python.exe`, or any Python):

```sh
python3 -c "import json; d=json.load(open('erc.json')); v=[x for s in d['sheets'] for x in s['violations']]; print(len(v), 'ERC'); [print(x['severity'], x['type'], x['description']) for x in v[:20]]"
python3 -c "import json; d=json.load(open('drc.json')); print(len(d['violations']), 'DRC,', len(d['unconnected_items']), 'unconnected,', len(d['schematic_parity']), 'parity'); [print(x['type'], x['description'], [i['description'] for i in x['items']]) for x in (d['violations']+d['unconnected_items']+d['schematic_parity'])[:20]]"
```

- `schematic_parity` lists differences between schematic and board: `net_conflict`
  (net renamed on one side only), `footprint_symbol_mismatch` (footprint, value or DNP flag),
  missing or extra parts.
- `lib_footprint_mismatch`: the board's copy of a footprint differs from the library.
- Every part reports "does not include the footprint library" or "symbol library not found":
  the global library tables are missing, see `references/install.md`. Not the design's fault.
- `--refill-zones --save-board`: refill copper zones and save the board (rewrites the zone
  polygons in the file).

## Netlist, BOM, positions

```sh
kicad-cli sch export netlist -o project.net project.kicad_sch
kicad-cli sch export bom -o bom.csv project.kicad_sch
kicad-cli pcb export pos --format csv --units mm -o pos.csv project.kicad_pcb
```

BOM columns and grouping: `--fields "Reference,Value,Footprint,${QUANTITY},${DNP}"`,
`--group-by Value` (in PowerShell put `${…}` in single quotes).

## Fabrication files

```sh
kicad-cli pcb export gerbers -o fab/ project.kicad_pcb
kicad-cli pcb export drill -o fab/ project.kicad_pcb
```

Gerbers use the board's own plot settings (layers, options). Zip `fab/` for the board house.

## Documents and 3D

```sh
kicad-cli sch export pdf -o schematic.pdf project.kicad_sch
kicad-cli sch export svg -o svg/ project.kicad_sch
kicad-cli pcb export step -o board.step project.kicad_pcb
kicad-cli pcb render --side top -w 1600 --height 900 -o top.png project.kicad_pcb
```

- `pcb export step` exits with code 2 when some 3D models could not be added (missing, or VRML
  only); the STEP file is still written. Read the messages; `--subst-models` uses STEP models
  in place of VRML ones where they exist.
- `pcb render`: `--side top|bottom|left|right|front|back`, `--rotate '-45,0,45'` (isometric),
  `--quality high`. Works without a display. Parts show as bare pads when the 3D models are not
  installed (Linux package `kicad-packages3d`).
- `jobset run --file x.kicad_jobset project.kicad_pro` runs the project's saved output jobs.
