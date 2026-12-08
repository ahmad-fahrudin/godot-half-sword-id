class_name FighterLimb
extends RigidBody3D
## Bagian tubuh fisik dengan HP lokal, pendarahan, noda luka, dan pemutusan joint (dismemberment).

@export var limb_name: String = "Torso"
@export var damage_multiplier: float = 1.0
@export var max_limb_hp: float = 55.0
@export var severable: bool = true
@export var joint_path: NodePath
@export var stump_local_pos: Vector3 = Vector3.ZERO

var owner_fighter: Node
var limb_hp: float = 55.0
var bleed_rate: float = 0.0
var is_crippled: bool = false
var is_severed: bool = false

var _stain_amount: float = 0.0
var _spray_timer: float = 0.0
var _spray_pulse: float = 0.0
var _material_entries: Array[Dictionary] = []
var _wound_count: int = 0


func _ready() -> void:
	add_to_group("fighter_limb")
	limb_hp = max_limb_hp


func apply_unique_armor_material(base_mat: StandardMaterial3D) -> void:
	_material_entries.clear()
	for sub in get_children():
		if sub is MeshInstance3D and sub.name != "VisorMesh" and sub.name != "StumpCap":
			var mesh_inst := sub as MeshInstance3D
			var mat := base_mat.duplicate() as StandardMaterial3D
			mesh_inst.material_override = mat
			_material_entries.append({
				"mat": mat,
				"base_color": mat.albedo_color,
				"base_roughness": mat.roughness,
			})


func prepare_textured_materials() -> void:
	_material_entries.clear()
	for child in get_children():
		if child is MeshInstance3D and (child.name == "MeshInstance3D" or child.name == "VisorMesh"):
			(child as MeshInstance3D).visible = false
	_collect_mesh_materials(self)


func _collect_mesh_materials(node: Node) -> void:
	for child in node.get_children():
		if child.name == "MeshInstance3D" or child.name == "VisorMesh" or child.name == "StumpCap":
			continue
		if child is MeshInstance3D:
			var mesh_inst := child as MeshInstance3D
			if mesh_inst.mesh:
				var count := mesh_inst.mesh.get_surface_count()
				for i in range(count):
					var orig := mesh_inst.get_active_material(i)
					if orig is StandardMaterial3D:
						var dup := (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
						mesh_inst.set_surface_override_material(i, dup)
						_material_entries.append({
							"mat": dup,
							"base_color": dup.albedo_color,
							"base_roughness": dup.roughness,
						})
		_collect_mesh_materials(child)


func _physics_process(delta: float) -> void:
	if _spray_timer > 0.0:
		_spray_timer -= delta
		_spray_pulse -= delta
		if _spray_pulse <= 0.0:
			_spray_pulse = 0.22
			var spray_dir := (global_transform.basis.y + Vector3(0.0, 0.4, 0.0)).normalized()
			HitEffects.spawn_burst(get_tree().current_scene, global_transform * stump_local_pos, false, spray_dir, 0.85)


func receive_weapon_hit(
	zone_name: String,
	base_damage: float,
	world_pos: Vector3,
	impulse: Vector3,
	swing_dir: Vector3 = Vector3.UP
) -> void:
	apply_impulse(impulse * 0.55, world_pos - global_position)

	var sharp := zone_name == "Slash" or zone_name == "Thrust"
	var local_dmg := base_damage * (1.15 if sharp else 0.72)
	limb_hp = maxf(limb_hp - local_dmg, 0.0)

	if sharp:
		_apply_blood_stain(clampf(local_dmg / 30.0, 0.22, 0.80))
		_spawn_wound_gash(world_pos, swing_dir, local_dmg)
		bleed_rate = minf(bleed_rate + clampf(local_dmg * 0.09, 0.5, 4.2), 11.0)

	if limb_hp <= max_limb_hp * 0.35:
		is_crippled = true

	var should_sever := severable and not is_severed and limb_hp <= 0.0 and zone_name == "Slash"
	if is_instance_valid(owner_fighter) and owner_fighter.has_method("apply_limb_damage"):
		owner_fighter.apply_limb_damage(
			self,
			zone_name,
			base_damage * damage_multiplier,
			world_pos,
			impulse,
			swing_dir,
			should_sever
		)


func sever(impulse: Vector3) -> void:
	if is_severed:
		return
	is_severed = true
	is_crippled = true
	bleed_rate = maxf(bleed_rate, 6.5)
	_spray_timer = 4.2
	_spray_pulse = 0.0

	if not joint_path.is_empty():
		var joint := get_node_or_null(joint_path) as Generic6DOFJoint3D
		if joint:
			joint.node_a = NodePath()
			joint.node_b = NodePath()

	freeze = false
	gravity_scale = 1.0
	_apply_blood_stain(0.85)
	_spawn_stump_cap()

	apply_impulse(impulse * 1.15 + Vector3(0.0, 2.4, 0.0))
	apply_torque_impulse(Vector3(randf_range(-1.8, 1.8), randf_range(-1.8, 1.8), randf_range(-1.8, 1.8)))


func _apply_blood_stain(delta_stain: float) -> void:
	_stain_amount = clampf(_stain_amount + delta_stain, 0.0, 0.92)
	var blood_color := Color(0.36, 0.02, 0.02, 1.0)
	for entry in _material_entries:
		var mat := entry["mat"] as StandardMaterial3D
		if mat:
			var base_col := entry["base_color"] as Color
			var base_rgh := float(entry["base_roughness"])
			mat.albedo_color = base_col.lerp(blood_color, _stain_amount)
			mat.roughness = lerpf(base_rgh, 0.22, _stain_amount)


func _spawn_wound_gash(world_pos: Vector3, swing_dir: Vector3, local_dmg: float) -> void:
	if _wound_count >= 6:
		return
	_wound_count += 1
	var gash := MeshInstance3D.new()
	gash.name = "WoundGash_%d" % _wound_count
	var box := BoxMesh.new()
	var len_scale := clampf(0.05 + local_dmg * 0.0022, 0.05, 0.14)
	box.size = Vector3(len_scale, 0.014, 0.022)
	gash.mesh = box

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.26, 0.012, 0.015, 1.0)
	mat.roughness = 0.16
	mat.metallic = 0.08
	gash.material_override = mat
	add_child(gash)

	var local_hit := to_local(world_pos)
	var radial := Vector3(local_hit.x, 0.0, local_hit.z)
	if radial.length_squared() < 0.0004:
		radial = Vector3(0.0, 0.0, -1.0)
	var surface_r := 0.115 if limb_name == "Torso" else (0.095 if limb_name == "Head" else 0.055)
	var clamped_pos := Vector3(radial.normalized().x * surface_r, clampf(local_hit.y, -0.22, 0.22), radial.normalized().z * surface_r)
	gash.position = clamped_pos
	var local_dir := (global_transform.basis.inverse() * swing_dir).normalized()
	if local_dir.length_squared() > 0.01:
		gash.look_at(gash.global_transform.origin + swing_dir.normalized(), Vector3.UP)


func _spawn_stump_cap() -> void:
	if get_node_or_null("StumpCap"):
		return
	var cap := MeshInstance3D.new()
	cap.name = "StumpCap"
	var sphere := SphereMesh.new()
	sphere.radius = 0.064
	sphere.height = 0.095
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.38, 0.015, 0.018, 1.0)
	mat.roughness = 0.18
	cap.mesh = sphere
	cap.material_override = mat
	cap.position = stump_local_pos
	add_child(cap)

	var bone := MeshInstance3D.new()
	bone.name = "BoneCore"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.020
	cyl.bottom_radius = 0.024
	cyl.height = 0.048
	var bone_mat := StandardMaterial3D.new()
	bone_mat.albedo_color = Color(0.86, 0.81, 0.71, 1.0)
	bone_mat.roughness = 0.45
	bone.mesh = cyl
	bone.material_override = bone_mat
	bone.position = Vector3(0.0, 0.018 if stump_local_pos.y >= 0.0 else -0.018, 0.0)
	cap.add_child(bone)
