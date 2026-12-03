extends Camera3D

@export var player: Node3D
@export var offset := Vector3(0, 3, 4)
@export var follow_speed := 15.0
@export var follow_speed_vertical := 10.0
@export var zoom_modifier := 0.5
@export var zoom_speed := 10.0
@export var max_zoom_out := 1.5

@onready var base_distance := offset.z

var velocity := Vector3.ZERO
var _last_position := Vector3.ZERO


func _ready() -> void:
    _last_position = global_position


func _physics_process(delta: float) -> void:
    if player == null:
        return

    # Zoom out when moving fast
    var zoom := minf(absf(velocity.x) * zoom_modifier, max_zoom_out)
    offset.z = lerpf(offset.z, base_distance + zoom, 1.0 - exp(-zoom_speed * delta))

    # Follow each axis at own speed
    var target := player.global_position + offset
    var pos := global_position
    pos.x = lerpf(pos.x, target.x, 1.0 - exp(-follow_speed * delta))
    pos.y = lerpf(pos.y, target.y, 1.0 - exp(-follow_speed_vertical * delta))
    pos.z = lerpf(pos.z, target.z, 1.0 - exp(-follow_speed * delta))
    global_position = pos

    velocity = (global_position - _last_position) / delta
    _last_position = global_position