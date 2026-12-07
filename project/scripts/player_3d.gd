extends CharacterBody3D

# Run
const RUN_SPEED = 2.0
const WALK_SPEED = 1.4
const ACCEL = 30.0
const DECEL = 45.0
const AIR_ACCEL = 22.0
const AIR_DECEL = 22.0
const OVERSPEED_DECEL = 10.0
const AIR_OVERSPEED_DECEL = 1.0

# Jump
const JUMP_HEIGHT = 0.8
const JUMP_TIME_TO_APEX = 0.4
const FALL_GRAVITY_MULT = 1.2
const JUMP_CUT = 0.5
const MAX_FALL_SPEED = 10.0
const COYOTE_TIME = 0.1
const JUMP_BUFFER_TIME = 0.1

const GRAVITY = 2.0 * JUMP_HEIGHT / (JUMP_TIME_TO_APEX * JUMP_TIME_TO_APEX)
const JUMP_VELOCITY = 2.0 * JUMP_HEIGHT / JUMP_TIME_TO_APEX

# Dash
const DASH_SPEED = 6.0
const DASH_TIME = 0.1
const DASH_COOLDOWN = 0.15
const DASH_END_SPEED = 5.0
const DASH_END_UP_MULT = 0.75

# Path
const PATH_GROUP = "player_path"   # put your Path3D in this group
const TANGENT_STEP = 0.25          # distance (m) either side used to estimate direction

@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D

var max_speed := WALK_SPEED
var is_dashing := false
var can_dash := true
var dash_timer := 0.0
var dash_cooldown_timer := 0.0
var dash_direction := Vector2.ZERO
var coyote_timer := 0.0
var jump_buffer_timer := 0.0

# Path state
var path: Path3D
var tangent := Vector3.RIGHT
var path_offset := 0.0

@export var invert = true

func _ready() -> void:
	path = get_tree().get_first_node_in_group(PATH_GROUP) as Path3D
	if path == null:
		push_warning("Player: no Path3D found in group '%s', moving along the world X axis." % PATH_GROUP)


# Call from a trigger zone to switch to a different path
func set_path(new_path: Path3D) -> void:
	path = new_path


func _physics_process(delta: float) -> void:
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if invert:
		input_dir.x = -input_dir.x
	# Where are we on the path, and which way does it point?
	_update_path_frame()

	# Timers
	dash_cooldown_timer = maxf(dash_cooldown_timer - delta, 0.0)
	coyote_timer = COYOTE_TIME if is_on_floor() else maxf(coyote_timer - delta, 0.0)
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		jump_buffer_timer = maxf(jump_buffer_timer - delta, 0.0)

	# Touching ground recharges dash
	if is_on_floor() and not is_dashing and dash_cooldown_timer == 0.0:
		can_dash = true

	if Input.is_action_just_pressed("dash") and can_dash and not is_dashing:
		_start_dash(input_dir)

	# All movement logic below works in "path space":
	# velocity.x = speed along the path, velocity.y = vertical
	if is_dashing:
		_process_dash(delta)
	else:
		_process_movement(delta)

	# path space -> world space
	velocity = tangent * velocity.x + Vector3.UP * velocity.y
	move_and_slide()
	# world space -> path space (so walls, speed checks and animation still work)
	velocity = Vector3(velocity.dot(tangent), velocity.y, 0.0)

	# Pull back onto the curve so we don't drift off it on bends
	_snap_to_path()

	# Drop back to walk speed once the run/boost has fully faded or you hit a wall
	if absf(velocity.x) < RUN_SPEED and absf(velocity.x) > WALK_SPEED:
		max_speed = RUN_SPEED

	if absf(velocity.x) < WALK_SPEED:
		max_speed = WALK_SPEED

	_update_animation(input_dir)


# ---------------------------------------------------------------------------
# Path helpers
# ---------------------------------------------------------------------------

func _update_path_frame() -> void:
	if path == null or path.curve == null or path.curve.point_count < 2:
		return

	var curve := path.curve
	var length := curve.get_baked_length()
	if length <= 0.0:
		return

	path_offset = curve.get_closest_offset(path.to_local(global_position))

	var a := path.to_global(curve.sample_baked(clampf(path_offset - TANGENT_STEP, 0.0, length)))
	var b := path.to_global(curve.sample_baked(clampf(path_offset + TANGENT_STEP, 0.0, length)))
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)

	if flat.length_squared() > 0.000001:
		tangent = flat.normalized()
		rotation.y = atan2(-tangent.z, tangent.x)  # face along the path


func _snap_to_path() -> void:
	if path == null or path.curve == null or path.curve.point_count < 2:
		return

	# Recompute the offset from where we ended up after moving,
	# otherwise we would be pulled back to where the frame started.
	path_offset = path.curve.get_closest_offset(path.to_local(global_position))
	var p := path.to_global(path.curve.sample_baked(path_offset))
	global_position.x = p.x 
	global_position.z = p.z  # leave y alone, gravity and jumps own it


# ---------------------------------------------------------------------------
# Movement
# ---------------------------------------------------------------------------

func _process_movement(delta: float) -> void:
	# Gravity
	if not is_on_floor():
		var g := GRAVITY if velocity.y > 0.0 else GRAVITY * FALL_GRAVITY_MULT
		velocity.y = maxf(velocity.y - g * delta, -MAX_FALL_SPEED)

	# Jump
	if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = JUMP_VELOCITY
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		# scaling animation for jumping
		scale_to(Vector3(1, 2.3, 2), 0.1,
			func(): scale_to(Vector3(2, 2, 2), 0.3))
		sprite.play("jump")

	# Variable jump height
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= JUMP_CUT

	# Horizontal movement
	var move_x := Input.get_axis("move_left", "move_right")
	if invert: move_x = -move_x
	var target := move_x * max_speed
	var on_floor := is_on_floor()

	var over_max := absf(velocity.x) > max_speed
	var pushing_against := move_x != 0.0 and signf(move_x) != signf(velocity.x)

	var rate: float
	if over_max and not pushing_against:
		# Faster than normal max speed: let the boost bleed off slowly
		rate = OVERSPEED_DECEL if on_floor else AIR_OVERSPEED_DECEL
	else:
		var braking := move_x == 0.0 or pushing_against
		if on_floor:
			rate = DECEL if braking else ACCEL
		else:
			rate = AIR_DECEL if braking else AIR_ACCEL

	velocity.x = move_toward(velocity.x, target, rate * delta)


func _start_dash(input_dir: Vector2) -> void:
	var dir := Vector2(input_dir.x, -input_dir.y)

	if dir == Vector2.ZERO:
		dir = Vector2(-1.0 if sprite.flip_h else 1.0, 0.0)

	# Snap to 8 directions
	dash_direction = Vector2.from_angle(snappedf(dir.angle(), PI / 4.0))
	dash_direction.x = snappedf(dash_direction.x, 0.001)
	dash_direction.y = snappedf(dash_direction.y, 0.001)

	# Face the dash direction
	if dash_direction.x != 0.0:
		sprite.flip_h = dash_direction.x < 0.0

	is_dashing = true
	can_dash = false
	dash_timer = DASH_TIME

	if sprite.sprite_frames.has_animation("dash"):
		sprite.play("dash")


func _process_dash(delta: float) -> void:
	dash_timer -= delta
	if dash_timer <= 0.0:
		_end_dash()
	else:
		# No gravity while dashing
		velocity = Vector3(dash_direction.x, dash_direction.y, 0.0) * DASH_SPEED


func _end_dash() -> void:
	is_dashing = false
	dash_cooldown_timer = DASH_COOLDOWN

	if is_on_floor():
		max_speed = RUN_SPEED

	velocity = Vector3(dash_direction.x, dash_direction.y, 0.0) * DASH_END_SPEED
	if velocity.y > 0.0:
		velocity.y *= DASH_END_UP_MULT


func scale_to(target_scale: Vector3, duration: float = 0.1, onComplete: Callable = Callable()) -> void:
	var tween := create_tween()
	tween.tween_property(self, "scale", target_scale, duration)\
		.set_trans(Tween.TRANS_EXPO)\
		.set_ease(Tween.EASE_OUT)
	if onComplete.is_valid():
		tween.tween_callback(onComplete)


func _update_animation(input_dir: Vector2) -> void:
	if is_dashing:
		return

	if input_dir.x != 0.0:
		sprite.flip_h = input_dir.x < 0.0

	var anim := ""
	if not is_on_floor():
		anim = "air"
	elif input_dir.x != 0.0:
		anim = "walk"
	else:
		anim = "idle"

	if anim == "walk":
		sprite.speed_scale = clampf(absf(velocity.x) / WALK_SPEED, 0.8, 2.0)
	else:
		sprite.speed_scale = 1.0

	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)
