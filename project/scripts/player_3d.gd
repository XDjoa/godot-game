extends CharacterBody3D

# Run
const SPEED = 1.4
const ACCEL = 30.0
const DECEL = 45.0
const AIR_ACCEL = 22.0
const AIR_DECEL = 22.0

# Jump
const JUMP_HEIGHT = 1.0
const JUMP_TIME_TO_APEX = 0.3
const FALL_GRAVITY_MULT = 1.4
const JUMP_CUT = 0.5
const MAX_FALL_SPEED = 10.0
const COYOTE_TIME = 0.1
const JUMP_BUFFER_TIME = 0.1

const GRAVITY = 2.0 * JUMP_HEIGHT / (JUMP_TIME_TO_APEX * JUMP_TIME_TO_APEX)
const JUMP_VELOCITY = 2.0 * JUMP_HEIGHT / JUMP_TIME_TO_APEX

# Dash
const DASH_SPEED = 6.0
const DASH_TIME = 0.15
const DASH_COOLDOWN = 0.2
const DASH_END_SPEED = 2.5
const DASH_END_UP_MULT = 0.75

@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D

var is_dashing := false
var can_dash := true
var dash_timer := 0.0
var dash_cooldown_timer := 0.0
var dash_direction := Vector2.ZERO
var coyote_timer := 0.0
var jump_buffer_timer := 0.0


func _physics_process(delta: float) -> void:
    var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")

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

    if is_dashing:
        _process_dash(delta)
    else:
        _process_movement(delta)

    move_and_slide()
    _update_animation(input_dir)


func _process_movement(delta: float) -> void:
    # Gravity
    if not is_on_floor():
        var g := GRAVITY if velocity.y > 0.0 else GRAVITY * FALL_GRAVITY_MULT
        velocity.y = maxf(velocity.y - g * delta, -MAX_FALL_SPEED)

    # Jump
    if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
        sprite.play("jump")
        velocity.y = JUMP_VELOCITY
        jump_buffer_timer = 0.0
        coyote_timer = 0.0

    # Variable jump height
    if Input.is_action_just_released("jump") and velocity.y > 0.0:
        velocity.y *= JUMP_CUT

    # Horizontal movement
    var move_x := Input.get_axis("move_left", "move_right")
    var braking := move_x == 0.0 or (velocity.x != 0.0 and signf(move_x) != signf(velocity.x))
    var rate: float
    if is_on_floor():
        rate = DECEL if braking else ACCEL
    else:
        rate = AIR_DECEL if braking else AIR_ACCEL
    velocity.x = move_toward(velocity.x, move_x * SPEED, rate * delta)


func _start_dash(input_dir: Vector2) -> void:
    var dir := Vector2(input_dir.x, -input_dir.y)

    if dir == Vector2.ZERO:
        dir = Vector2(-1.0 if sprite.flip_h else 1.0, 0.0)

    # Snap to 8 directions
    dash_direction = Vector2.from_angle(snappedf(dir.angle(), PI / 4.0))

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

    velocity = Vector3(dash_direction.x, dash_direction.y, 0.0) * DASH_END_SPEED
    if velocity.y > 0.0:
        velocity.y *= DASH_END_UP_MULT


func _update_animation(input_dir: Vector2) -> void:
    if is_dashing:
        return

    if input_dir.x != 0:
        sprite.flip_h = input_dir.x < 0

    if input_dir != Vector2.ZERO:
        if is_on_floor():
            sprite.play("walk")
    else:
        if is_on_floor():
            sprite.play("idle")