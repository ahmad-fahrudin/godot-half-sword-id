class_name WeaponPhysics
extends RigidBody3D
## Senjata fisik dengan deteksi zona, flesh bite drag, damage kinetik, dan CCD.

signal hit_landed(target_node: Node, zone_name: String, damage: float, world_pos: Vector3, impulse: Vector3, swing_dir: Vector3)
signal weapon_parried(world_pos: Vector3, impulse_strength: float)
signal whoosh_triggered(world_pos: Vector3, tip_speed: float)
signal blade_lodged(target_node: Node, world_pos: Vector3)
signal blade_pulled(world_pos: Vector3)

enum HitZone { GUARD = 0, BLADE = 1, TIP = 2 }

@export var owner_fighter_path: NodePath
@export var min_impact_speed: float = 2.4
@export var bite_speed_threshold: float = 4.2
@export var lodge_speed_threshold: float = 5.6
@export var lodge_duration_sec: float = 0.34
@export var slash_damage_mult: float = 3.3
@export var thrust_damage_mult: float = 4.2
@export var blunt_damage_mult: float = 1.5
@export var hit_cooldown_sec: float = 0.18

var owner_fighter: Node
var _cooldowns: Dictionary = {}
var _pending_hits: Array[Dictionary] = []
var _pending_parries: Array[Dictionary] = []
var _pending_lodge: Dictionary = {}

var _bite_timer: float = 0.0
var _bitten_limb: RigidBody3D
var _lodge_timer: float = 0.0
var _lodged_limb: RigidBody3D
var _lodge_joint: Generic6DOFJoint3D
var _whoosh_cooldown: float = 0.0


func _ready() -> void:
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.25, 0.0)

	if not owner_fighter_path.is_empty():
		owner_fighter = get_node_or_null(owner_fighter_path)


func configure_layers(is_player: bool) -> void:
	collision_layer = PhysicsLayers.get_weapon_layer(is_player)
	collision_mask = PhysicsLayers.get_weapon_mask(is_player)


func _exit_tree() -> void:
	release_lodge()


func release_lodge() -> void:
	if is_instance_valid(_lodge_joint):
		_lodge_joint.node_a = NodePath()
		_lodge_joint.node_b = NodePath()
		_lodge_joint.queue_free()
	_lodge_joint = null
	if is_instance_valid(_lodged_limb):
		blade_pulled.emit(global_position)
	_lodged_limb = null
	_lodge_timer = 0.0


func _create_lodge_joint(target_limb: RigidBody3D, world_pos: Vector3) -> void:
	release_lodge()
	var root_parent := get_parent()
	if not root_parent:
		return
	var j := Generic6DOFJoint3D.new()
	j.name = "BladeLodgeJoint"
	root_parent.add_child(j)
	j.global_position = world_pos
	j.node_a = get_path()
	j.node_b = target_limb.get_path()
	for axis_fn in ["set_flag_x", "set_flag_y", "set_flag_z"]:
		j.call(axis_fn, Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
		j.call(axis_fn, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	for param in [
		[Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, -0.025],
		[Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.025],
		[Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-10.0)],
		[Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(10.0)],
	]:
		j.set_param_x(param[0], param[1])
		j.set_param_y(param[0], param[1])
		j.set_param_z(param[0], param[1])
	_lodge_joint = j
	_lodged_limb = target_limb
	_lodge_timer = lodge_duration_sec
	blade_lodged.emit(target_limb, world_pos)


func _physics_process(delta: float) -> void:
	for id in _cooldowns.keys():
		_cooldowns[id] -= delta
		if _cooldowns[id] <= 0.0:
			_cooldowns.erase(id)

	if _whoosh_cooldown > 0.0:
		_whoosh_cooldown -= delta
	else:
		var tip_pos := global_transform * Vector3(0.0, 0.95, 0.0)
		var tip_vel := linear_velocity + angular_velocity.cross(tip_pos - global_position)
		var tip_speed := tip_vel.length()
		if tip_speed >= 7.5:
			_whoosh_cooldown = 0.28
			whoosh_triggered.emit(tip_pos, tip_speed)

	if _lodge_timer > 0.0:
		_lodge_timer -= delta
		var should_release := _lodge_timer <= 0.0 or not is_instance_valid(_lodged_limb)
		if not should_release and _lodged_limb is FighterLimb and (_lodged_limb as FighterLimb).is_severed:
			should_release = true
		if not should_release and (linear_velocity - _lodged_limb.linear_velocity).length() > 4.8:
			should_release = true
		if should_release:
			release_lodge()

	if _bite_timer > 0.0:
		_bite_timer -= delta
		if is_instance_valid(_bitten_limb):
			# Seret sedikit limb yang tergigit bilah agar terasa menancap/menarik daging.
			var drag := (linear_velocity - _bitten_limb.linear_velocity) * 20.0
			_bitten_limb.apply_central_force(drag.limit_length(220.0))
		else:
			_bite_timer = 0.0

	for parry in _pending_parries:
		weapon_parried.emit(parry["pos"], parry["strength"])
		HitEffects.spawn_burst(get_tree().current_scene, parry["pos"], true, Vector3.UP, 1.25)
	_pending_parries.clear()

	for hit in _pending_hits:
		var swing_dir: Vector3 = hit["swing_dir"]
		var dmg: float = hit["damage"]
		hit_landed.emit(hit["target"], hit["zone"], dmg, hit["pos"], hit["impulse"], swing_dir)
		HitEffects.spawn_burst(
			get_tree().current_scene,
			hit["pos"],
			false,
			swing_dir,
			clampf(dmg / 18.0, 0.85, 2.3)
		)
	_pending_hits.clear()

	if not _pending_lodge.is_empty():
		var lodge_target := _pending_lodge["target"] as RigidBody3D
		var lodge_pos := _pending_lodge["pos"] as Vector3
		_pending_lodge.clear()
		if is_instance_valid(lodge_target):
			_create_lodge_joint(lodge_target, lodge_pos)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _bite_timer > 0.0:
		# Redam kecepatan bilah sesaat ketika sedang menggigit daging.
		state.linear_velocity *= 0.88
		state.angular_velocity *= 0.86

	var count := state.get_contact_count()
	if count == 0:
		return

	var blade_dir := global_transform.basis.y.normalized()
	var edge_axis := global_transform.basis.x.normalized()

	for i in range(count):
		var collider := state.get_contact_collider_object(i)
		if collider == null:
			continue

		var shape_idx := state.get_contact_local_shape(i)
		var zone_y := _get_zone_lever_y(shape_idx)
		var contact_world := global_transform * Vector3(0.0, zone_y, 0.0)
		var r := contact_world - global_position
		var weapon_point_vel := state.linear_velocity + state.angular_velocity.cross(r)

		var target_vel := Vector3.ZERO
		if collider is RigidBody3D:
			target_vel = (collider as RigidBody3D).linear_velocity
		elif collider is PhysicalBone3D:
			target_vel = (collider as PhysicalBone3D).linear_velocity

		var rel_vel := weapon_point_vel - target_vel
		var speed := rel_vel.length()
		if speed < min_impact_speed:
			continue

		var obj_id := collider.get_instance_id()
		if _cooldowns.has(obj_id):
			continue

		if collider is WeaponPhysics:
			_cooldowns[obj_id] = 0.14
			_pending_parries.append({
				"pos": contact_world,
				"strength": state.get_contact_impulse(i).length()
			})
			continue

		if not collider.is_in_group("fighter_limb"):
			continue
		if is_instance_valid(owner_fighter) and owner_fighter.is_ancestor_of(collider):
			continue

		_cooldowns[obj_id] = hit_cooldown_sec
		var vel_dir := rel_vel.normalized()
		var zone_result := _evaluate_zone_damage(shape_idx, speed, vel_dir, blade_dir, edge_axis)
		var zone_name := str(zone_result["name"])

		if (zone_name == "Slash" or zone_name == "Thrust") and speed >= bite_speed_threshold:
			if collider is RigidBody3D:
				_bite_timer = 0.14
				_bitten_limb = collider as RigidBody3D
				var should_lodge: bool = (zone_name == "Thrust" and speed >= lodge_speed_threshold) or (zone_name == "Slash" and speed >= lodge_speed_threshold * 1.25)
				if should_lodge and not is_instance_valid(_lodged_limb):
					_pending_lodge = {"target": collider, "pos": contact_world}

		_pending_hits.append({
			"target": collider,
			"zone": zone_result["name"],
			"damage": zone_result["damage"],
			"pos": contact_world,
			"impulse": rel_vel * mass,
			"swing_dir": vel_dir
		})


func _get_zone_lever_y(shape_idx: int) -> float:
	match shape_idx:
		HitZone.GUARD:
			return 0.05
		HitZone.BLADE:
			return 0.56
		HitZone.TIP:
			return 0.98
		_:
			return 0.5


func _evaluate_zone_damage(
	shape_idx: int,
	speed: float,
	vel_dir: Vector3,
	blade_dir: Vector3,
	edge_axis: Vector3
) -> Dictionary:
	# Energi benturan non-linear: tebasan cepat jauh lebih mematikan daripada sentuhan pelan.
	var energy_factor := speed * (0.65 + clampf(speed * 0.11, 0.0, 1.45))

	match shape_idx:
		HitZone.TIP:
			var thrust_align := maxf(vel_dir.dot(blade_dir), 0.3)
			return {
				"name": "Thrust",
				"damage": energy_factor * thrust_damage_mult * thrust_align
			}
		HitZone.BLADE:
			var edge_align := absf(vel_dir.dot(edge_axis))
			if edge_align >= 0.42:
				return {
					"name": "Slash",
					"damage": energy_factor * slash_damage_mult * edge_align
				}
			return {
				"name": "Flat",
				"damage": speed * blunt_damage_mult
			}
		_:
			return {
				"name": "Blunt",
				"damage": speed * blunt_damage_mult
			}
