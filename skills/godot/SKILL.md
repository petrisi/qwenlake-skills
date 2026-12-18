---
name: godot
description: Make games and interactive apps with the Godot 4 engine from the command line - check and install Godot (standard and .NET builds, export templates), create projects, write and debug GDScript (errors like null instance, parse errors) or C#, write scenes (.tscn) and resources (.tres) as text or build them from scripts, 2D games (platformers, top-down, tilemaps), 2.5D (isometric, billboard sprites in 3D), 3D games (characters, cameras, lighting, CSG), UI and menus (Control, containers, themes), input maps, autoloads, save games, headless checks and runs, scripted playtests with screenshots, GUT (GDScript unit tests) and gdUnit4Net tests headless in CI, exporting builds; optional live-editor control via the godot-editor-mcp MCP server. Not for Unity or Unreal, 3D model creation (sculta, build123d) or image editing (image-processing).
compatibility: Godot 4.8 (stable 2026-12-10), .NET 10 SDK for C#; Linux x86_64 and Windows 11 x64.
metadata:
  platforms: linux, windows
  tags: godot, godot 4, game engine, gdscript error, null instance, parse error, gut tests, gdscript unit tests, ci, game development, gamedev, gdscript, c#, csharp, .net, godot mono, tscn, tres, scene, node, 2d game, platformer, top-down, tilemap, tilemaplayer, 2.5d, isometric, sprite3d, billboard, 3d game, characterbody, physics, camera, lighting, ui, control, container, theme, menu, hud, input map, autoload, signal, save game, headless, playtest, screenshot, gut, gdunit4, export, export templates, godot mcp
  verified-linux: "2026-12-16"
  verified-windows: "2026-12-16"
  sources: "godotengine.org 4.8 release and docs (command line tutorial, scene format, C# basics, exporting), github.com/godotengine/godot releases 4.8-stable, winget GodotEngine.GodotEngine 4.8 and .Mono 4.7.2, nuget.org Godot.NET.Sdk 4.8.0, GUT 9.6.1, gdUnit4.api 5.1.0-rc7 + gdUnit4.test.adapter 3.2.0, godot-editor-mcp 2026.12.11; checked 2026-12-16. Hands-on on Ubuntu 26.04 (user-space install, Xvfb) and Windows 11 23H2 over SSH: tests/godot/run.py, all 32 checks pass on both"
---

# Godot 4 game development

Godot is a free, MIT-licensed engine for 2D and 3D games and tools. A project is a folder
with `project.godot`; everything inside is addressed as `res://`. A game is a tree of
**nodes** saved as **scenes** (`.tscn`, text). Scripts are **GDScript** (built in, default)
or **C#** (needs the separate .NET build and the .NET SDK). Target **Godot 4.8**; Godot 3
code (`KinematicBody2D`, `yield`, `export var`, `TileMap` editing, `onready var`) is wrong
here.

Agents work without the editor: write files, then use the `godot` command line to import,
check, run, play-test and export. This skill ships two helper scripts (run them with `-s`,
absolute path, from any project):

| Script | What it does |
|---|---|
| `scripts/check.gd` | compiles every `.gd` in the project, prints failures, exit 1 on errors |
| `scripts/playtest.gd` | runs a scene, sends input, reads and checks properties, saves screenshots |

## 1. Is Godot installed?

```sh
godot --version            # Linux; expect 4.8.stable.official...
godot_console --version    # Windows (winget); the console build prints to the terminal
dotnet --list-sdks         # C# only: needs 10.0.x
```
Not found, older than 4.8, or C# needed → `references/install.md` (winget, zip, export
templates, .NET build; the winget .NET package can lag behind).

## 2. Choose the route

| Task | Route |
|---|---|
| New project, scripts, scenes, checks, runs, tests, export | command line (this file) |
| C# project | command line + `references/csharp.md` |
| Live editing of an open editor, play-testing by tool calls | optional: `references/mcp.md` (godot-editor-mcp) |

| Kind of game | Read |
|---|---|
| 2D (platformer, top-down, puzzle, tilemaps, pixel art) | `references/2d.md` |
| 2.5D (isometric, 2D sprites in a 3D world, side view in 3D) | `references/2-5d.md` |
| 3D (first/third person, vehicles, levels, lighting) | `references/3d.md` |
| Menus, HUD, settings screens, tool-style apps | `references/ui.md` |
| Input, scenes, pause, save/load, audio, state machines | `references/game-systems.md` |

## 3. Create a project

```
mygame/
  project.godot        # required; minimal example below
  main.tscn            # main scene
  player/player.tscn, player/player.gd
  assets/              # png, ogg, glb ... (imported by Godot)
```
```ini
config_version=5

[application]
config/name="My Game"
run/main_scene="res://main.tscn"
config/features=PackedStringArray("4.8")

[display]
window/size/viewport_width=1280
window/size/viewport_height=720
```
- Renderer: default Forward+ (desktop). Add `[rendering] renderer/rendering_method="gl_compatibility"`
  for web export, old GPUs and VMs; `"mobile"` for phones.
- Input actions, autoloads, stretch mode and layers also live in `project.godot`; formats
  in `references/project-files.md`.
- Add `.godot/` (cache) and `build/` to `.gitignore`. Commit `*.uid` and `*.import` files.

## 4. Write scenes and scripts

- Small scenes: write `.tscn` by hand (`references/project-files.md` has the format and a
  complete example). Leave out `uid=` and `unique_id=`; Godot adds them on save.
- Large or repetitive scenes (levels, tile maps, many nodes): write a builder script that
  creates nodes and saves with `ResourceSaver.save(PackedScene)`; run it with
  `godot --headless --path . -s res://tools/build_x.gd`. Set `owner` on every node to save.
- GDScript: typed (`var speed: float = 200.0`, `func f(x: int) -> void`), `@export`,
  `@onready`, `signal`, `await`. Patterns and pitfalls: `references/gdscript.md`.
- Reuse: one scene per object (player, enemy, bullet), instanced in level scenes.

## 5. The verify loop (always)

Run after every change; do not report done before steps 1-4 pass and a screenshot looks right.

```sh
G="godot"                              # Windows: godot_console; .NET build: its console exe
S=/abs/path/to/skills/godot/scripts    # this skill's scripts folder
$G --headless --path . --import                       # 1. import assets, register classes
$G --headless --path . -s $S/check.gd                 # 2. every script compiles (exit 0)
$G --headless --path . --quit-after 120               # 3. main scene runs 120 frames: read every ERROR/WARNING
$G --path . --fixed-fps 60 -s $S/playtest.gd -- --scene res://main.tscn --steps steps.json   # 4. play-test
```
- C#: run `dotnet build` before step 1; compile errors come from there.
- `--import` and `--export-*` may exit non-zero after finishing (4.8: `Parameter "singleton"
  is null`, abort or crash at shutdown: 134, 0xC0000005). Judge by the output (`.godot/imported`,
  the exported file) and the absence of other `ERROR:` lines, not by the exit code.
- Screenshots need a display. Linux without one: prefix with `xvfb-run -a`; under
  `--headless` shots are skipped and the rest of the play-test still runs.
- Look at every screenshot (open the PNG). Positions in numbers can be right while the
  picture is wrong (camera, layers, z-order, invisible nodes).

### playtest.gd steps

```json
[
 {"at": 30, "expect": "Player:position:y", "gt": 400},
 {"at": 30, "press": "move_right"},
 {"at": 90, "release": "move_right"},
 {"at": 90, "expect": "Player:position:x", "gt": 300},
 {"at": 91, "press": "jump"}, {"at": 93, "release": "jump"},
 {"at": 100, "expect": "/root/Game:score", "eq": 1},
 {"at": 100, "expect": "Player:is_on_floor", "eq": false},
 {"at": 101, "click": "UI/Start"},
 {"at": 110, "shot": "/abs/out/after-jump.png"}
]
```
- `at` counts physics frames (60 per second); with `--fixed-fps 60` runs are deterministic
  and identical with and without a display.
- Ops: `press`/`release` (input action), `key` + `pressed`, `click` ([x, y] or a Control
  path), `read`, `expect` with `eq ne gt lt ge le`, `call`, `shot`, `quit`.
- Paths are relative to the scene root, or absolute (`/root/<Autoload>`). After the node,
  `:property:sub` (`position:x`) or a method with no arguments (`is_on_floor`).
- Output: one `PLAYTEST {json}` line per read/expect/shot; exit 1 if anything failed.
- Quick screenshot: `-- --scene res://x.tscn --shot /abs/x.png [--frames 30] [--size 1280x720]`.

Unit and scene tests (GUT for GDScript, gdUnit4Net for C#): `references/testing.md`.

## 6. Export

Needs export templates of the exact same version and an `export_presets.cfg`:
```sh
$G --headless --path . --export-release "Linux" build/game.x86_64
$G --headless --path . --export-release "Windows" build/game.exe
```
Then run the build once (`build/game.x86_64 --headless --quit-after 120`). Presets, web,
Android, icons: `references/export.md`.

## Pitfalls

- **Godot 3 code**: `KinematicBody2D`→`CharacterBody2D`, `move_and_slide(v)`→set `velocity`
  then `move_and_slide()`, `yield`→`await`, `export var`→`@export var`, `onready`→`@onready`,
  `TileMap`→`TileMapLayer`, `instance()`→`instantiate()`, `connect("s", self, "f")`→`s.connect(f)`.
- **Missing `--import`** after adding assets or `class_name` scripts: loads fail with
  "No loader found" or unknown class.
- **Wrong node path** (`$Player` vs `%Player`, scene root vs `/root`): read the scene file.
- **Physics in `_process`**: move bodies in `_physics_process`.
- **`res://` is read-only in exports**: save games go to `user://`.
- **Export template version mismatch**: templates must match `godot --version` exactly.
- **Running as root** (containers): set `GODOT_SILENCE_ROOT_WARNING=1`.

## References

| File | Contents |
|---|---|
| `references/install.md` | check, install and upgrade (Windows, Linux), .NET build, templates, troubleshooting |
| `references/cli-workflow.md` | command-line options, headless runs, logs, builder scripts, screenshots, CI |
| `references/project-files.md` | project.godot sections, .tscn/.tres format, input maps, uids |
| `references/gdscript.md` | typed GDScript, signals, groups, autoloads, resources, await, common errors |
| `references/csharp.md` | C# projects without the editor, API mapping, signals, exports, interop, limits |
| `references/2d.md` | bodies, collisions, TileMapLayer, cameras, animation, pixel art, parallax |
| `references/2-5d.md` | isometric 3D with billboards, 2D isometric tiles, locked-axis 3D |
| `references/3d.md` | characters, cameras, lighting, environment, materials, glTF, CSG, navigation |
| `references/ui.md` | Control layout, containers, themes, focus, scaling, menus, HUD, localization |
| `references/game-systems.md` | input, scene changes, pause, save/load, audio, state machines, groups |
| `references/testing.md` | GUT, gdUnit4Net, playtest steps, what works headless |
| `references/export.md` | templates, presets, Windows/Linux/web/Android, checks |
| `references/mcp.md` | godot-editor-mcp: setup, toolsets, live play-testing, known problems |
