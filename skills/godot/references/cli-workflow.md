# Command line workflow

`G` = `godot` (Linux), `godot_console` (Windows), or the .NET build's console binary.
Always pass `--path <project>` (or run from the project folder).

## Options used most

| Command | Does |
|---|---|
| `G --version` | engine version |
| `G --headless --path P --import` | import assets, update class cache (`.godot/`), then quit |
| `G --headless --path P --quit-after N` | run the main scene N frames, no window, dummy renderer |
| `G --headless --path P res://x.tscn --quit-after N` | run another scene |
| `G --path P` | run the game in a window |
| `G --headless --path P -s res://tools/x.gd` | run a script (extends `SceneTree` or `MainLoop`) instead of the game |
| `G --headless --path P -s x.gd -- --my-arg v` | arguments after `--` reach `OS.get_cmdline_user_args()` |
| `G --headless --check-only -s file.gd` | parse one script only (prefer `check.gd` for the whole project) |
| `--fixed-fps 60` | every frame advances exactly 1/60 s: deterministic tests |
| `--resolution 1280x720`, `--position 0,0`, `--windowed` | window placement |
| `--rendering-driver opengl3` / `vulkan` / `d3d12` | force a renderer backend |
| `--write-movie out.png --fixed-fps 30 --quit-after 90` | record frames as `out00000000.png`... and the audio as `out.wav` (needs a display) |
| `G --headless --path P --export-release "<preset>" out` | export (also `--export-debug`, `--export-pack` for .pck/.zip) |
| `--verbose`, `--debug` (`-d`) | more log, local debugger on errors (do not use `-d` unattended: it waits on errors) |
| `--editor` (`-e`) | open the editor (needs a display) |

Exit code: `quit(code)` from scripts; a crashing script does not change the exit code by
itself, so read the log for `SCRIPT ERROR` / `ERROR:` and treat them as failures.

## Reading the log

- `SCRIPT ERROR: <msg>` + `at: function (res://file.gd:LINE)`: runtime error in a script.
- `ERROR: ... at: ... (core/..)`: engine error; often a wrong path, missing resource, or
  a property set on the wrong node type.
- `WARNING:`: usually worth fixing (unused variables, integer division, shadowing).
- Parse errors: `Parse Error: <msg>` with file and line (`check.gd` prints `CHECK FAIL res://x.gd`
  plus the engine's message above it).
- `ObjectDB instances leaked at exit` / `RID allocations ... leaked` in scripts: nodes made
  in a `-s` script and not freed; `free()` them before `quit()`.

## Headless vs rendered

| | `--headless` | window (display or `xvfb-run -a`) |
|---|---|---|
| Physics, scripts, signals, input actions | yes | yes |
| Rendering, screenshots, `--write-movie` | no (dummy renderer) | yes |
| GPU needed | no | no (llvmpipe works, slower) |
| Audio | dummy | real if a device exists |

Positions, velocities and game state are identical in both with `--fixed-fps`.

## Builder scripts (generate scenes and resources)

Use for levels, tile maps, many similar nodes, generated textures or meshes:
```gdscript
# tools/build_level.gd  -- run: G --headless --path . -s res://tools/build_level.gd
extends SceneTree

func _initialize() -> void:
	var root := Node2D.new()
	root.name = "Level"
	var wall := StaticBody2D.new()
	wall.name = "Wall"
	root.add_child(wall)
	wall.owner = root                        # without owner the node is not saved
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	wall.add_child(shape)
	shape.owner = root
	var player := (load("res://player/player.tscn") as PackedScene).instantiate()
	root.add_child(player)
	player.owner = root                      # only the instance root, not its children
	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err == OK:
		err = ResourceSaver.save(packed, "res://level.tscn")
	root.free()
	print("build: ", error_string(err))
	quit(0 if err == OK else 1)
```
- Resources (`Theme`, `TileSet`, materials) save with `ResourceSaver.save(res, "res://x.tres")`.
- Generated images: `Image.create(w, h, false, Image.FORMAT_RGBA8)` → `ImageTexture.create_from_image(img)`
  (embedded in the scene) or `img.save_png("res://assets/x.png")` then `--import` and load
  the PNG as a normal asset (better for real art).
- Re-run the builder and the verify loop after changing it; keep builders in `tools/` and
  exclude that folder from exports (`exclude_filter="tools/*"`).

## Screenshots and videos

- `playtest.gd -- --scene res://x.tscn --shot /abs/x.png --frames 30 [--size WxH]` (one shot).
- Steps file with several `shot` ops for before/after pictures.
- `G --path P --write-movie /abs/frames/f.png --fixed-fps 30 --quit-after 150` records every
  frame of the main scene; `f.avi` records MJPEG video. Turn frames into a GIF or MP4 with
  ffmpeg (see `media-processing`).
- Window size = project viewport size unless `--size`/`--resolution` is given. A smaller
  screen (VM) shrinks the window; stretch settings decide how the content scales.

## CI

```sh
G --headless --path . --import
G --headless --path . -s $S/check.gd
G --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://test -gexit -gjunit_xml_file=build/gut.xml
xvfb-run -a G --path . --fixed-fps 60 -s $S/playtest.gd -- --scene res://main.tscn --steps test/steps.json
G --headless --path . --export-release "Linux" build/game.x86_64
```
Cache `.godot/` between runs to skip most of the import.
