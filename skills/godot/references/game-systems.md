# Game systems

## Input

- Define actions (`move_left`, `jump`, `pause`) in `[input]` (`project-files.md`) and read
  actions in code, never raw keys: `Input.is_action_pressed("jump")`,
  `is_action_just_pressed`, `Input.get_axis("left", "right")`,
  `Input.get_vector("left", "right", "up", "down")` (deadzone handled).
- Event-driven input: `_unhandled_input(event)` with `event.is_action_pressed("pause")`;
  UI gets events first (`_gui_input`), then `_unhandled_input`.
- Rebinding: `InputMap.action_erase_events(a)` + `InputMap.action_add_event(a, ev)`; save the
  bindings yourself (e.g. in the settings file).
- Gamepad: same actions with `InputEventJoypadButton` / `InputEventJoypadMotion` events;
  `Input.get_connected_joypads()`.
- Mouse: `InputEventMouseButton`, `InputEventMouseMotion.relative`; captured mode for
  shooters: `Input.mouse_mode = Input.MOUSE_MODE_CAPTURED`.

## Scenes and flow

- Change level: `get_tree().change_scene_to_file("res://levels/level_2.tscn")` (or
  `change_scene_to_packed`). Persistent state lives in an autoload (`Game`), not in the level.
- Loading screen for big scenes: `ResourceLoader.load_threaded_request(path)`, poll
  `load_threaded_get_status(path, progress)` in `_process`, then `load_threaded_get(path)`.
- Spawning: `var e := enemy_scene.instantiate(); e.global_position = p; level.add_child(e)`.
- Communication: parent → child by calling methods; child → parent by signals; unrelated
  systems by an autoload "event bus" with signals (`Events.player_died.emit()`), or groups.

## Pause

`get_tree().paused = true` stops `_process`/`_physics_process` of nodes with the default
`process_mode` (`PROCESS_MODE_INHERIT` from a pausable root). Pause menu, music:
`process_mode = PROCESS_MODE_ALWAYS` (or `WHEN_PAUSED`). Timers and tweens follow their
node's mode.

## Save and load

Write to `user://` (`%APPDATA%\Godot\app_userdata\<name>` on Windows,
`~/.local/share/godot/app_userdata/<name>` on Linux; `config/use_custom_user_dir` changes it).
`res://` is read-only in exported games.

| Data | Format |
|---|---|
| settings (volume, keys, window) | `ConfigFile`: `cfg.set_value("audio", "music", 0.8); cfg.save("user://settings.cfg")` |
| save game | JSON (`JSON.stringify(dict)`, `JSON.parse_string(text)`) for portable, readable data |
| complex typed data | a custom `Resource` with `ResourceSaver.save(res, "user://save.tres")` (loading a .tres can run scripts: only load your own files) |

```gdscript
func save_game() -> void:
	var data := {"level": Game.level, "score": Game.score, "pos": [player.position.x, player.position.y]}
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))

func load_game() -> void:
	if not FileAccess.file_exists("user://save.json"):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	Game.score = int(data["score"])                  # JSON numbers come back as float
```
Version the save data (`"version": 1`) and handle missing keys.

## Audio

- `AudioStreamPlayer` (UI, music), `AudioStreamPlayer2D/3D` (positional). `.ogg` for music
  (loop in import settings), `.wav` for short effects.
- Buses (`default_bus_layout.tres`): Master → Music, SFX; volume in dB:
  `AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(0.8))`.
- Many overlapping effects: one player per sound with `max_polyphony`, or a small pool.
- Headless runs use a dummy audio driver: sounds "play" but nothing is heard.

## State machines

Simple: an `enum` + `match` in `_physics_process`. Bigger: one node per state with
`enter()`, `exit()`, `physics_update(delta)` and a parent that switches; or
`AnimationTree` state machines for animation-driven characters. Keep transitions in one
place and log them while debugging (`print("state ", old, " -> ", new)`).

## Groups and lookups

`add_to_group("enemies")` (or `groups=["enemies"]` in `.tscn` node headers),
`get_tree().get_nodes_in_group()`, `get_tree().call_group()`, `is_in_group()`. Cheaper and
safer than long node paths.

## Timing and randomness

- `Timer` nodes (`one_shot`, `autostart`, `timeout` signal) or `await get_tree().create_timer(t).timeout`.
- Frame-rate independence: multiply speeds by `delta`; physics runs at
  `physics_ticks_per_second` (60).
- Seeded randomness for tests and replays: a `RandomNumberGenerator` with a fixed `seed`.

## Performance basics

- Profile first: `Performance.get_monitor(Performance.TIME_PROCESS)`,
  `OBJECT_NODE_COUNT`, `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`; print them from a play-test `read`
  or a debug autoload.
- Fewer nodes doing per-frame work: disable processing when idle (`set_physics_process(false)`),
  pool frequently spawned objects, use `MultiMesh` for many copies.
- Static typing in GDScript; heavy algorithms in C# or a GDExtension.
