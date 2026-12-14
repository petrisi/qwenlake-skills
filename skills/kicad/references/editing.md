# Editing KiCad 10 files

Both files are S-expressions, one item per line, tab-indented. Find things with search
(`"Reference" "R18"`, `(net "/PC-DATA-IN")`) and edit only the lines needed. Keep the brackets
balanced; after every edit run the checks in `references/cli.md` — a broken file makes kicad-cli
fail with a parse error and line number.

## A part in the schematic (`.kicad_sch`)

```
(symbol
	(lib_id "Device:R")
	(at 120.65 63.5 90)
	(unit 1)
	...
	(dnp no)
	(uuid "…")
	(property "Reference" "R18" …)
	(property "Value" "220" …)
	(property "Footprint" "Resistor_THT:R_Axial_DIN0207_L6.3mm_D2.5mm_P10.16mm_Horizontal" …)
```

The flags (`in_bom`, `on_board`, `dnp`) come **before** the properties: search back from the
`"Reference"` line to the `(symbol` that opens the block. A part can be on any sheet: search all
`.kicad_sch` files of the project. Parts with several units (`(unit 2)`, U1A/U1B) have one block
per unit: change each.

## The same part on the board (`.kicad_pcb`)

```
(footprint "Resistor_THT:R_Axial_DIN0207_L6.3mm_D2.5mm_P10.16mm_Horizontal"
	(layer "F.Cu")
	(uuid "…")
	(at 152.4 68.58 90)
	(property "Reference" "R18" …)
	(property "Value" "220" …)
	…
	(attr through_hole)
	(fp_line …) …
	(pad "1" thru_hole circle
		(at 0 0 90)
		…
		(net "Net-(Q2-C)")
```

Here `(attr …)` comes **after** the properties. Pads name their net directly: `(net "GND")`.

## Recipes

| Change | Schematic | Board |
|---|---|---|
| Value | `(property "Value" "330"` | same line in the footprint |
| Do not populate | `(dnp no)` → `(dnp yes)` | add `dnp` to the attr: `(attr through_hole dnp)` (or `(attr smd dnp)`) |
| Not in BOM | `(in_bom no)` | `exclude_from_bom` in the attr |
| Rename a net | the label text: `(label "PC-DATA-IN"` (also `global_label`, `hierarchical_label` with the same name in other sheets and the sheet pin) | every `(net "/PC-DATA-IN")` → `(net "/PC-RXD")`: pads, tracks (`segment`, `arc`), `via`, `zone` |
| Footprint | `(property "Footprint" "Lib:Name"` | see below |

Board net names: a local label in the root sheet is `/NAME`, in a sub-sheet `/sheet/NAME`;
global labels and power symbols (`VCC`, `GND`) have no `/`; a `/` inside a name is written
`{slash}`. Nets without a label are named after a pin (`Net-(D1-K)`): to rename one, add a label in
the schematic and use the new name on the board.

## Swapping a footprint on the board

The board keeps a full copy of each footprint, so changing the name alone leaves the old pads.
The library file is `<footprints dir>/<Lib>.pretty/<Name>.kicad_mod` (Linux
`/usr/share/kicad/footprints`, Windows `<KiCad>\10.0\share\kicad\footprints`).

1. Replace the footprint name on its first line with `"Lib:Name"`.
2. Keep from the old block: `layer`, `uuid`, `at`, and the `property` items (Reference, Value,
   Footprint — set Footprint to the new `Lib:Name`, Datasheet, …).
3. Replace everything else (`descr`, `tags`, `attr`, every `fp_*`, `pad`, `model`) with the items
   from the library file. Then in each pad:
   - if the footprint is rotated (third number of its `at`, e.g. 90), add the same angle to the
     pad's `at`: library `(at 7.62 0)` → `(at 7.62 0 90)`;
   - add the old pad's `(net "…")` by pad number, and a new `(uuid "…")` to each pad and drawing.
4. Run DRC with `--schematic-parity`. Pads that moved leave tracks with a loose end
   (`track_dangling`, unconnected items): move that track end (`(start x y)` or `(end x y)` of the
   `segment` at the old pad position) to the new pad position. For a footprint at `(at X Y a)` and
   a library pad at `(at x y)`: board x = X + x·cos a + y·sin a, board y = Y − x·sin a + y·cos a
   (a = 90: X + y, Y − x). Example: R18 at `(at 152.4 68.58 90)`, pad 2 moved from 10.16 to 7.62 →
   track end `(end 152.4 58.42)` becomes `(end 152.4 60.96)`.
   Copper zones need a refill: `kicad-cli pcb drc --refill-zones --save-board …` rewrites the board.

When the footprint is very different, or the board is dense, tell the user it needs the KiCad
GUI (Tools → Update PCB from Schematic, then routing) rather than guessing.
