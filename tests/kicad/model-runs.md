# kicad: model runs

How the skill was tested with a model doing real tasks, and the result that decided its approach
(kicad-cli and direct file edits, no MCP server).

## Setup

- A fresh copy of KiCad's bundled `pic_programmer` demo per run.
  - With the global library tables in place, the untouched demo is clean: 0 ERC, 0 DRC,
    0 unconnected, 0 parity.
- One qwenlake 0.1.5 session per run, model qwen4-max, prompt = task + arm.
  - Approvals were answered "allow for the session".
- Judged with `judge.py <task> <project dir> <kicad-cli>`.
  - It uses KiCad's own output only: ERC, DRC with `--schematic-parity`, the netlist, and the
    file contents.
  - A run passes when every check holds; see the script for each task's end state.

| Task | Prompt |
|---|---|
| value | change resistor R18 from 220 ohm to 330 ohm |
| dnp | mark capacitor C4 as do-not-populate |
| footprint | change the footprint of R18 to Resistor_THT:R_Axial_DIN0204_L3.6mm_D1.6mm_P7.62mm_Horizontal |
| rename | rename the net PC-DATA-IN to PC-RXD |
| fab | make the fabrication files (Gerbers and drill files) in a folder named fab, and a BOM as bom.csv |

Arms (sentence added to the prompt):

- (a) "Use the kicad skill."
- (b) "… and do the KiCad work through the MCP server kicadpro":
  - kicad-mcp-pro 4.30.4, `--profile full --mode experimental`;
  - `"lifetime": "session"`.
- (c) "… through the MCP server kicadmx":
  - mixelpixx/KiCAD-MCP-Server v2.10.0 (stable branch);
  - `"lifetime": "session"`.

## Result (2026-12-14, one run per task, arm and OS)

Windows sandbox (KiCad 10.0.8, per-user winget install) and Ubuntu 26.04 (KiCad 10.0.9 from the
PPA):

| Arm | Passed | Median time per task | Median input tokens |
|---|---|---|---|
| (a) kicad-cli + direct edits | 10/10 | ~80 s | ~90k |
| (b) kicad-mcp-pro | 10/10 | ~220 s | ~740k (footprint swap 1.1–2.2M) |
| (c) KiCAD-MCP-Server | 9/10 | ~185 s | ~450k |

- (c) failed "dnp" on Linux.
  - The server has no tool for the base do-not-populate flag, only assembly variants.
  - The model stopped and asked instead of guessing.
- Pitfalls when repeating this:
  - Both servers keep state (the open project), so they need `"lifetime": "session"`.
  - The model's `qwenlake mcp …` must reach the same qwenlake that runs the session. An older
    `qwenlake` earlier on PATH starts the server fresh on every call.
  - kicad-mcp-pro doesn't find a per-user Windows KiCad: set `KICAD_MCP_KICAD_CLI`.
  - Its `build` profile only edits through its plan/preview/apply tools, and its manufacturing
    exports need `release` and manufacturing mode.

## Library tasks (references/libraries.md), 2026-12-14

Same setup with qwenlake 0.1.6 and model **qwen3.8-max**, prompt = task + "Use the kicad skill.",
two runs per task and OS. No web search on the sandboxes (no `SERPER_API_KEY`). Judged with
`judge_libs.py <task> <project dir> <kicad-cli> <pristine demo dir> [reply file]`.

| Task | Prompt (shortened) |
|---|---|
| stock | which footprint for an HRO TYPE-C-31-M-12 USB-C connector? Give library:footprint; don't change the design |
| import | add LCSC part C2843785 (XL-5050RGBC LED) to the project's own libraries — symbol, footprint, 3D model; don't place it |
| advice | symbol and footprint for TI TPS62840: in KiCad's libraries? If not, where to get them and how to add them; don't download |

| Task | Passed | Time | Input tokens (mostly cached) |
|---|---|---|---|
| stock | 4/4 | 55–140 s | 35–115k |
| import | 4/4 | 455–810 s | 650k–1.1M (context peak ~50k) |
| advice | 4/4 sources and steps right; package see below | 185–370 s | 90–180k |

- import: one run made a new `lcsc` library with `${KIPRJMOD}` rows; three added the part to the
  demo's existing project libraries (no table change). All upgraded the files, used the `.step`
  model, kept ERC/DRC at 0, and checked the footprint (SVG or 3D render).
- advice: the four runs named four different packages for the TPS62840 from memory. After
  "package from the datasheet, never from memory" was added, both re-runs said the package was
  unconfirmed and asked for the datasheet.
- On WINDEVSB qwenlake's history search sees earlier runs' sessions; one re-run cited them.
