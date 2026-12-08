class_name DuelArena
extends Node3D
## Mengelola duel 1v1 brutal: darah persisten, audio prosedural, hitstop, dan reset cepat (R).

@onready var _player: HybridFighter = $PlayerFighter
@onready var _enemy: HybridFighter = $EnemyFighter
@onready var _camera_rig: DuelCamera = $DuelCamera
@onready var _hud: DuelHUD = $DuelHUD

var _blood_system: BloodSystem
var _combat_audio: CombatAudio
var _combat_juice: CombatJuice
var _torch_lights: Array[OmniLight3D] = []
var _torch_time: float = 0.0


func _ready() -> void:
	_build_padepokan_arena()
	_blood_system = BloodSystem.new()
	_blood_system.name = "BloodSystem"
	add_child(_blood_system)

	_combat_audio = CombatAudio.new()
	_combat_audio.name = "CombatAudio"
	add_child(_combat_audio)

	_combat_juice = CombatJuice.new()
	_combat_juice.name = "CombatJuice"
	add_child(_combat_juice)

	_player.set_opponent(_enemy)
	_enemy.set_opponent(_player)
	_camera_rig.set_targets(_player, _enemy)

	_connect_fighter(_player, true)
	_connect_fighter(_enemy, false)

	_hud.update_player_hp(_player.hp, _player.max_hp)
	_hud.update_enemy_hp(_enemy.hp, _enemy.max_hp)


func _process(delta: float) -> void:
	_torch_time += delta
	for i in range(_torch_lights.size()):
		var light := _torch_lights[i]
		if is_instance_valid(light):
			light.light_energy = 2.6 + 0.45 * sin(_torch_time * 9.5 + float(i) * 1.7) + 0.22 * cos(_torch_time * 16.0 + float(i))


func _build_padepokan_arena() -> void:
	var props := Node3D.new()
	props.name = "ArenaPadepokan"
	add_child(props)

	var bamboo_mat := StandardMaterial3D.new()
	bamboo_mat.albedo_color = Color(0.42, 0.33, 0.19, 1.0)
	bamboo_mat.roughness = 0.78

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.24, 0.22, 0.20, 1.0)
	stone_mat.roughness = 0.90

	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(1.0, 0.55, 0.15, 1.0)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.45, 0.1, 1.0)
	flame_mat.emission_energy_multiplier = 4.2

	# Cincin batu batas arena duel (radius 5.4m)
	var ring_segments := 24
	var ring_radius := 5.4
	for i in range(ring_segments):
		var a0 := TAU * float(i) / float(ring_segments)
		var a1 := TAU * float(i + 1) / float(ring_segments)
		var p0 := Vector3(cos(a0) * ring_radius, 0.0, sin(a0) * ring_radius)
		var p1 := Vector3(cos(a1) * ring_radius, 0.0, sin(a1) * ring_radius)

		# Batu pembatas lantai
		var curb := MeshInstance3D.new()
		var cbox := BoxMesh.new()
		cbox.size = Vector3(p0.distance_to(p1) + 0.08, 0.12, 0.24)
		curb.mesh = cbox
		curb.material_override = stone_mat
		props.add_child(curb)
		curb.global_position = (p0 + p1) * 0.5 + Vector3(0.0, 0.04, 0.0)
		curb.look_at(p1 + Vector3(0.0, 0.04, 0.0), Vector3.UP)
		curb.rotate_y(PI * 0.5)

		# Tiang bambu tiap 2 segmen dengan palang pagar & fisik batas arena
		if i % 2 == 0:
			var post_body := StaticBody3D.new()
			var col := CollisionShape3D.new()
			var cap := CylinderShape3D.new()
			cap.radius = 0.12
			cap.height = 1.5
			col.shape = cap
			post_body.add_child(col)
			var post_mesh := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.065
			pm.bottom_radius = 0.08
			pm.height = 1.45
			post_mesh.mesh = pm
			post_mesh.material_override = bamboo_mat
			post_body.add_child(post_mesh)
			props.add_child(post_body)
			post_body.global_position = p0 + Vector3(0.0, 0.72, 0.0)

			# Palang pagar bambu ke tiang berikutnya
			var a_next := TAU * float(i + 2) / float(ring_segments)
			var p_next := Vector3(cos(a_next) * ring_radius, 0.0, sin(a_next) * ring_radius)
			for rail_y in [0.55, 1.05]:
				var rail := MeshInstance3D.new()
				var rm := CylinderMesh.new()
				rm.top_radius = 0.032
				rm.bottom_radius = 0.035
				rm.height = p0.distance_to(p_next)
				rail.mesh = rm
				rail.material_override = bamboo_mat
				props.add_child(rail)
				rail.global_position = (p0 + p_next) * 0.5 + Vector3(0.0, rail_y, 0.0)
				rail.look_at(p_next + Vector3(0.0, rail_y, 0.0), Vector3.UP)
				rail.rotate_object_local(Vector3.RIGHT, PI * 0.5)

		# 4 Obor sudut yang berkedip hangat di atas tiang obor bambu
		if i % 6 == 0:
			var torch_pos := p0 + Vector3(0.0, 1.54, 0.0)
			var flame := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.09
			fm.height = 0.18
			flame.mesh = fm
			flame.material_override = flame_mat
			props.add_child(flame)
			flame.global_position = torch_pos

			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.56, 0.22, 1.0)
			light.light_energy = 2.6
			light.omni_range = 8.5
			props.add_child(light)
			light.global_position = torch_pos + Vector3(0.0, 0.1, 0.0)
			_torch_lights.append(light)

	# Partikel debu & bara api melayang di arena
	var dust := GPUParticles3D.new()
	dust.name = "ArenaEmbers"
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(5.0, 1.4, 5.0)
	pmat.direction = Vector3(0.15, 0.6, 0.05)
	pmat.spread = 35.0
	pmat.initial_velocity_min = 0.18
	pmat.initial_velocity_max = 0.55
	pmat.gravity = Vector3(0.0, 0.12, 0.0)
	pmat.scale_min = 0.014
	pmat.scale_max = 0.032
	var dmesh := SphereMesh.new()
	dmesh.radius = 0.5
	dmesh.height = 1.0
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(1.0, 0.68, 0.30, 0.8)
	dmat.emission_enabled = true
	dmat.emission = Color(1.0, 0.5, 0.15, 1.0)
	dmat.emission_energy_multiplier = 2.2
	dmesh.material = dmat
	dust.process_material = pmat
	dust.draw_pass_1 = dmesh
	dust.amount = 48
	dust.lifetime = 4.0
	props.add_child(dust)
	dust.global_position = Vector3(0.0, 1.2, 0.0)


func _connect_fighter(fighter: HybridFighter, is_player_side: bool) -> void:
	if is_player_side:
		fighter.health_changed.connect(_hud.update_player_hp)
		fighter.status_changed.connect(_hud.update_player_status)
		fighter.hit_feedback.connect(_on_player_took_hit)
	else:
		fighter.health_changed.connect(_hud.update_enemy_hp)
		fighter.status_changed.connect(_hud.update_enemy_status)
		fighter.hit_feedback.connect(_on_enemy_took_hit)

	fighter.limb_severed.connect(_on_limb_severed)
	fighter.blood_dripped.connect(_blood_system.spawn_floor_pool)
	fighter.fighter_ko.connect(_on_fighter_ko)

	var weapon := fighter.get_weapon()
	if weapon:
		weapon.weapon_parried.connect(_on_parry)
		weapon.whoosh_triggered.connect(_combat_audio.play_whoosh)
		weapon.blade_lodged.connect(_on_blade_lodged)
		weapon.blade_pulled.connect(_on_blade_pulled)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_duel"):
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()


func _on_player_took_hit(
	zone_name: String,
	limb_name: String,
	damage: float,
	world_pos: Vector3,
	swing_dir: Vector3,
	is_heavy: bool
) -> void:
	_camera_rig.add_shake(clampf(damage * 0.009, 0.05, 0.22))
	_hud.flash_damage(clampf(damage * 0.012, 0.14, 0.42))
	_combat_audio.play_flesh_hit(world_pos, is_heavy)
	_blood_system.spawn_directional_splatter(world_pos, swing_dir, clampf(damage / 20.0, 0.7, 1.8))
	if is_heavy:
		_combat_juice.trigger_hitstop(0.042, 0.28)
	_hud.show_event("Lawan %s -> %s (-%.0f)" % [zone_name, limb_name, damage], Color(1.0, 0.42, 0.42))


func _on_enemy_took_hit(
	zone_name: String,
	limb_name: String,
	damage: float,
	world_pos: Vector3,
	swing_dir: Vector3,
	is_heavy: bool
) -> void:
	_camera_rig.add_shake(clampf(damage * 0.007, 0.04, 0.18))
	_combat_audio.play_flesh_hit(world_pos, is_heavy)
	_blood_system.spawn_directional_splatter(world_pos, swing_dir, clampf(damage / 20.0, 0.7, 1.8))
	if is_heavy:
		_combat_juice.trigger_hitstop(0.042, 0.28)
	_hud.show_event("%s -> %s (-%.0f)" % [zone_name, limb_name, damage], Color(0.55, 0.94, 0.65))


func _on_limb_severed(fighter: HybridFighter, limb_name: String, world_pos: Vector3, swing_dir: Vector3) -> void:
	_combat_audio.play_sever_crunch(world_pos)
	_camera_rig.add_shake(0.24)
	_combat_juice.trigger_hitstop(0.065, 0.18)
	_blood_system.spawn_floor_pool(world_pos, 0.85)
	_blood_system.spawn_directional_splatter(world_pos, swing_dir, 2.0)

	var who := "Pemain" if fighter == _player else "Lawan"
	var label := "KEPALA TERPENGGAL!" if limb_name == "Head" else "%s PUTUS!" % limb_name.to_upper()
	_hud.show_event("%s — %s" % [who, label], Color(1.0, 0.24, 0.2))


func _on_parry(world_pos: Vector3, strength: float) -> void:
	_combat_audio.play_parry(world_pos, strength)
	_camera_rig.add_shake(clampf(strength * 0.012, 0.04, 0.14))
	_hud.show_event("CLANG! Parry!", Color(1.0, 0.86, 0.35))


func _on_blade_lodged(_target_node: Node, world_pos: Vector3) -> void:
	_combat_audio.play_lodge(world_pos)
	_camera_rig.add_shake(0.18)
	_combat_juice.trigger_hitstop(0.055, 0.22)
	_blood_system.spawn_floor_pool(world_pos, 0.6)
	_hud.show_event("BILAH MENANCAP!", Color(1.0, 0.32, 0.22))


func _on_blade_pulled(world_pos: Vector3) -> void:
	_combat_audio.play_flesh_hit(world_pos, false)
	HitEffects.spawn_burst(self, world_pos, false, Vector3.UP, 1.35)


func _on_fighter_ko(fighter: HybridFighter, cause: String) -> void:
	_blood_system.spawn_floor_pool(fighter.global_position, 0.95)
	if fighter == _enemy:
		_hud.show_banner("MENANG (%s) — Tekan [R] untuk duel ulang" % cause, Color(0.55, 0.96, 0.62))
	else:
		_hud.show_banner("KALAH (%s) — Tekan [R] untuk duel ulang" % cause, Color(1.0, 0.4, 0.4))
