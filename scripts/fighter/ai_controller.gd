class_name AIController
extends FighterController
## State Machine AI sederhana untuk duel 1v1: Approach, Guard, Windup, Swing, Recover.

enum State { APPROACH, GUARD, WINDUP, SWING, RECOVER }

@export var fighter_path: NodePath
@export var preferred_distance: float = 1.65
@export var swing_interval: float = 1.4

var _fighter: Node3D
var _opponent: Node3D
var _state: State = State.APPROACH
var _state_timer: float = 0.0
var _target_aim: Vector2 = Vector2(0.35, 0.2)
var _swing_start: Vector2 = Vector2.ZERO
var _swing_end: Vector2 = Vector2.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if not fighter_path.is_empty():
		_fighter = get_node_or_null(fighter_path) as Node3D


func set_fighter_and_opponent(fighter: Node3D, opponent: Node3D) -> void:
	_fighter = fighter
	_opponent = opponent


func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(_fighter) or not is_instance_valid(_opponent):
		move_input = Vector2.ZERO
		aim_velocity = Vector2.ZERO
		is_thrusting = false
		is_half_sword = false
		return

	_state_timer -= delta
	var prev_aim := hand_aim
	var dist := _fighter.global_position.distance_to(_opponent.global_position)

	match _state:
		State.APPROACH:
			is_thrusting = false
			is_half_sword = false
			move_input = Vector2(_rng.randf_range(-0.15, 0.15), 1.0 if dist > preferred_distance else 0.0)
			_target_aim = Vector2(0.32, 0.18)
			if dist <= preferred_distance + 0.25:
				_enter_state(State.GUARD, _rng.randf_range(0.5, swing_interval))

		State.GUARD:
			is_thrusting = false
			is_half_sword = false
			var strafe := sin(Time.get_ticks_msec() * 0.002) * 0.45
			var forward := 0.55 if dist > preferred_distance + 0.15 else (-0.45 if dist < preferred_distance - 0.35 else 0.0)
			move_input = Vector2(strafe, forward)
			if _state_timer <= 0.0:
				if dist > preferred_distance + 0.7:
					_enter_state(State.APPROACH, 1.0)
				else:
					_pick_attack()

		State.WINDUP:
			move_input = Vector2(0.0, 0.2)
			is_thrusting = false
			is_half_sword = _rng.randf() < 0.25
			_target_aim = _swing_start
			if _state_timer <= 0.0:
				_enter_state(State.SWING, 0.34)

		State.SWING:
			move_input = Vector2(0.0, 0.75)
			var progress := 1.0 - clampf(_state_timer / 0.34, 0.0, 1.0)
			_target_aim = _swing_start.lerp(_swing_end, progress)
			if _state_timer <= 0.0:
				is_thrusting = false
				is_half_sword = false
				_enter_state(State.RECOVER, 0.55)

		State.RECOVER:
			move_input = Vector2(0.0, -0.4)
			is_thrusting = false
			is_half_sword = false
			_target_aim = Vector2(0.28, 0.15)
			if _state_timer <= 0.0:
				_enter_state(State.GUARD, _rng.randf_range(0.45, 1.1))

	var speed := 16.0 if _state == State.SWING else 7.0
	hand_aim = hand_aim.lerp(_target_aim, clampf(speed * delta, 0.0, 1.0))
	aim_velocity = (hand_aim - prev_aim) / maxf(delta, 0.001)


func _enter_state(next_state: State, duration: float) -> void:
	_state = next_state
	_state_timer = duration


func _pick_attack() -> void:
	var roll := _rng.randf()
	if roll < 0.38:
		# Tebasan kanan ke kiri
		_swing_start = Vector2(0.85, 0.45)
		_swing_end = Vector2(-0.75, -0.15)
		is_thrusting = false
	elif roll < 0.76:
		# Tebasan kiri ke kanan
		_swing_start = Vector2(-0.75, 0.4)
		_swing_end = Vector2(0.85, -0.1)
		is_thrusting = false
	else:
		# Tusukan lurus (thrust)
		_swing_start = Vector2(0.18, -0.15)
		_swing_end = Vector2(0.05, 0.15)
		is_thrusting = true
	_enter_state(State.WINDUP, 0.35)
