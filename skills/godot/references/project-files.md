# Project files: project.godot, .tscn, .tres

All are text (INI-like "ConfigFile"/"Variant" syntax). Godot rewrites them when the editor
or a builder saves; keep hand edits in the same style. Values use Godot constructors:
`Vector2(1, 2)`, `Vector3(0, 1, 0)`, `Color(1, 0.5, 0, 1)`, `Rect2(0, 0, 10, 10)`,
`PackedStringArray("a", "b")`, `PackedVector2Array(0, 0, 8, 0)`, `&"StringName"`,
`NodePath("Player/Sprite")`, `ExtResource("id")`, `SubResource("id")`.

## project.godot sections

```ini
config_version=5

[application]
config/name="Game"
run/main_scene="res://main.tscn"
config/features=PackedStringArray("4.8")        ; add "C#" for .NET projects
config/icon="res://icon.svg"

[autoload]
Game="*res://autoload/game.gd"                  ; * = instantiate as a node named Game

[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="canvas_items"              ; "viewport" for pixel art, "disabled" for tools
window/stretch/aspect="expand"

[input]
jump={
"deadzone": 0.2,
"events": [Object(InputEventKey,"physical_keycode":32), Object(InputEventJoypadButton,"button_index":0)]
}

[layer_names]
2d_physics/layer_1="world"
2d_physics/layer_2="player"

[physics]
common/physics_ticks_per_second=60

[rendering]
renderer/rendering_method="forward_plus"        ; "mobile" or "gl_compatibility"
textures/canvas_textures/default_texture_filter=0   ; 0 = nearest (pixel art)

[dotnet]
project/assembly_name="Game"                    ; C#: must match the .csproj name
```

### Input events in `[input]`

`Object(Class,"prop":value,...)` sets only the listed properties; this short form works.

| Event | Example |
|---|---|
| key by physical position | `Object(InputEventKey,"physical_keycode":65)` (A) |
| mouse button | `Object(InputEventMouseButton,"button_index":1)` (left) |
| gamepad button | `Object(InputEventJoypadButton,"button_index":0)` (bottom face) |
| gamepad axis | `Object(InputEventJoypadMotion,"axis":0,"axis_value":-1.0)` (left stick left) |

Keycodes: letters and digits = ASCII upper case (`A`=65, `0`=48), Space 32, Escape 4194305,
Tab 4194306, Enter 4194309, Left 4194319, Up 4194320, Right 4194321, Down 4194322,
Shift 4194325, Ctrl 4194326. Any other: `OS.find_keycode_from_string("PageDown")` in a
`-s` script. Built-in `ui_*` actions (`ui_left`, `ui_accept`, `ui_cancel`...) exist without
being listed. Alternatively add actions at startup with `InputMap.add_action()` and
`InputMap.action_add_event()` (an autoload); the editor then does not show them.

## Scene file (.tscn)

```ini
[gd_scene format=3]

[ext_resource type="Script" path="res://player/player.gd" id="1_script"]
[ext_resource type="Texture2D" path="res://assets/hero.png" id="2_tex"]
[ext_resource type="PackedScene" path="res://enemy/enemy.tscn" id="3_enemy"]

[sub_resource type="RectangleShape2D" id="shape_1"]
size = Vector2(32, 48)

[node name="Level" type="Node2D"]

[node name="Player" type="CharacterBody2D" parent="."]
position = Vector2(200, 400)
script = ExtResource("1_script")
speed = 300.0                                    ; an @export var of the script

[node name="Shape" type="CollisionShape2D" parent="Player"]
shape = SubResource("shape_1")

[node name="Sprite" type="Sprite2D" parent="Player"]
texture = ExtResource("2_tex")

[node name="Enemy" parent="." instance=ExtResource("3_enemy")]
position = Vector2(600, 400)

[node name="Score" type="Label" parent="UI"]    ; parent path from the root, "." = root
unique_name_in_owner = true                       ; reachable as %Score

[connection signal="body_entered" from="Goal" to="." method="_on_goal_body_entered"]
```
Rules:
- Order: header, `ext_resource`s, `sub_resource`s (before first use), nodes (parents before
  children), connections. The first node has no `parent`.
- `id` strings are free-form but unique per file. `uid="uid://..."` on the header and
  resources, and `unique_id=` on nodes, are optional: Godot adds them on save.
- Instanced scenes: `instance=ExtResource(...)` and no `type`. Override properties below.
  New children of an instance: `parent="Enemy"`. To change the instance's own children,
  add `[editable path="Enemy"]` after the nodes and then `[node name="Sprite" parent="Enemy"]`
  with the changed properties; simpler: expose an `@export` on the instance root.
- Only non-default properties are stored. Unknown property names are ignored silently:
  check spelling against the class reference.
- 3D transforms: `transform = Transform3D(xx, xy, xz, yx, yy, yz, zx, zy, zz, ox, oy, oz)`
  is the basis by **rows** then the origin. Easier and also accepted: `position = Vector3(...)`,
  `rotation_degrees = Vector3(-30, 45, 0)`, `scale = Vector3(...)`.
- Godot may rewrite `format=3` to `format=4` when it saves binary-heavy data (packed
  arrays, images); both load.

## Resource file (.tres)

```ini
[gd_resource type="Theme" format=3]

[sub_resource type="StyleBoxFlat" id="btn"]
bg_color = Color(0.2, 0.2, 0.25, 1)
corner_radius_top_left = 6

[resource]
default_font_size = 20
Button/styles/normal = SubResource("btn")
```
Custom resources: a script `class_name ItemData extends Resource` with `@export` vars, then
```ini
[gd_resource type="Resource" script_class="ItemData" format=3]

[ext_resource type="Script" path="res://data/item_data.gd" id="1"]

[resource]
script = ExtResource("1")
name = "Sword"
damage = 12
```

## UIDs and generated files

- `*.uid` next to scripts/shaders and `uid=` in `.import` files: stable ids so moved files
  keep working. Commit them. If a file is moved outside Godot, `res://` paths in scenes
  still work; uids are refreshed on the next `--import`.
- `*.import` next to each asset: import settings (commit). `.godot/`: cache (ignore).
- Never hand-edit `.godot/` contents; delete the folder to force a full re-import.
