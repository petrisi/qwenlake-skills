extends CharacterBody3D

const SPEED := 4.0


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	# Screen directions on the ground plane of an isometric camera rotated 45 degrees about Y.
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, deg_to_rad(45))
	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
