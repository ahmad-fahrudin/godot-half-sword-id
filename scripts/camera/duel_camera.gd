class_name DuelCamera
extends Node3D
## Kamera soft lock-on yang mengikuti pemain dan menjaga lawan tetap di dalam frame.

@export var player_path: NodePath
@export var opponent_path: NodePath
@export var follow_speed: float = 8.0
@export var look_speed: float = 10.0
@export var shoulder_offset: Vector3 = Vector3(0.75, 1.65, 0.0)
@export var distance: float = 3.2
@export var target_bias: float = 0.35

@onready var _spring_arm: SpringArm3D = $SpringArm3D
@onready var _camera: Camera3D = $SpringArm3D/Camera3D

var _player: Node3D
var _opponent: Node3D
var _shake_intensity: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	if not player_path.is_empty():
		_player = get_node_or_null(player_path) as Node3D
	if not opponent_path.is_empty():
		_opponent = get_node_or_null(opponent_path) as Node3D
	if _spring_arm:
		_spring_arm.spring_length = distance


func set_targets(player: Node3D, opponent: Node3D) -> void:
	_player = player
	_opponent = opponent


func add_shake(amount: float) -> void:
	_shake_intensity = minf(_shake_intensity + amount, 0.25)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		return

	var player_pos := _player.global_position
	var aim_dir := -_player.global_transform.basis.z

	if is_instance_valid(_opponent):
		var to_opp := _opponent.global_position - player_pos
		to_opp.y = 0.0
		if to_opp.length_squared() > 0.001:
			aim_dir = to_opp.normalized()

	var right_vec := aim_dir.cross(Vector3.UP).normalized()
	var desired_pivot := player_pos + right_vec * shoulder_offset.x + Vector3.UP * shoulder_offset.y
	global_position = global_position.lerp(desired_pivot, clampf(follow_speed * delta, 0.0, 1.0))

	var look_point := player_pos + aim_dir * 2.5 + Vector3.UP * 1.25
	if is_instance_valid(_opponent):
		var opp_focus := _opponent.global_position + Vector3.UP * 1.25
		look_point = look_point.lerp(opp_focus, target_bias)

	var desired_basis := Transform3D(Basis.IDENTITY, global_position).looking_at(look_point, Vector3.UP).basis
	var current_q := global_transform.basis.get_rotation_quaternion()
	var target_q := desired_basis.get_rotation_quaternion()
	global_transform.basis = Basis(current_q.slerp(target_q, clampf(look_speed * delta, 0.0, 1.0)))

	if _camera and _shake_intensity > 0.001:
		_camera.h_offset = _rng.randf_range(-_shake_intensity, _shake_intensity)
		_camera.v_offset = _rng.randf_range(-_shake_intensity, _shake_intensity)
		_shake_intensity = maxf(_shake_intensity - delta * 0.9, 0.0)
	elif _camera:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
