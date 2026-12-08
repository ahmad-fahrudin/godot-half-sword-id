class_name PlayerController
extends FighterController
## Input pemain: WASD untuk gerak kaki, gerakan mouse langsung mengarahkan tangan & bilah senjata.

@export var mouse_sensitivity: float = 0.0042
@export var velocity_smoothing: float = 14.0

var _mouse_captured: bool = true
var _raw_delta: Vector2 = Vector2.ZERO


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_mouse_captured = not _mouse_captured
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _mouse_captured else Input.MOUSE_MODE_VISIBLE
		return

	if event is InputEventMouseButton and event.pressed and not _mouse_captured:
		_mouse_captured = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if event is InputEventMouseMotion and _mouse_captured:
		var motion := event as InputEventMouseMotion
		_raw_delta += motion.relative
		hand_aim.x = clampf(hand_aim.x + motion.relative.x * mouse_sensitivity, -1.0, 1.0)
		hand_aim.y = clampf(hand_aim.y - motion.relative.y * mouse_sensitivity, -1.0, 1.0)


func _physics_process(delta: float) -> void:
	if not enabled:
		move_input = Vector2.ZERO
		aim_velocity = Vector2.ZERO
		is_thrusting = false
		is_half_sword = false
		return

	move_input = Input.get_vector("move_left", "move_right", "move_backward", "move_forward")
	is_thrusting = Input.is_action_pressed("thrust_mode")
	is_half_sword = Input.is_action_pressed("half_sword")

	var instant_vel := Vector2(_raw_delta.x, -_raw_delta.y) * mouse_sensitivity / maxf(delta, 0.001)
	aim_velocity = aim_velocity.lerp(instant_vel, clampf(velocity_smoothing * delta, 0.0, 1.0))
	_raw_delta = Vector2.ZERO
