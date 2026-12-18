# UI: menus, HUD, settings, tool apps

UI nodes inherit `Control`: rectangles positioned by **anchors** and **offsets**, or laid out
by a parent **Container**. Prefer containers; use anchors only for the outer frame.

## Layout

- Full-screen root: `anchors_preset = 15` (`anchor_right = 1.0`, `anchor_bottom = 1.0`,
  `grow_horizontal = 2`, `grow_vertical = 2`, `layout_mode = 3`). Children of a non-container
  Control use `layout_mode = 1` (anchors); children of containers use `layout_mode = 2`.
- Containers: `VBoxContainer`/`HBoxContainer` (stack, `separation`), `GridContainer`
  (`columns`), `MarginContainer` (padding: `theme_override_constants/margin_left`...),
  `CenterContainer`, `PanelContainer` (background panel), `ScrollContainer`,
  `TabContainer`, `HSplitContainer`, `FlowContainer`, `AspectRatioContainer`.
- Child sizing in containers: `size_flags_horizontal` / `_vertical` = 3 (fill + expand) to take
  space, `custom_minimum_size` for a minimum, `size_flags_stretch_ratio` for proportions.
- Text: `Label` (`autowrap_mode = 3` for wrapping, `horizontal_alignment = 1` centre),
  `RichTextLabel` (`bbcode_enabled`, `[b]`, `[color=red]`, `[url]`), `LineEdit`, `TextEdit`.
- Controls: `Button`, `CheckBox`, `CheckButton`, `OptionButton`, `SpinBox`, `HSlider`,
  `ProgressBar`, `TextureRect`, `ItemList`, `Tree`, `PopupMenu`, `ConfirmationDialog`,
  `FileDialog` (`use_native_dialog = true` for the OS dialog).
- `unique_name_in_owner = true` and `%Name` in scripts keep code working when layout changes.

Complete example (tested): `tests/godot/pui/menu.tscn` in the skill pack — a centred menu
with a title, two buttons and a status label.

## Scaling to window sizes

`[display] window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"` with a base
size (e.g. 1280x720): UI scales with the window, extra space is added on the long side, and
anchored/container layouts fill it. Pixel-art UI: `mode="viewport"` + integer scale. Tools and
editors (dense UI at native size): `mode="disabled"` and design with containers. Phones: use
`DisplayServer.get_display_safe_area()` for notches.

Check sizes with screenshots at two window sizes (`playtest.gd --size 1280x720` and
`--size 800x600`).

## Themes

One project theme: `[gui] theme/custom="res://theme.tres"` (applies to every Control), or
`theme = ExtResource(...)` on a root Control for one branch. In the `.tres`:
```ini
[resource]
default_font_size = 24
default_font = ExtResource("font")                     ; a .ttf/.otf FontFile
Button/styles/normal = SubResource("btn_normal")       ; StyleBoxFlat: bg_color, corner_radius_*, content_margin_*
Button/styles/hover = SubResource("btn_hover")
Button/styles/pressed = SubResource("btn_pressed")
Button/styles/focus = SubResource("btn_focus")          ; keyboard/gamepad focus ring
Button/colors/font_color = Color(1, 1, 1, 1)
Label/font_sizes/font_size = 24
TitleLabel/base_type = &"Label"                         ; a type variation
TitleLabel/font_sizes/font_size = 48
```
Use a variation with `theme_type_variation = &"TitleLabel"` on a node. Per-node overrides
(`theme_override_colors/font_color`, `theme_override_font_sizes/font_size`,
`theme_override_styles/panel`) are fine for one-offs. Build bigger themes in a builder
script (`Theme.new()`, `set_stylebox("normal", "Button", sb)`, `ResourceSaver.save`).

## Focus and controller navigation

- Call `grab_focus()` on the first button when a menu opens, or no gamepad/keyboard input
  reaches the menu.
- Arrow keys / d-pad move focus through `ui_up/down/left/right` along containers; override
  with `focus_neighbor_*` paths. `ui_accept` presses the focused button.
- `focus_mode = 0` on decorative controls. `mouse_filter = 2` (ignore) on overlays that must
  not block clicks.

## Menus, HUD and screens

- HUD: a `CanvasLayer` (layer 1+) holding a full-rect Control; it ignores the game camera.
  Update by signals from the game (`health_changed.connect(_on_health)`), not polling.
- Pause menu: `process_mode = PROCESS_MODE_WHEN_PAUSED` on the menu, `get_tree().paused = true`.
- Screen changes: `get_tree().change_scene_to_file("res://ui/settings.tscn")`, or show/hide
  panels in one scene for small menus.
- Dialogs: `AcceptDialog`/`ConfirmationDialog` with `popup_centered()`.
- Animate with tweens (`modulate:a`, `scale`); set `pivot_offset` to the centre before scaling.

## Text and localization

Put user-facing strings through translation keys: `tr("MENU_START")` or set `text` to the key
(auto-translated). Add a CSV (`keys,en,fi`) or `.po` files to
`[internationalization] locale/translations=PackedStringArray("res://i18n/text.en.translation", ...)`
(CSV imports produce `.translation` files). Switch with `TranslationServer.set_locale("fi")`.
Use a font that covers the needed scripts; fallback fonts in the FontFile.

## Tool-style apps (non-game)

Godot works for desktop tools (editors, dashboards): `mode="disabled"` stretch,
`[application] run/low_processor_mode=true` (redraws only on change), native file dialogs,
`DisplayServer.window_set_title()`, `OS.shell_open(url)`. Keep logic in plain scripts so it
can be unit-tested.

## Checks

Play-test with `click` on a Control path (centre of the control, converted to window
coordinates by the script), `press` of `ui_*` actions for keyboard navigation, `expect` on
`text`, `visible`, `has_focus`, `disabled`, and screenshots of each screen.
