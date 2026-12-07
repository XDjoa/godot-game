extends Camera3D

@export var target: Node3D
@export var distance := 6.0
@export var height := 0.0
@export var follow_speed := 8.0     # position smoothing
@export var invert = true


var focus := Vector3.ZERO           # smoothed point the camera orbits around


func _ready() -> void:
	process_physics_priority = 100  # run after the player has moved and rotated
	if target:
		focus = target.global_position
	_lock_to_target(1.0)


func _physics_process(delta: float) -> void:
	var t := 1.0 if follow_speed <= 0.0 else 1.0 - exp(-follow_speed * delta)
	_lock_to_target(t)


func _lock_to_target(follow_t: float) -> void:
	if target == null:
		return
	focus = focus.lerp(target.global_position, follow_t)    # smoothed
	var yaw := target.global_rotation.y + (PI if invert else 0.0)
	var facing := Basis(Vector3.UP, yaw)
	global_position = focus + facing * Vector3(0.0, height, distance)
	global_rotation = Vector3(0.0, yaw, 0.0)
