class_name WeaponPhysics
extends RigidBody3D
## Senjata fisik dengan deteksi zona, flesh bite drag, damage kinetik, dan CCD.

signal hit_landed(target_node: Node, zone_name: String, damage: float, world_pos: Vector3, impulse: Vector3, swing_dir: Vector3)
signal weapon_parried(world_pos: Vector3, impulse_strength: float)
signal whoosh_triggered(world_pos: Vector3, tip_speed: float)

enum HitZone { GUARD = 0, BLADE = 1, TIP = 2 }

@export var owner_fighter_path: NodePath
@export var min_impact_speed: float = 2.4
@export var bite_speed_threshold: float = 4.6
@export var slash_damage_mult: float = 2.8
@export var thrust_damage_mult: float = 3.6
@export var blunt_damage_mult: float = 1.4
@export var hit_cooldown_sec: float = 0.20

var owner_fighter: Node
var _cooldowns: Dictionary = {}
var _pending_hits: Array[Dictionary] = []
var _pending_parries: Array[Dictionary] = []

var _bite_timer: float = 0.0
var _bitten_limb: RigidBody3D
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

	if _bite_timer > 0.0:
		_bite_timer -= delta
		if is_instance_valid(_bitten_limb):
			# Seret sedikit limb yang tergigit bilah agar terasa menancap/menarik daging.
			var drag := (linear_velocity - _bitten_limb.linear_velocity) * 16.0
			_bitten_limb.apply_central_force(drag.limit_length(180.0))
		else:
			_bite_timer = 0.0

	for parry in _pending_parries:
		weapon_parried.emit(parry["pos"], parry["strength"])
		HitEffects.spawn_burst(get_tree().current_scene, parry["pos"], true, Vector3.UP, 1.1)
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
			clampf(dmg / 22.0, 0.75, 2.0)
		)
	_pending_hits.clear()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _bite_timer > 0.0:
		# Redam kecepatan bilah sesaat ketika sedang menggigit daging.
		state.linear_velocity *= 0.88
		state.angular_velocity *= 0.86

	var count := state.get_contact_count()
	if count == 0:
		return

	var blade_dir := global_transform.basis.y.normalized()
	var edge_axis := global_transform.basis.z.normalized()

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

		if (zone_result["name"] == "Slash" or zone_result["name"] == "Thrust") and speed >= bite_speed_threshold:
			if collider is RigidBody3D:
				_bite_timer = 0.11
				_bitten_limb = collider as RigidBody3D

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
