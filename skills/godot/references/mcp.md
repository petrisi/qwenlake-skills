# Optional: live editor control with godot-editor-mcp

`godot-editor-mcp` (github.com/hybridindie/godot-mcp, MIT, PyPI) is an MCP server plus a
Godot addon. The addon runs inside an **open editor** and connects to the server; the
agent then edits scenes with undo, plays the game in the editor, sends input, reads live
values and takes screenshots through tool calls. Tested 2026-12-16: version 2026.12.11
with Godot 4.8 on Linux (editor under Xvfb) and Windows 11. Young project (since 2026-06,
one main author, weekly releases): pin the version and re-check after upgrades. No C#
tools (GDScript only).

Use it for interactive sessions with a running editor (watching the editor, live tweaks,
input-driven debugging). For unattended work the command line (`SKILL.md`) needs no editor
and covers C#; prefer it.

## Setup

```sh
uv tool install godot-editor-mcp            # shim in ~/.local/bin (Windows: %USERPROFILE%\.local\bin, not on PATH by default)
# addon of the same version into the project:
curl -L -o addon.zip https://github.com/hybridindie/godot-mcp/releases/download/2026.12.11/godot_mcp_addon.zip
unzip addon.zip -d <project>                # creates addons/godot_mcp/
```
Enable the addon without the editor UI, in `project.godot`:
```ini
[editor_plugins]
enabled=PackedStringArray("res://addons/godot_mcp/plugin.cfg")
```
Register in qwenlake's `mcp.json` (`qwenlake mcp paths` shows where):
```json
{ "mcpServers": {
    "godot": { "command": "<abs path>/godot-editor-mcp", "lifetime": "session",
               "env": { "GODOT_MCP_PROJECT_DIR": "<abs project path>", "GODOT_MCP_GODOT_BIN": "<abs godot binary>",
                        "GODOT_MCP_CHECK_UPDATES": "0" } }
} }
```
Start the editor (needs a display; Linux server: `xvfb-run -a godot --editor --path <project>`),
then check: `godot-editor-mcp doctor --project <project>` (all `[ok]` once the server runs) and
the `godot_health_check` tool (`bridge_connected: true`, `editor_status: ready`).
- The server checks PyPI for updates at start: `GODOT_MCP_CHECK_UPDATES=0` turns it off.
- `GODOT_MCP_GODOT_BIN` is used for headless runs (`godot_runtime_run_and_capture`); qwenlake
  starts MCP servers with a minimal environment, so give the absolute path.
- The bridge listens on `127.0.0.1:9080`. Two servers (two projects at once) collide: give
  each its own `GODOT_MCP_BRIDGE_URL` and point that project's addon at the same port (see
  the project's "Configure your client" docs). Not tested here.

## Toolsets

Only `core` and `inspection` (29 tools) are on at start; enable more per task:
`godot_enable_toolset(category="author,playtest,editor")` (bundles: `author`, `playtest`,
`ship`; 183 tools with those three). qwenlake lists tools fresh on every call, so newly
enabled tools are usable right away.

| Toolset | Examples |
|---|---|
| `scene_edit` | `godot_scene_edit_create_scene`, `_create_node`, `_set_node_property`, `_attach_script`, `_save_scene`, `_open_scene` |
| `scripts` | `godot_scripts_write`, `_patch`, `_get_parse_errors` (line-accurate) |
| `runtime` | `godot_runtime_play_scene`, `_stop_scene`, `_get_game_scene_tree`, `_read_property`, `_capture_game_screenshot`, `_run_and_capture` (headless run, errors) |
| `input` | `godot_input_simulate_action`, `_simulate_key`, `_simulate_mouse`, `_play_sequence` |
| `testing` | `godot_testing_run_test_scenario`, `_assert_node_state`, `_compare_screenshots`, `_run_tests` (GUT) |
| `editor` | `godot_editor_capture_screenshot` |
| others | `physics`, `tilemap`, `theme_ui`, `scene_3d`, `animation`, `particles`, `navigation`, `audio`, `shader`, `input_map`, `export`, `profiling`, `debugger` |

Screenshots come back as images; qwenlake saves them to a file and prints the path.

## Live play-test (tested sequence)

1. `godot_resources_edit_register_autoload(name="McpRuntimeProbe", path="res://addons/godot_mcp/mcp_runtime_probe.gd", confirm=true)`
   — once per project; every runtime tool needs this probe in the game.
2. `godot_runtime_play_scene(scene_path="res://main.tscn")`, wait 3-5 s.
3. `godot_runtime_get_game_scene_tree()` — live paths are absolute: `/root/main/Player`.
4. `godot_input_simulate_action(action="ui_right", pressed=true)`, wait, `pressed=false`.
5. `godot_runtime_read_property(node_path="/root/main/Player", property="position")`.
6. `godot_runtime_capture_game_screenshot()`, then `godot_runtime_stop_scene()`.

## Known problems (2026.12.11)

- Colours given as strings (`"Color(0.9, 0.3, 0.2)"`) are silently set to black; pass objects
  `{"r": 0.9, "g": 0.3, "b": 0.2, "a": 1}`. Vectors work as objects `{"x": 1, "y": 2}`.
- Shape types need class names: `RectangleShape2D`, `BoxShape3D` (not `rectangle`).
- Project settings and autoloads need `confirm=true` (else `PRECONDITION_FAILED`).
- `godot_testing_run_test_scenario` events accept only `key`/`mouse`/`action` types (no waits).
- Runtime tools fail with "runtime probe is not connected" until step 1 is done; after many
  play/stop cycles the editor can run out of debugger sessions: restart the editor.
- Under Xvfb the editor logs harmless `BadWindow` X errors from the embedded game window.
