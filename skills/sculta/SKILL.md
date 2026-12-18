---
name: sculta
description: Mesh modeling with the Sculta engine (Sculta-Pipe language, one small binary, no Python) - GLB/glTF assets with colours and materials, low-poly props and scenes, quick watertight meshes as STL/3MF when build123d is not set up; install and verify sculta. Not for engineering CAD with exact STEP, fillets or tolerances (use build123d), and not for slicing or printer control.
metadata:
  platforms: linux, windows
  tags: sculta, sculta-pipe, mesh, glb, gltf, 3d asset, game asset, low poly, materials, scene, stl, 3mf, install
  version: "1.0"
  requires-bins: sculta
  verified-linux: "2026-12-15"
  verified-windows: "no"
  sources: "github.com/wrong-nebula/sculta v0.4.7 (release assets and sha256 digests, SKILL.md, sculta --help and sculta spec), checked 2026-12-15; hands-on on Ubuntu 26.04 in an offline container: tests/sculta/run.py 6 ok; deepseek-v4-pro on 5 held-out parts: 5/5 first try with this skill, 1/5 without (tests/sculta/model-runs.md)"
---

# Sculta mesh modeling

Sculta is a headless 3D engine: a script in the Sculta-Pipe language goes in, a watertight
polyhedral mesh comes out in milliseconds, with a JSON report, PNG previews and exports. The
kernel is a **mesh**, not B-rep: no true fillets (only bevels), no sketches or constraints.

| Need | Use |
|---|---|
| 3D-print part (STL/3MF), enclosure, bracket, knob, gear, vase, sign | **sculta** or build123d |
| GLB/glTF asset with colours and materials, low-poly props, scenes | **sculta** |
| Exact STEP for a machinist or CAD handover, true fillets, tight fits | **build123d** |
| Measuring and editing an existing STEP file | **build123d** (Sculta imports only GLB/OBJ/STL) |

For printed parts, load `fdm-design` too (orientation, walls, overhangs, fits, inserts).

Sculta is young (v0.4.x, releases almost daily, GPL-3.0). Pin the version and re-check
behaviour after an upgrade.

## 1. Install (pinned v0.4.7)

Check first: `sculta --version` shows `sculta 0.4.7`. If it is missing or another version, install:

Linux x86_64 (aarch64: `sculta-linux-aarch64-musl.tar.gz`,
sha256 `214a9b47ebfdcca1d7e2f16b012c8f73300663c81f85b783384d12f1ae4e532d`):

```sh
cd "$(mktemp -d)"
curl -fsSLO https://github.com/wrong-nebula/sculta/releases/download/v0.4.7/sculta-linux-x86_64-musl.tar.gz
echo "6372c368ff2fd2c5525d400ef1746ea8765617c0c0f701809933027d6d107f29  sculta-linux-x86_64-musl.tar.gz" | sha256sum -c -
mkdir -p ~/.local/bin && tar -xzf sculta-linux-x86_64-musl.tar.gz -C ~/.local/bin sculta sculta-mcp
~/.local/bin/sculta --version
```

Windows x86_64 (PowerShell; the zip holds `sculta.exe` and `sculta-mcp.exe`):

```powershell
$d = "$env:LOCALAPPDATA\Programs\sculta"; New-Item -ItemType Directory -Force $d | Out-Null
$z = "$env:TEMP\sculta-windows-x86_64.zip"
Invoke-WebRequest https://github.com/wrong-nebula/sculta/releases/download/v0.4.7/sculta-windows-x86_64.zip -OutFile $z
if ((Get-FileHash $z -Algorithm SHA256).Hash -ne 'E3219806D314595138A8CBA5AB9CBEE6C8DC3F2D212CEAA5BBFF75808EB30EEA') { throw 'checksum mismatch' }
Expand-Archive $z -DestinationPath $d -Force; & "$d\sculta.exe" --version
```

On Windows, call it by absolute path (`& "$env:LOCALAPPDATA\Programs\sculta\sculta.exe"`) or
ask the owner before changing PATH. Stop if the checksum does not match.

Smoke test: save the bracket from section 4 as `bracket.sculta` and run
`sculta eval --json bracket.sculta`: `"ok":true`, `components` 1, `genus` 4.

## 2. The loop: script, eval, read the report, look at the PNG

Write the script to a file and run one command that checks, exports and renders:

```sh
sculta eval --json --critique --profile print --out part.stl,part.3mf --render part.png part.sculta
```

- `--profile print` for printed parts, `mechanical` for fit-checks, omit for assets.
- Assets and anything with several parts: add `--scene` (otherwise **only the last-modified part
  is exported and rendered**) and export `.glb`.
- `sculta lint --json part.sculta` checks without exporting. `--draw part.svg` writes a
  dimensioned three-view drawing.

Then check, in this order:

1. Exit code: 0 ok, 1 script or I/O error (the JSON `error` names the line), 3 not watertight.
2. Per part in `parts`: `watertight`, `components` (1 for a single printable solid), `genus`
   (number of **through** holes; blind holes do not count), `bbox_min` (z 0 = sits on the bed),
   `size`, `volume`.
3. `lint.findings`: `FLOATING_SHELL`, `PART_INTERSECTION`, `THIN_WALL` and others. Exit 0 does
   **not** mean they are absent.
4. `warnings`: a clamped bevel or loft is reported only here.
5. Open the PNG with `read` and look: four views (front, right, top, iso). Numbers do not show
   a hole on the wrong side.

For hidden details add a query to the script; its result appears in the report `text`:
`section(part, z)` gives the loop count and area at height z (a blind hole leaves the floor
section at 1 loop).

## 3. Language essentials

`sculta spec` shows the full reference (~485 tokens); `sculta spec --topic curves|deform|uv|remesh|scene`
the extras. What trips models up:

- **Units:** start every script with `units("mm")`. The default is metres.
- **Primitives are centred** on the origin. `box(60, 40, 5)` spans z -2.5..2.5. Put parts on the
  bed with `z0=0` (bottom at z) and place with `at=(x, y, z)` (centre). `z0` wins over the
  z of `at`. After an op: `| align_z0(0)`, `| align(x, min, 0)`, `| on(base)`, `| move(x, y, z)`.
- **Pipes:** `name = expr | op | op`, continued over lines with a leading `|`. Ops work as
  `a | cut(b)` or `cut(a, b)`.
- **No dots:** no methods or attributes (`a.move()`, `a.bbox` give "unexpected character '.'").
  Chain with `|` and read sizes from the JSON report. A mesh expression that is not assigned
  is an error: write `name = ...`.
- **Lists are unions:** `[cyl(2, 10, at=(x, 0, 0)) for x in [-10, 10]]` can go straight into
  `add(...)`, `cut(...)` or `union(...)`. There is no `for` statement, only comprehensions;
  tuples unpack: `for (x, y) in pts`.
- **Names:** every `name = mesh` is a part in the scene and is reported. `_name` is a local
  helper (cutters, sub-shapes) and never exported. Without `--scene` the **last-modified** part
  is the export.
- **Touching is not fusing.** Faces that only touch stay separate (`components` > 1). Overlap
  features by 0.2-0.5 mm into what they attach to.
- **Through holes:** make the cutter longer than the wall (`cyl(2.75, 20)` through 5 mm).
  **Blind holes:** give the cutter `z0=` above the floor.
- `cyl(r, h)`, `pipe(ro, ri, h)`, `gear(teeth, m=, h=, bore=)` take **radii** (`bore=3` is a 6 mm
  hole).
- `bevel(vertical|top_rim|bottom_rim|outer_rim|sharp|all, w, segs=)` chamfers (segs > 1 rounds).
  Bevel the simple solid **before** booleans: after them it is clamped or fails, and the STEP
  goes faceted. Never guess edge indices.
- `shell(t, open_top=true)` hollows a solid and keeps the floor; for both ends open, revolve a
  closed ring profile instead (lamp example).
- `text3d` is a blocky font, one component per glyph block; fuse it onto a plate with a small
  overlap.

## 4. Worked examples (verified with v0.4.7)

L-bracket with four 5.5 mm through holes (1 component, genus 4, 60 x 40 x 35):

```sculta
units("mm")
_flange = box(60, 5, 35, at=(0, 17.5, 0), z0=0)
_holes = [cyl(2.75, 20, at=(x, y, 0)) for (x, y) in [(-20, -10), (20, -10), (-20, 5), (20, 5)]]
bracket = box(60, 40, 5, z0=0) | add(_flange) | cut(_holes)
```

Open enclosure with fused screw posts and blind holes (1 component, genus 0; section at z 1 has
1 loop, at z 20 has 6):

```sculta
units("mm")
w = 80
d = 50
h = 30
t = 2
_xy = [(sx * (w / 2 - t - 2.5), sy * (d / 2 - t - 2.5)) for (sx, sy) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]]
_posts = [cyl(3, h - t - 2 + 0.5, at=(x, y, 0), z0=t - 0.5) for (x, y) in _xy]
_bores = [cyl(1.25, 30, at=(x, y, 0), z0=t + 4) for (x, y) in _xy]
enclosure = box(w, d, h, z0=0) | bevel(vertical, 4, segs=4) | shell(t, open_top=true) | add(_posts) | cut(_bores)
floor_section = section(enclosure, 1)
post_section = section(enclosure, 20)
```

Spur gear, 24 teeth, module 1.5, 6 mm bore, 14 mm hub on top (genus 1, 39 x 39 x 10):

```sculta
units("mm")
gear_ = gear(24, m=1.5, h=6, bore=3, z0=0) | add(pipe(7, 3, 4, z0=6))
```

Plaque with raised text (1 component, 100 x 30 x 5.5):

```sculta
units("mm")
_text = text3d("QWENLAKE", height=12, depth=1.7) | align_z0(3.8)
plaque = box(100, 30, 4, z0=0) | bevel(vertical, 4) | add(_text)
```

Revolved vase, 2 mm walls, 3 mm bottom, open top (cutter pokes 1 mm above the rim):

```sculta
units("mm")
_outer = revolve([(0, 0), (30, 0), (40, 45), (22, 100), (26, 120), (0, 120)], segs=96)
_inner = revolve([(0, 3), (28, 3), (38, 45), (20, 100), (24, 121), (0, 121)], segs=96)
vase = _outer | cut(_inner)
```

GLB asset with materials, three parts exported with `--scene --out lamp.glb` (lint clean; the
shade hangs free, as assets may):

```sculta
units("mm")
base = cyl(40, 8, segs=64, z0=0) | bevel(top_rim, 2) | mat("walnut", color=(0.45, 0.28, 0.16), roughness=0.6)
pole = cyl(4, 150, z0=8) | mat("brass", color=(0.85, 0.68, 0.32), metallic=1, roughness=0.3)
shade = revolve([(60, 120), (30, 190), (27, 190), (57, 120), (60, 120)], segs=64) | mat("linen", color=(0.95, 0.92, 0.85), double_sided=true)
```

## 5. Export caveats

- STL and OBJ keep model units (mm with `units("mm")`); 3MF and STEP carry units; GLB is
  scaled to metres, as glTF expects.
- STEP: plain boxes, cylinders and their booleans export as analytic faces. After `bevel`, and
  for gears, text, revolves and anything deformed, faces are planar facets. Valid solid, not
  editable CAD. Use build123d when the STEP matters.
- Curved surfaces are facets: raise `segs` (to 128) for smooth round parts; lower it for low-poly assets.
- Smooth organic profiles: `sculta spec --topic curves` (bezier, sweep) or `subsurf`.

## 6. MCP server (optional)

`sculta-mcp` (installed next to `sculta`) offers `eval`, `inspect`, `tx` and `export` with the
scene kept between calls. The CLI loop above is usually enough. For iterative work, register it
per the built-in `mcp` skill with the absolute path to `sculta-mcp` and `"lifetime": "session"`.
