extends Camera3D

@export var player: Node3D
@export var offset := Vector3(0, 3, 2)
@export var follow_speed := 5.0
@export var zoomModifier = .5
var base = offset.z
var velocity := Vector3.ZERO
var _last_position := Vector3.ZERO

func _ready() -> void:
	_last_position = global_position
	
	
func _physics_process(delta: float) -> void:
	if player == null:
		return
	var target := player.global_position + offset
	global_position = global_position.lerp(target, 1.0 - exp(-follow_speed * delta))
	
	velocity = (global_position - _last_position) / delta
	_last_position = global_position
	
	var zoom = base + (abs(velocity.x) * zoomModifier)
	offset.z = lerpf(offset.z, zoom, 1.0)
