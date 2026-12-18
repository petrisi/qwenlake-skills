extends CharacterBody2D

const SPEED := 220.0
const JUMP_VELOCITY := -420.0

var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
		Game.jumps += 1
	velocity.x = Input.get_axis("move_left", "move_right") * SPEED
	move_and_slide()
