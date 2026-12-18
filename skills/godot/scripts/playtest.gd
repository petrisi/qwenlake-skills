# Run a scene, drive it with input, read and check properties, save screenshots.
#   godot --path <project> --fixed-fps 60 -s <abs>/playtest.gd -- --scene res://main.tscn --shot /abs/out.png [--frames 30]
#   godot --path <project> --fixed-fps 60 -s <abs>/playtest.gd -- --scene res://main.tscn --steps /abs/steps.json
# Options: --size 1280x720 (window size).
# Steps: JSON array, each {"at": <physics frame>, <one op>}:
#   "press"/"release": "<action>"        "key": "<keycode name, e.g. Space>", "pressed": true|false
#   "click": [x, y] (left button, viewport pixels) or "<Control node>" (its centre)
#   "read": "<node>:<property>" (or a method without arguments)   "shot": "<png path>"
#   "expect": "<node>:<property>", with one of "eq"/"ne"/"gt"/"lt"/"ge"/"le": <value>
#   "call": "<node>:<method>", optional "args": [...]
#   "quit": true
# <node> is relative to the scene root ("." for the root) or absolute ("/root/Autoload").
# Prints one "PLAYTEST {json}" line per read/expect/shot; exit 1 if an expect failed or a node/property is missing.
# Screenshots need a display: under --headless they are skipped and reported.
extends SceneTree

var _steps: Array = []
var _frame := 0
var _failed := false
var _busy := false
var _done := false
var _scene: Node


func _initialize() -> void:
	var a := _args()
	if not a.has("scene"):
		printerr("PLAYTEST usage: -- --scene res://x.tscn (--shot out.png [--frames N] | --steps steps.json)")
		quit(2)
		return
	if a.has("steps"):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(a["steps"]))
		if not parsed is Array:
			printerr("PLAYTEST cannot read steps: ", a["steps"])
			quit(2)
			return
		_steps = parsed
	elif a.has("shot"):
		var n := int(a.get("frames", "30"))
		_steps = [{"at": n, "shot": a["shot"]}, {"at": n + 1, "quit": true}]
	else:
		_steps = [{"at": int(a.get("frames", "60")), "quit": true}]
	_steps.sort_custom(func(x, y): return x.get("at", 0) < y.get("at", 0))
	if a.has("size"):
		var wh: PackedStringArray = a["size"].split("x")
		DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	var packed := load(a["scene"]) as PackedScene
	if packed == null:
		printerr("PLAYTEST cannot load scene: ", a["scene"])
		quit(2)
		return
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene


func _physics_process(_delta: float) -> bool:
	if _busy or _done:
		return false
	_frame += 1
	_run_due()
	return false


func _run_due() -> void:
	while not _steps.is_empty() and int(_steps[0].get("at", 0)) <= _frame:
		var s: Dictionary = _steps.pop_front()
		if s.has("shot"):
			_busy = true
			await _shot(s["shot"])
			_busy = false
		elif s.has("quit"):
			_finish()
			return
		else:
			_do(s)
	if _steps.is_empty():
		_finish()


func _do(s: Dictionary) -> void:
	if s.has("press") or s.has("release"):
		var ev := InputEventAction.new()
		ev.action = s.get("press", s.get("release"))
		ev.pressed = s.has("press")
		ev.strength = 1.0 if ev.pressed else 0.0
		Input.parse_input_event(ev)
	elif s.has("key"):
		var ev := InputEventKey.new()
		ev.keycode = OS.find_keycode_from_string(s["key"])
		ev.physical_keycode = ev.keycode
		ev.pressed = s.get("pressed", true)
		Input.parse_input_event(ev)
	elif s.has("click"):
		var p: Vector2
		if s["click"] is String:
			var c := _node(s["click"]) as Control
			if c == null:
				_report({"at": _frame, "click": s["click"], "ok": false})
				return
			p = c.get_global_rect().get_center()
		else:
			p = Vector2(s["click"][0], s["click"][1])
		# Events arrive in window coordinates; the stretch transform maps viewport to window.
		p = root.get_final_transform() * p
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.position = p
			ev.global_position = p
			ev.pressed = down
			Input.parse_input_event(ev)
	elif s.has("read"):
		var r := _prop(s["read"])
		_report({"at": _frame, "read": s["read"], "value": _plain(r[1]), "ok": r[0]})
	elif s.has("expect"):
		var r := _prop(s["expect"])
		var ok: bool = r[0] and _compare(r[1], s)
		_failed = _failed or not ok
		_report({"at": _frame, "expect": s["expect"], "value": _plain(r[1]), "ok": ok})
	elif s.has("call"):
		var parts: PackedStringArray = s["call"].rsplit(":", true, 1)
		var n := _node(parts[0])
		if n == null or not n.has_method(parts[1]):
			_failed = true
			_report({"at": _frame, "call": s["call"], "ok": false})
		else:
			n.callv(parts[1], s.get("args", []))


func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		_report({"at": _frame, "shot": path, "ok": false, "note": "headless: no rendering"})
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	_report({"at": _frame, "shot": path, "ok": err == OK, "size": [img.get_width(), img.get_height()]})


# [found, value] for "<node>:<property[:sub]>" or "<node>:<method>" (no arguments).
func _prop(spec: String) -> Array:
	var i := spec.find(":")
	if i < 0:
		_failed = true
		return [false, null]
	var n := _node(spec.substr(0, i))
	if n == null:
		_failed = true
		return [false, null]
	var prop := spec.substr(i + 1)
	var first := prop.get_slice(":", 0)
	if prop == first and n.has_method(first):
		return [true, n.call(first)]
	if first in n:
		return [true, n.get_indexed(NodePath(prop))]
	_failed = true
	return [false, null]


func _node(path: String) -> Node:
	if path.begins_with("/"):
		return root.get_node_or_null(path)
	return _scene.get_node_or_null(path)


func _compare(v: Variant, s: Dictionary) -> bool:
	for op in ["eq", "ne", "gt", "lt", "ge", "le"]:
		if s.has(op):
			var w: Variant = s[op]
			if typeof(v) == TYPE_STRING or typeof(w) == TYPE_STRING:
				v = str(_plain(v))
				w = str(w)
			match op:
				"eq": return v == w
				"ne": return v != w
				"gt": return v > w
				"lt": return v < w
				"ge": return v >= w
				"le": return v <= w
	return false


func _plain(v: Variant) -> Variant:
	match typeof(v):
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [v.x, v.y]
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return [v.x, v.y, v.z]
		TYPE_COLOR:
			return [v.r, v.g, v.b, v.a]
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return v
	return str(v)


func _report(d: Dictionary) -> void:
	if d.has("ok") and not d["ok"] and not d.has("note"):
		_failed = true
	print("PLAYTEST ", JSON.stringify(d))


func _finish() -> void:
	if _done:
		return
	_done = true
	print("PLAYTEST done frames=%d failed=%s" % [_frame, _failed])
	quit(1 if _failed else 0)


func _args() -> Dictionary:
	var out := {}
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		if a[i].begins_with("--"):
			var k := a[i].substr(2)
			if i + 1 < a.size() and not a[i + 1].begins_with("--"):
				out[k] = a[i + 1]
				i += 1
			else:
				out[k] = ""
		i += 1
	return out
