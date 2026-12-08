class_name HybridFighter
extends CharacterBody3D
## Karakter hybrid: kaki CharacterBody3D + active ragdoll PD-controller + trauma, knockdown, & dismemberment.

signal health_changed(new_hp: float, max_hp: float)
signal fighter_ko(fighter: HybridFighter, cause: String)
signal hit_feedback(zone_name: String, limb_name: String, damage: float, world_pos: Vector3, swing_dir: Vector3, is_heavy: bool)
signal limb_severed(fighter: HybridFighter, limb_name: String, world_pos: Vector3, swing_dir: Vector3)
signal status_changed(status_text: String)
signal blood_dripped(world_pos: Vector3, radius: float)

@export var is_player: bool = true
@export var max_hp: float = 100.0
@export var move_speed: float = 3.2
@export var turn_speed: float = 9.0
@export var body_tint: Color = Color(0.24, 0.48, 0.85, 1.0)
@export var use_custom_visuals: bool = false
@export var enable_dismemberment: bool = true
@export var enable_knockdown: bool = true

@export_group("PD Tuning")
@export var torso_pos_kp: float = 3200.0
@export var torso_pos_kd: float = 175.0
@export var torso_rot_kp: float = 420.0
@export var torso_rot_kd: float = 34.0
@export var hand_pull_kp: float = 520.0
@export var hand_pull_kd: float = 32.0
@export var weapon_rot_kp: float = 105.0
@export var weapon_rot_kd: float = 8.5

@onready var _hip_anchor: Marker3D = $HipAnchor
@onready var _ragdoll_root: Node3D = $RagdollRoot
@onready var _torso: FighterLimb = $RagdollRoot/Torso
@onready var _head: FighterLimb = $RagdollRoot/Head
@onready var _r_upper_arm: FighterLimb = $RagdollRoot/RightUpperArm
@onready var _r_forearm: FighterLimb = $RagdollRoot/RightForearm
@onready var _l_upper_arm: FighterLimb = $RagdollRoot/LeftUpperArm
@onready var _l_forearm: FighterLimb = $RagdollRoot/LeftForearm
@onready var _l_leg: FighterLimb = $RagdollRoot/LeftLeg
@onready var _r_leg: FighterLimb = $RagdollRoot/RightLeg
@onready var _l_knee: Node3D = $RagdollRoot/LeftLeg.get_node_or_null("KneePivot")
@onready var _r_knee: Node3D = $RagdollRoot/RightLeg.get_node_or_null("KneePivot")
@onready var _weapon: WeaponPhysics = $RagdollRoot/Longsword
@onready var _weapon_joint: Generic6DOFJoint3D = $RagdollRoot/WeaponGripJoint

var controller: FighterController
var opponent: Node3D
var hp: float = 100.0
var is_ko: bool = false

var _stride_phase: float = 0.0
var _stride_amp: float = 0.0
var _stride_dir: float = 1.0
var _pelvis_bob: float = 0.0
var _move_lean_local: Vector2 = Vector2.ZERO
var _balance_loss_timer: float = 0.0
var _half_sword_joint: Generic6DOFJoint3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _limbs: Array[FighterLimb] = []
var _shock_timer: float = 0.0
var _knockdown_timer: float = 0.0
var _weapon_dropped: bool = false
var _drip_accum: float = 0.0
var _last_status: String = ""


func _ready() -> void:
	hp = max_hp
	_ragdoll_root.top_level = true
	_ragdoll_root.global_transform = global_transform

	_setup_collision_layers()
	_setup_joints()
	_setup_limbs_and_visuals()
	_bind_controller()


func set_opponent(target: Node3D) -> void:
	opponent = target
	if controller is AIController:
		(controller as AIController).set_fighter_and_opponent(self, target)


func get_weapon() -> WeaponPhysics:
	return _weapon


func apply_limb_damage(
	limb: FighterLimb,
	zone_name: String,
	damage: float,
	world_pos: Vector3,
	impulse: Vector3,
	swing_dir: Vector3,
	should_sever: bool
) -> void:
	var sever_now := enable_dismemberment and should_sever and not limb.is_severed
	var is_heavy := sever_now or damage >= 22.0 or limb == _head

	if not is_ko:
		hp = maxf(hp - damage, 0.0)
		health_changed.emit(hp, max_hp)
		hit_feedback.emit(zone_name, limb.limb_name, damage, world_pos, swing_dir, is_heavy)

		if limb == _head:
			_shock_timer = maxf(_shock_timer, clampf(damage * 0.035, 0.35, 1.3))
		elif damage >= 16.0:
			_shock_timer = maxf(_shock_timer, 0.38)

		if enable_knockdown and _knockdown_timer <= 0.0 and (
			(limb == _head and damage >= 22.0)
			or ((limb == _l_leg or limb == _r_leg) and damage >= 18.0)
			or damage >= 34.0
		):
			_enter_knockdown(1.25)

	if sever_now:
		limb.sever(impulse)
		limb_severed.emit(self, limb.limb_name, world_pos, swing_dir)

		if limb == _r_forearm or limb == _r_upper_arm:
			_drop_weapon()
		if limb == _head and not is_ko:
			_trigger_ko("DECAPITATION")
		elif (limb == _l_leg or limb == _r_leg) and not is_ko:
			_trigger_ko("KEHILANGAN KAKI")

	if not is_ko and not _weapon_dropped and (_r_forearm.limb_hp <= 8.0 or _r_upper_arm.limb_hp <= 8.0):
		_drop_weapon()

	if not is_ko and hp <= 0.0:
		_trigger_ko("KO")


func _setup_collision_layers() -> void:
	collision_layer = PhysicsLayers.get_capsule_layer(is_player)
	collision_mask = PhysicsLayers.get_capsule_mask(is_player)

	var limb_layer := PhysicsLayers.get_ragdoll_layer(is_player)
	var limb_mask := PhysicsLayers.get_ragdoll_mask(is_player)

	_limbs.clear()
	for child in _ragdoll_root.get_children():
		if child is FighterLimb:
			var limb := child as FighterLimb
			limb.collision_layer = limb_layer
			limb.collision_mask = limb_mask
			limb.owner_fighter = self
			if limb != _l_leg and limb != _r_leg:
				limb.gravity_scale = 0.0
			_limbs.append(limb)

	_weapon.owner_fighter = self
	_weapon.configure_layers(is_player)
	_weapon.hit_landed.connect(_on_weapon_hit_landed)


func _setup_joints() -> void:
	_configure_joint($RagdollRoot/NeckJoint, Vector3(-30, -45, -25), Vector3(35, 45, 25))
	_configure_joint($RagdollRoot/RightShoulderJoint, Vector3(-110, -75, -75), Vector3(110, 75, 110))
	_configure_joint($RagdollRoot/RightElbowJoint, Vector3(-125, -20, -20), Vector3(10, 20, 20))
	_configure_joint($RagdollRoot/LeftShoulderJoint, Vector3(-110, -75, -110), Vector3(110, 75, 75))
	_configure_joint($RagdollRoot/LeftElbowJoint, Vector3(-125, -20, -20), Vector3(10, 20, 20))
	_configure_joint($RagdollRoot/LeftHipJoint, Vector3(-85, -30, -35), Vector3(70, 30, 35))
	_configure_joint($RagdollRoot/RightHipJoint, Vector3(-85, -30, -35), Vector3(70, 30, 35))
	_configure_joint(_weapon_joint, Vector3(-45, -35, -35), Vector3(45, 35, 35))


func _configure_joint(joint: Generic6DOFJoint3D, min_deg: Vector3, max_deg: Vector3) -> void:
	if not joint:
		return
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(min_deg.x))
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(max_deg.x))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(min_deg.y))
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(max_deg.y))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(min_deg.z))
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(max_deg.z))


func _setup_limbs_and_visuals() -> void:
	var armor_mat := StandardMaterial3D.new()
	armor_mat.albedo_color = body_tint
	armor_mat.roughness = 0.55

	for limb in _limbs:
		if use_custom_visuals:
			limb.prepare_textured_materials()
		else:
			limb.apply_unique_armor_material(armor_mat)

	_l_leg.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	_r_leg.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	_l_leg.freeze = true
	_r_leg.freeze = true


func _bind_controller() -> void:
	var existing := get_node_or_null("Controller")
	if existing:
		existing.queue_free()

	if is_player:
		var pc := PlayerController.new()
		pc.name = "Controller"
		add_child(pc)
		controller = pc
	else:
		var ac := AIController.new()
		ac.name = "Controller"
		add_child(ac)
		ac.set_fighter_and_opponent(self, opponent)
		controller = ac


func _physics_process(delta: float) -> void:
	_process_bleeding(delta)
	_emit_status_if_changed()

	if is_ko:
		return

	if _shock_timer > 0.0:
		_shock_timer = maxf(_shock_timer - delta, 0.0)

	if _knockdown_timer > 0.0:
		_knockdown_timer -= delta
		if _knockdown_timer <= 0.0:
			_recover_from_knockdown()
		return

	_update_locomotion(delta)
	_update_kinematic_legs(delta)
	_update_active_ragdoll()
	_check_balance_stumble(delta)


func _process_bleeding(delta: float) -> void:
	var total_bleed := 0.0
	for limb in _limbs:
		total_bleed += limb.bleed_rate

	if total_bleed <= 0.0:
		return

	_drip_accum += total_bleed * delta
	if _drip_accum >= 1.25:
		_drip_accum = 0.0
		blood_dripped.emit(_torso.global_position, clampf(0.18 + total_bleed * 0.025, 0.2, 0.5))

	if not is_ko:
		hp = maxf(hp - total_bleed * delta, 0.0)
		health_changed.emit(hp, max_hp)
		if hp <= 0.0:
			_trigger_ko("KEHABISAN DARAH")


func _emit_status_if_changed() -> void:
	var tags: Array[String] = []
	if is_ko:
		tags.append("KO")
	else:
		if _knockdown_timer > 0.0:
			tags.append("ROBOH")
		elif _shock_timer > 0.0:
			tags.append("TERGUNCANG")
		if _r_forearm.is_severed or _l_forearm.is_severed:
			tags.append("LENGAN PUTUS")
		elif _weapon_dropped:
			tags.append("SENJATA JATUH")
		var bleed := 0.0
		for limb in _limbs:
			bleed += limb.bleed_rate
		if bleed >= 1.5:
			tags.append("PENDARAHAN")

	var next_status := " • ".join(tags)
	if next_status != _last_status:
		_last_status = next_status
		status_changed.emit(next_status)


func _update_locomotion(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input_vec := controller.move_input if controller else Vector2.ZERO
	var move_mult := 0.55 if _shock_timer > 0.0 else 1.0
	var forward_dir := -global_transform.basis.z
	var right_dir := global_transform.basis.x
	var move_dir := right_dir * input_vec.x + forward_dir * input_vec.y
	if move_dir.length_squared() > 1.0:
		move_dir = move_dir.normalized()

	var target_vx := move_dir.x * move_speed * move_mult
	var target_vz := move_dir.z * move_speed * move_mult
	var accel_rate := 12.0 if move_dir.length_squared() > 0.01 else 14.0
	velocity.x = lerpf(velocity.x, target_vx, clampf(delta * accel_rate, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target_vz, clampf(delta * accel_rate, 0.0, 1.0))
	move_and_slide()

	if is_instance_valid(opponent):
		var to_opp := opponent.global_position - global_position
		to_opp.y = 0.0
		if to_opp.length_squared() > 0.001:
			var target_yaw := atan2(-to_opp.x, -to_opp.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))


func _update_kinematic_legs(delta: float) -> void:
	var world_vel := Vector3(velocity.x, 0.0, velocity.z)
	var horiz_speed := world_vel.length()
	var local_vel := global_transform.basis.inverse() * world_vel
	var fwd_speed := -local_vel.z
	var right_speed := local_vel.x

	var speed_norm := clampf(horiz_speed / maxf(move_speed, 0.01), 0.0, 1.0)
	var target_amp := speed_norm if horiz_speed > 0.08 else 0.0
	_stride_amp = lerpf(_stride_amp, target_amp, clampf(delta * 10.0, 0.0, 1.0))

	if horiz_speed > 0.08:
		var dir_sign := -1.0 if fwd_speed < -0.25 else 1.0
		_stride_dir = lerpf(_stride_dir, dir_sign, clampf(delta * 10.0, 0.0, 1.0))
		_stride_phase = fposmod(_stride_phase + delta * horiz_speed * 2.85 * dir_sign, TAU)

	var vel_local_norm := Vector2(right_speed, fwd_speed) / maxf(move_speed, 0.01)
	_move_lean_local = _move_lean_local.lerp(vel_local_norm, clampf(delta * 8.0, 0.0, 1.0))
	_pelvis_bob = -0.024 * _stride_amp * (0.5 + 0.5 * cos(2.0 * _stride_phase))

	var fwd_ratio := clampf(fwd_speed / maxf(horiz_speed, 0.01), -1.0, 1.0) if horiz_speed > 0.08 else 0.0
	var right_ratio := clampf(right_speed / maxf(horiz_speed, 0.01), -1.0, 1.0) if horiz_speed > 0.08 else 0.0

	if not _l_leg.is_severed:
		_apply_human_leg_pose(_l_leg, _l_knee, -0.13, _stride_phase, _stride_amp, fwd_ratio, right_ratio, true)
	elif _l_knee:
		_l_knee.rotation = _l_knee.rotation.lerp(Vector3.ZERO, clampf(delta * 14.0, 0.0, 1.0))

	if not _r_leg.is_severed:
		_apply_human_leg_pose(_r_leg, _r_knee, 0.13, fposmod(_stride_phase + PI, TAU), _stride_amp, fwd_ratio, right_ratio, false)
	elif _r_knee:
		_r_knee.rotation = _r_knee.rotation.lerp(Vector3.ZERO, clampf(delta * 14.0, 0.0, 1.0))


func _apply_human_leg_pose(
	leg: FighterLimb,
	knee: Node3D,
	side_x: float,
	phase: float,
	amp: float,
	fwd_ratio: float,
	right_ratio: float,
	is_lead: bool
) -> void:
	# Stance kuda-kuda ringan saat diam agar tidak kaku seperti manekin.
	var idle_pitch := 0.065 if is_lead else -0.065
	var idle_knee := 0.16

	var sagittal := clampf(absf(fwd_ratio) + 0.35 * absf(right_ratio), 0.35, 1.0)
	var swing_pitch := sin(phase) * 0.38 * amp * sagittal
	var hip_pitch := lerpf(idle_pitch, swing_pitch, amp)
	var hip_roll := sin(phase) * 0.14 * amp * right_ratio

	# Tekukan lutut alami: terangkat saat kaki mengayun maju, hampir lurus saat menapak.
	var swing_lift := maxf(0.0, cos(phase - 0.35 * _stride_dir))
	var walk_knee := 0.12 + 0.56 * swing_lift
	var knee_bend := lerpf(idle_knee, walk_knee, amp)

	# Pivot tepat di sendi pinggul (y = 0.96 + bob) supaya pinggul tidak tertarik/lepas dari torso.
	var hip_world := global_transform * Vector3(side_x, 0.96 + _pelvis_bob, 0.0)
	var leg_basis := global_transform.basis * Basis(Vector3.RIGHT, hip_pitch) * Basis(Vector3.FORWARD, hip_roll)
	var leg_pos := hip_world + leg_basis * Vector3(0.0, -0.48, 0.0)
	leg.global_transform = Transform3D(leg_basis, leg_pos)

	if knee:
		knee.rotation = Vector3(-knee_bend, 0.0, 0.0)


func _update_active_ragdoll() -> void:
	var aim := controller.hand_aim if controller else Vector2(0.25, 0.1)
	var aim_vel := controller.aim_velocity if controller else Vector2.ZERO
	var thrusting := controller.is_thrusting if controller else false
	var half_sword := controller.is_half_sword if controller else false

	var pain_scale := 0.35 if _shock_timer > 0.0 else 1.0
	var r_arm_scale := 0.0 if _r_forearm.is_severed or _r_upper_arm.is_severed else (0.35 if _r_forearm.is_crippled or _r_upper_arm.is_crippled else 1.0)
	var l_arm_scale := 0.0 if _l_forearm.is_severed or _l_upper_arm.is_severed else (0.35 if _l_forearm.is_crippled or _l_upper_arm.is_crippled else 1.0)

	# 1. Torso mengikuti HipAnchor & orientasi tegak (termasuk bob langkah & counter-twist alami).
	var torso_target_pos := _hip_anchor.global_position + Vector3(0.0, 0.08 + _pelvis_bob, 0.0)
	_torso.apply_central_force(PDController.compute_linear_force(
		_torso.global_position,
		torso_target_pos,
		_torso.linear_velocity,
		torso_pos_kp * pain_scale,
		torso_pos_kd,
		1600.0
	))

	var walk_twist := -sin(_stride_phase) * 0.08 * _stride_amp
	var lean_yaw := -aim.x * 0.28 + walk_twist
	var base_stance_pitch := -0.065
	var lean_pitch := (base_stance_pitch - 0.10 if thrusting else (base_stance_pitch - aim.y * 0.10)) - _move_lean_local.y * 0.08
	var lean_roll := -_move_lean_local.x * 0.07
	var torso_target_basis := global_transform.basis * Basis.from_euler(Vector3(lean_pitch, lean_yaw, lean_roll))
	_torso.apply_torque(PDController.compute_angular_torque(
		_torso.global_transform.basis,
		torso_target_basis,
		_torso.angular_velocity,
		torso_rot_kp * pain_scale,
		torso_rot_kd,
		420.0
	))

	# 2. Kepala tetap tegak menatap lawan selama belum terputus.
	if not _head.is_severed:
		_head.apply_torque(PDController.compute_angular_torque(
			_head.global_transform.basis,
			global_transform.basis,
			_head.angular_velocity,
			70.0 * pain_scale,
			8.0,
			120.0
		))

	# 3. Tarik tangan kanan menuju titik target mouse/AI.
	if r_arm_scale > 0.0:
		var reach_z := -0.96 if thrusting else (-0.64 if half_sword else -0.58)
		var hand_local := Vector3(aim.x * 0.56 + 0.14, 1.28 + aim.y * 0.48, reach_z)
		var hand_target_world := global_transform * hand_local
		var hand_world := _r_forearm.global_transform * Vector3(0.0, -0.16, 0.0)
		var hand_vel := _r_forearm.linear_velocity + _r_forearm.angular_velocity.cross(hand_world - _r_forearm.global_position)

		var pull_kp := hand_pull_kp * (1.35 if half_sword else 1.0) * pain_scale * r_arm_scale
		var pull_force := PDController.compute_linear_force(
			hand_world,
			hand_target_world,
			hand_vel,
			pull_kp,
			hand_pull_kd,
			520.0
		)
		_r_forearm.apply_force(pull_force, hand_world - _r_forearm.global_position)

		_r_upper_arm.apply_torque(PDController.compute_angular_torque(
			_r_upper_arm.global_transform.basis,
			global_transform.basis * Basis.from_euler(Vector3(-0.35, -aim.x * 0.3, 0.15)),
			_r_upper_arm.angular_velocity,
			32.0 * pain_scale * r_arm_scale,
			5.0,
			60.0
		))

	# 4. Orientasi bilah pedang selama belum terjatuh.
	if not _weapon_dropped:
		var weapon_target_basis := _compute_weapon_target_basis(aim, aim_vel, thrusting, half_sword)
		var w_kp := weapon_rot_kp * (1.55 if half_sword else 1.0) * pain_scale * maxf(r_arm_scale, 0.25)
		var w_kd := weapon_rot_kd * (1.3 if half_sword else 1.0)
		_weapon.apply_torque(PDController.compute_angular_torque(
			_weapon.global_transform.basis,
			weapon_target_basis,
			_weapon.angular_velocity,
			w_kp,
			w_kd,
			160.0
		))

	# 5. Tangan kiri: stance pasif atau half-sword.
	if l_arm_scale > 0.0:
		var l_hand_world := _l_forearm.global_transform * Vector3(0.0, -0.16, 0.0)
		var l_hand_vel := _l_forearm.linear_velocity + _l_forearm.angular_velocity.cross(l_hand_world - _l_forearm.global_position)
		var l_target_world := global_transform * Vector3(
			-0.34,
			1.22 + sin(_stride_phase) * 0.04 * _stride_amp,
			-0.38 - sin(_stride_phase) * 0.06 * _stride_amp
		)
		var l_kp := 220.0 * pain_scale * l_arm_scale
		if half_sword and not _weapon_dropped:
			l_target_world = _weapon.global_transform * Vector3(0.0, 0.44, 0.0)
			l_kp = 580.0 * pain_scale * l_arm_scale
		_update_half_sword_joint(half_sword, l_hand_world, l_target_world, l_arm_scale)

		_l_forearm.apply_force(PDController.compute_linear_force(
			l_hand_world,
			l_target_world,
			l_hand_vel,
			l_kp,
			26.0,
			420.0
		), l_hand_world - _l_forearm.global_position)

		_l_upper_arm.apply_torque(PDController.compute_angular_torque(
			_l_upper_arm.global_transform.basis,
			global_transform.basis * Basis.from_euler(Vector3(-0.35, 0.25, -0.15)),
			_l_upper_arm.angular_velocity,
			28.0 * pain_scale * l_arm_scale,
			5.0,
			55.0
		))
	else:
		_release_half_sword_joint()


func _update_half_sword_joint(wants_grip: bool, l_hand_world: Vector3, blade_grip_world: Vector3, l_arm_scale: float) -> void:
	if not wants_grip or _weapon_dropped or is_ko or _knockdown_timer > 0.0 or l_arm_scale <= 0.4:
		_release_half_sword_joint()
		return
	if is_instance_valid(_half_sword_joint):
		return
	if l_hand_world.distance_to(blade_grip_world) <= 0.16:
		var j := Generic6DOFJoint3D.new()
		j.name = "HalfSwordGripJoint"
		_ragdoll_root.add_child(j)
		j.global_position = blade_grip_world
		j.node_a = _l_forearm.get_path()
		j.node_b = _weapon.get_path()
		for axis_fn in ["set_flag_x", "set_flag_y", "set_flag_z"]:
			j.call(axis_fn, Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
			j.call(axis_fn, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
		for param in [
			[Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, -0.02],
			[Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.02],
			[Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-16.0)],
			[Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(16.0)],
		]:
			j.set_param_x(param[0], param[1])
			j.set_param_y(param[0], param[1])
			j.set_param_z(param[0], param[1])
		_half_sword_joint = j


func _release_half_sword_joint() -> void:
	if is_instance_valid(_half_sword_joint):
		_half_sword_joint.node_a = NodePath()
		_half_sword_joint.node_b = NodePath()
		_half_sword_joint.queue_free()
	_half_sword_joint = null


func _check_balance_stumble(delta: float) -> void:
	if not enable_knockdown:
		return
	var diff := _torso.global_position - _hip_anchor.global_position
	var horiz_err := Vector2(diff.x, diff.z).length()
	if horiz_err > 0.46:
		_balance_loss_timer += delta
		if _balance_loss_timer >= 0.18:
			_balance_loss_timer = 0.0
			_enter_knockdown(1.1)
	else:
		_balance_loss_timer = maxf(_balance_loss_timer - delta * 2.0, 0.0)


func _compute_weapon_target_basis(aim: Vector2, aim_vel: Vector2, thrusting: bool, half_sword: bool) -> Basis:
	if thrusting:
		return global_transform.basis * Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0))

	var pitch := -0.68 - aim.y * 0.32
	var yaw := -aim.x * 0.55
	var swing_roll := clampf(-aim_vel.x * 0.32 - aim.x * 0.45, -1.25, 1.25)
	if half_sword:
		pitch = -0.95 - aim.y * 0.25
		swing_roll *= 0.65

	return global_transform.basis * Basis.from_euler(Vector3(pitch, yaw, swing_roll))


func _on_weapon_hit_landed(
	target_node: Node,
	zone_name: String,
	damage: float,
	world_pos: Vector3,
	impulse: Vector3,
	swing_dir: Vector3
) -> void:
	if target_node is FighterLimb:
		(target_node as FighterLimb).receive_weapon_hit(zone_name, damage, world_pos, impulse, swing_dir)


func _drop_weapon() -> void:
	if _weapon_dropped:
		return
	_weapon_dropped = true
	_release_half_sword_joint()
	if _weapon:
		_weapon.release_lodge()
	if _weapon_joint:
		_weapon_joint.node_a = NodePath()
		_weapon_joint.node_b = NodePath()


func _enter_knockdown(duration: float) -> void:
	_knockdown_timer = duration
	_release_half_sword_joint()
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_l_leg.freeze = false
	_r_leg.freeze = false
	if _l_knee:
		_l_knee.rotation = Vector3.ZERO
	if _r_knee:
		_r_knee.rotation = Vector3.ZERO
	for limb in _limbs:
		limb.gravity_scale = 1.0


func _recover_from_knockdown() -> void:
	if is_ko or _l_leg.is_severed or _r_leg.is_severed:
		return
	global_position = Vector3(_torso.global_position.x, 0.05, _torso.global_position.z)
	collision_layer = PhysicsLayers.get_capsule_layer(is_player)
	collision_mask = PhysicsLayers.get_capsule_mask(is_player)
	_l_leg.freeze = true
	_r_leg.freeze = true
	for limb in _limbs:
		if limb != _l_leg and limb != _r_leg and not limb.is_severed:
			limb.gravity_scale = 0.0


func _trigger_ko(cause: String) -> void:
	if is_ko:
		return
	is_ko = true
	_knockdown_timer = 0.0
	if controller:
		controller.enabled = false

	_drop_weapon()
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO

	_l_leg.freeze = false
	_r_leg.freeze = false
	if _l_knee:
		_l_knee.rotation = Vector3.ZERO
	if _r_knee:
		_r_knee.rotation = Vector3.ZERO
	for limb in _limbs:
		limb.gravity_scale = 1.0

	fighter_ko.emit(self, cause)
