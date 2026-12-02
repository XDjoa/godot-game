extends CharacterBody3D

const SPEED = 1.0
const JUMP_VELOCITY = 4.5

@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D

func _physics_process(delta: float) -> void:
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Handle jump.
	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		sprite.play("jump")
		velocity.y = JUMP_VELOCITY

	# Get the input direction and handle the movement/deceleration.
	var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * SPEED
		
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		


	move_and_slide()
	_update_animation(input_dir)

# NEW
func _update_animation(input_dir: Vector2) -> void:
	# Flip the sprite based on horizontal input
	if input_dir.x != 0:
		sprite.flip_h = input_dir.x < 0

	# Walk if moving in any direction, otherwise idle
	if input_dir != Vector2.ZERO:
		if is_on_floor():
			sprite.play("walk")
	else:
		if is_on_floor():
			sprite.play("idle")
