extends GutTest


func test_constants() -> void:
	var p: CharacterBody2D = preload("res://player.tscn").instantiate()
	add_child_autofree(p)
	assert_eq(p.SPEED, 220.0)


func test_falls_under_gravity() -> void:
	var p: CharacterBody2D = preload("res://player.tscn").instantiate()
	add_child_autofree(p)
	await wait_physics_frames(10)
	assert_gt(p.position.y, 0.0, "player moved down")


func test_autoload_is_available() -> void:
	assert_not_null(Game)
	assert_eq(Game.jumps, 0)
