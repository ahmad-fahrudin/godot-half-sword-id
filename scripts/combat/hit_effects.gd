class_name HitEffects
extends Node
## Spawner partikel instan untuk percikan parry logam dan semburan darah terarah.


static func spawn_burst(
	parent: Node,
	world_pos: Vector3,
	is_metal_parry: bool,
	direction: Vector3 = Vector3.UP,
	intensity: float = 1.0
) -> void:
	if not is_instance_valid(parent):
		return

	var particles := GPUParticles3D.new()
	var mat := ParticleProcessMaterial.new()
	var dir_norm := direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	mat.direction = dir_norm
	mat.spread = 58.0 if not is_metal_parry else 140.0
	mat.initial_velocity_min = (3.0 if is_metal_parry else 2.4) * clampf(intensity, 0.7, 1.8)
	mat.initial_velocity_max = (7.8 if is_metal_parry else 6.8) * clampf(intensity, 0.7, 2.0)
	mat.gravity = Vector3(0.0, -13.5, 0.0)
	mat.scale_min = 0.024
	mat.scale_max = 0.055 if is_metal_parry else 0.07

	var draw_mesh := SphereMesh.new()
	draw_mesh.radius = 0.5
	draw_mesh.height = 1.0
	var draw_mat := StandardMaterial3D.new()
	if is_metal_parry:
		draw_mat.albedo_color = Color(1.0, 0.88, 0.4)
		draw_mat.emission_enabled = true
		draw_mat.emission = Color(1.0, 0.75, 0.22)
		draw_mat.emission_energy_multiplier = 3.8
	else:
		draw_mat.albedo_color = Color(0.58, 0.02, 0.02)
		draw_mat.roughness = 0.25
	draw_mesh.material = draw_mat

	particles.process_material = mat
	particles.draw_pass_1 = draw_mesh
	particles.amount = 18 if is_metal_parry else clampi(int(20 * intensity), 14, 42)
	particles.lifetime = 0.36 if is_metal_parry else 0.48
	particles.one_shot = true
	particles.explosiveness = 0.94
	particles.emitting = true

	parent.add_child(particles)
	particles.global_position = world_pos

	var timer := parent.get_tree().create_timer(0.75, true, false, true)
	timer.timeout.connect(particles.queue_free)
