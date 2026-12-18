# Compile every GDScript in the project; print each failure, exit 1 if any.
# Run after `--import` so class_name globals are known:
#   godot --headless --path <project> -s <abs>/check.gd [-- --addons]
# --addons also checks res://addons (skipped by default).
extends SceneTree


func _initialize() -> void:
	var with_addons := "--addons" in OS.get_cmdline_user_args()
	var files: Array[String] = []
	_scan("res://", files, with_addons)
	var bad := 0
	for f in files:
		var s := ResourceLoader.load(f, "GDScript", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
		if s == null or not s.can_instantiate():
			bad += 1
			printerr("CHECK FAIL ", f)
	print("CHECK %d scripts, %d failed" % [files.size(), bad])
	quit(1 if bad > 0 else 0)


func _scan(dir: String, out: Array[String], with_addons: bool) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with("."):
			continue
		if d == "addons" and dir == "res://" and not with_addons:
			continue
		_scan(dir.path_join(d), out, with_addons)
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() == "gd":
			out.append(dir.path_join(f))
