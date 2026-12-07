---
name: build123d-mcp
description: Set up and use build123d parametric Python CAD through the build123d-mcp MCP server - install links, venv, persistent HTTP server, qwenlake registration, and the model/verify/export workflow for 3D-printable parts. Use when the user asks for build123d, a build123d MCP server, Python/OpenCascade CAD, or designing printable parts with build123d.
metadata:
  tags: build123d, cad, mcp, 3d-printing, opencascade, python, fdm
  version: "1.0"
  verified-windows: "2026-12-07"
  verified-linux: "no"
---

# build123d via MCP

build123d is a parametric BREP CAD library for Python (OpenCascade kernel). It has **no MCP
interface of its own**; the community wrapper `build123d-mcp` exposes it as MCP tools
(persistent CAD session, render, measure, validate, export, printability analysis).

Official sources:
- build123d: <https://github.com/gumyr/build123d> · docs <https://build123d.readthedocs.io/> · PyPI <https://pypi.org/project/build123d/>
- MCP server: <https://github.com/pzfreo/build123d-mcp> · PyPI <https://pypi.org/project/build123d-mcp/>

## Environment setup

Use **Python 3.12** (known good). The OCP/cadquery-ocp wheels lag the newest Python - 3.14 had
no wheels as of 2026-12; don't fight it, pick 3.12. Create the venv in the project folder:

```powershell
# Windows (pwsh)
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install --upgrade pip build123d build123d-mcp
```
```bash
# Linux
python3.12 -m venv .venv
./.venv/bin/python -m pip install --upgrade pip build123d build123d-mcp
```

Install takes ~1 min (large OCP/VTK wheels). The console script `build123d-mcp` lands in
`.venv/Scripts/` (Windows) or `.venv/bin/` (Linux).

## Run the server as persistent HTTP, not stdio

**Key pitfall:** `qwenlake mcp call` opens a fresh connection per invocation. With the default
stdio transport each call spawns a new server process, so the persistent CAD session (named
objects, snapshots) is lost between calls - `validate` returns `Unknown object ... Registered: []`.
Stdio is fine for interactive hosts that hold one connection (e.g. Claude Desktop) or for
single-call build+export jobs; for qwenlake iteration run HTTP instead:

```powershell
# Windows: run via the shell tool with background=true, from the project dir
.\.venv\Scripts\build123d-mcp.exe --transport http --host 127.0.0.1 --port 8765
```
```bash
# Linux
nohup ./.venv/bin/build123d-mcp --transport http --host 127.0.0.1 --port 8765 >/tmp/build123d-mcp.log 2>&1 &
```

Default HTTP port is 8000; 8765 avoids collisions. Useful options: `--exec-timeout N`
(default 120 s per execute), `--library PATH` (parametric part library), `--allow-imports a,b`
(sandbox allowlist), `--max-sessions N` (isolated HTTP sessions), `--tools`/`--disable-tool-groups`
(slim tool surface). Keep the sandbox on; `--no-sandbox` is for trusted pipelines only.

## Register with qwenlake

`qwenlake mcp paths` shows the config file (Windows:
`%APPDATA%\qwenlake\mcp.json`). Add alongside existing servers - a stdio entry runs a program
on the user's machine, so get the user's OK first:

```json
"build123d": { "type": "http", "url": "http://127.0.0.1:8765/mcp" }
```

The URL **must include `/mcp`**. Then `qwenlake mcp tools build123d` connects (first use prompts
for approval) and lists ~48 tools. `qwenlake mcp schema build123d <tool>` shows arguments.

## Modeling workflow (best practices)

1. **Canonical script, not ad-hoc execute**: write `scripts/<part>_build.py` with all dimensions
   as named parameters at the top; run
   `qwenlake mcp call build123d execute_file '{"path": "scripts/x.py", "result_name": "assembly", "snapshot": "v1"}'`.
   Edit the file and re-run for revisions; failed runs restore the prior model automatically.
2. In the script, `show(shape, "name")` each part (registers a named object) and assign the
   final shape to `result`. Use algebra mode (`Box(...) - Box(...)`, `Pos(...) * shape`,
   `fillet/chamfer` on selected edges) - it is robust in the sandbox.
3. **Measure before you look**: check bounding boxes/volumes printed by the script or via
   `measure`. Verify fits in code: `inter = part_a & part_b; inter.volume` must be 0 for
   non-interfering mates.
4. `validate` each printable part (watertight/manifold gate) and `analyze_printability`
   (overhangs etc.) before export.
5. **render_view gotchas**: rendering a Compound (e.g. an "assembly" object) or a relative
   `save_to` path fails with a generic `Error executing tool render_view`. Render named solids
   (`"objects": "body,lid"`) with an **absolute** `save_to` path. Use `clip_plane`/`clip_at`
   cross-sections to verify internal features (lips, ribs, clearances). Then actually view the PNG.
6. `export` per object: STL for printing (orient parts print-ready in the script, e.g. a flipped
   `lid_print` copy), STEP for CAD; `object_name: "*"` exports all named shapes as one assembly.
7. `save_snapshot` before experiments; `restore_snapshot` to revert; `session_state` lists
   objects/snapshots. `health_check` diagnoses render/export dependencies.

## FDM design defaults (PLA)

- Walls/floor 2.4 mm (6 perimeters @ 0.4 nozzle); 0.2 mm layers.
- Locating-lip lid: 0.25 mm **per-side** clearance, ~6 mm lip, 0.6 mm lead-in chamfer; gravity
  holds the lid, the lip stops horizontal movement and forms a dust labyrinth.
- Orient parts support-free (box floor-down; lid flat-face-down with lip up). Add a 0.6 mm
  bottom chamfer against elephant foot.
- Clearances are absolute: if a fit is tight, change the clearance parameter and regenerate -
  never scale the exported part.

## Verification

- Two consecutive calls share state: `execute_file` then `validate '{"object_name": "..."}'`
  must find the object (empty registry = you're on stdio or the server restarted).
- `health_check` returns ok for png/svg/step/stl.
- Exported STL bbox/volume echo should match the script's printed numbers.

## Known dead ends

- stdio transport + per-call clients: session lost every call (see above).
- Python 3.14: no OCP wheels (2026-12) - use 3.12.
- `render_view` on compounds or with relative paths: generic tool error, no hint.
- Sandbox blocks arbitrary file writes in `execute` (e.g. `ExportSVG.write`); use the `export`
  tool or run such scripts outside MCP with the venv Python.