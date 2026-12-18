# Builds res://level.tscn: a generated tile, a TileSet with collision, a TileMapLayer, the player.
#   godot --headless --path . -s res://tools/build_level.gd
extends SceneTree

const T := 16


func _initialize() -> void:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.45, 0.3, 0.2))
	img.fill_rect(Rect2i(0, 0, T, 4), Color(0.3, 0.7, 0.3))

	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.texture_region_size = Vector2i(T, T)
	ts.add_source(src, 0)
	src.create_tile(Vector2i.ZERO)
	var td := src.get_tile_data(Vector2i.ZERO, 0)
	td.add_collision_polygon(0)
	var h := T / 2.0
	td.set_collision_polygon_points(0, 0, PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)]))

	var level := Node2D.new()
	level.name = "Level"
	var ground := TileMapLayer.new()
	ground.name = "Ground"
	ground.tile_set = ts
	for x in 60:
		ground.set_cell(Vector2i(x, 30), 0, Vector2i.ZERO)
	for x in range(20, 26):
		ground.set_cell(Vector2i(x, 26), 0, Vector2i.ZERO)
	level.add_child(ground)
	ground.owner = level

	var player := (load("res://player.tscn") as PackedScene).instantiate()
	player.position = Vector2(100, 300)
	level.add_child(player)
	player.owner = level

	var packed := PackedScene.new()
	var err := packed.pack(level)
	if err == OK:
		err = ResourceSaver.save(packed, "res://level.tscn")
	level.free()
	print("build_level: ", error_string(err))
	quit(0 if err == OK else 1)
