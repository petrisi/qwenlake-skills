# Finding and adding footprints, symbols and 3D models

## 1. Search the installed libraries first

KiCad 10 ships about 155 footprint libraries, with STEP 3D models (no VRML). Most parts have a
symbol, a footprint, or both.

- Footprints: Linux `/usr/share/kicad/footprints/<Lib>.pretty/<Name>.kicad_mod`, Windows
  `<KiCad>\10.0\share\kicad\footprints`. Symbols: `.../symbols/<Lib>.kicad_sym`.
- Search for the manufacturer part number in the symbols first. A symbol often names its
  footprint in its `"Footprint"` field.
- If that finds nothing, search the footprint names by package, using the datasheet's package
  name, pin count, body size and pitch. Names follow the KiCad library conventions:
  `R_0603_1608Metric`, `SOIC-8_3.9x4.9mm_P1.27mm`, `SOT-23-5`,
  `QFN-32-1EP_5x5mm_P0.5mm_EP3.45x3.45mm`, `TO-220-3_Vertical`. Connectors and modules are
  named by maker and series: `Connector_USB:USB_C_Receptacle_HRO_TYPE-C-31-M-12`,
  `RF_Module:ESP32-WROOM-32`.

```sh
F=/usr/share/kicad/footprints; S=/usr/share/kicad/symbols
grep -l '"TPS62840' $S/*.kicad_sym          # the part number in a symbol library
ls $F/*.pretty | grep -i 'TYPE-C-31'         # a footprint name
ls $F/Package_SO.pretty | grep '^SOIC-8_'    # all variants of a package
```

```powershell
$F = "$env:LOCALAPPDATA\Programs\KiCad\10.0\share\kicad\footprints"   # or C:\Program Files\KiCad\10.0\...
Get-ChildItem $F -Recurse -Filter *.kicad_mod | Where-Object Name -match 'TYPE-C-31' | ForEach-Object { "$($_.Directory.BaseName -replace '\.pretty$'):$($_.BaseName)" }
Select-String -Path "$F\..\symbols\*.kicad_sym" -Pattern '"TPS62840' -List | ForEach-Object Path
```

A standard package footprint is fine when its land pattern matches the datasheet's recommended
one (pad count, pitch, pad size, exposed pad). Say which footprint you chose and why.

Take the package (name, pin count, body size, pitch) from the datasheet or the maker's product
page, never from memory: one chip number often comes in several packages, and remembered
dimensions are often wrong. If you can't read the datasheet, say the package is unconfirmed and
ask for it (or its PDF) before choosing a footprint.

## 2. Sources when the part is not in KiCad

| Source | Account | How |
|---|---|---|
| LCSC / JLCPCB parts (EasyEDA data) | no | `easyeda2kicad` with the LCSC number (`C…`), below. You can do this yourself. |
| Würth Elektronik | no | github.com/WurthElektronik/KiCad-Library (official, KiCad 7+). |
| Other manufacturers | varies | The product page's "CAD/ECAD models" link. Usually leads to Ultra Librarian or SamacSys. |
| SnapMagic (formerly SnapEDA) | free | `https://www.snapeda.com/search/?q=<part number>`, KiCad format. |
| Ultra Librarian | free | ultralibrarian.com, choose the "KiCad v6+" format. |
| SamacSys Component Search Engine | free | componentsearchengine.com, also behind the "ECAD model" links at Mouser, RS and Farnell. |
| KiCad Plugin and Content Manager | no | GUI only. Libraries get the `PCM_` prefix in the global tables; no kicad-cli command. |

- **Never create accounts or sign in for the user.** For sites that need an account, give the
  user the search link and ask them to download the KiCad files (a zip) and tell you where it is.
- Prefer, in order: KiCad's own library, the manufacturer's files, then the others.
  Third-party footprints often have errors, so check them (section 4).
- Search by the full part number including the package suffix: the same chip often comes in
  several packages.
- Not found anywhere: tell the user. Drawing a footprint from the datasheet needs KiCad's
  footprint editor; don't try to write one by hand.

## 3. Add the files to the project

Keep added libraries inside the project, so the project still works when copied to another
computer. Don't edit the global tables unless the user asks for a library in every project.

```
<project>/lib/<lib>.pretty/<Name>.kicad_mod    footprints
<project>/lib/<lib>.kicad_sym                  symbols
<project>/lib/<lib>.3dshapes/<Name>.step       3D models
```

If the project already has its own libraries (rows with `${KIPRJMOD}` in its tables), you may
add the part to them instead: the footprint file into that `.pretty` folder, and the symbol
block into that `.kicad_sym` before its last `)`. No table change is needed then. Otherwise, add one
row to each of the project's `fp-lib-table` and `sym-lib-table`, before the closing
`)`. Keep the existing rows. If a table file doesn't exist, create it exactly as shown, with
the same first two lines and last line as KiCad 10's own tables. ERC and DRC show whether
KiCad read it.

The name (`lcsc`) must not already be used in the global or the project table. A project
row with the same name overrides the global one, so every part using it would change. Check
before adding:

```sh
G=~/.config/kicad/10.0; grep -h -o '(name "lcsc")' $G/fp-lib-table $G/sym-lib-table fp-lib-table sym-lib-table 2>/dev/null
```

```powershell
$G = "$env:APPDATA\kicad\10.0"; Select-String -Path "$G\fp-lib-table","$G\sym-lib-table","fp-lib-table","sym-lib-table" -Pattern '(name "lcsc")' -SimpleMatch -ErrorAction SilentlyContinue
```

No output means the name is free.

```
(fp_lib_table
	(version 7)
	(lib (name "lcsc") (type "KiCad") (uri "${KIPRJMOD}/lib/lcsc.pretty") (options "") (descr "LCSC parts"))
)
```

```
(sym_lib_table
	(version 7)
	(lib (name "lcsc") (type "KiCad") (uri "${KIPRJMOD}/lib/lcsc.kicad_sym") (options "") (descr "LCSC parts"))
)
```

Then fix up the files:

- Bring older formats up to date. Both commands rewrite the files in place:
  `kicad-cli fp upgrade <project>/lib/<lib>.pretty` and
  `kicad-cli sym upgrade <project>/lib/<lib>.kicad_sym`.
- In the symbol, set `"Footprint"` to `<lib name in the table>:<footprint name>`.
- In the footprint, point `(model "…")` at the project copy,
  `${KIPRJMOD}/lib/<lib>.3dshapes/<Name>.step`. Use the `.step` file: STEP export skips VRML-only
  models.

### LCSC parts with easyeda2kicad

It is a third-party tool (AGPL, on PyPI): ask the user before installing it. Install it outside
the project folder, as a uv tool (`uv tool install easyeda2kicad`; remove it with
`uv tool uninstall easyeda2kicad`). If uv isn't available, use a virtual environment in a tools
folder, never inside the project.

Run it **from the project folder**: `--project-relative` makes the 3D path relative to the
current folder, not to the output.

```sh
cd <project> && mkdir -p lib
easyeda2kicad --full --lcsc_id C2843785 --output "$PWD/lib/lcsc" --project-relative
```

On Windows use `"$PWD\lib\lcsc"`. It writes `lib/lcsc.kicad_sym`, `lib/lcsc.pretty/` and
`lib/lcsc.3dshapes/` (`.wrl` and `.step`). Its symbol already names `lcsc:<footprint>`. The
footprint is in the old KiCad 5 format and points at the `.wrl` model. So afterwards: add the
two table rows, run `fp upgrade` and `sym upgrade`, and change the model path to the `.step`. Running it
again for more parts adds to the same library; `--overwrite` replaces a part already in it.

## 4. Check before using it

- Look at the footprint: export it to SVG in a temp folder and open the SVG with your image
  tool. The folder must exist, or the export fails and still exits with 0.

```sh
R=$(mktemp -d); kicad-cli fp export svg -o "$R" lib/lcsc.pretty
```

```powershell
$R = (New-Item -ItemType Directory (Join-Path $env:TEMP "kicad-$(Get-Random)")).FullName; & $kc fp export svg -o $R lib\lcsc.pretty
```

- Compare it with the datasheet's recommended land pattern:
  - pad count, pitch, pad size;
  - the exposed pad, if there is one;
  - where pin 1 is.
- Check that the symbol's pin numbers match the footprint's pad numbers. Exposed pads and
  several GND pads are common mismatches.
- If DRC says "The current configuration does not include the footprint library '<name>'" for
  the new part, the table row or the name before `:` is wrong.
- Placing the new part in the schematic and on the board is a separate change. A new symbol and
  footprint with all their connections is a lot to write by hand: suggest the KiCad GUI and say
  what is ready.
