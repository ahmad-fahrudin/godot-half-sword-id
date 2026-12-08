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


func _ready() -> void:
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


func _on_fighter_ko(fighter: HybridFighter, cause: String) -> void:
	_blood_system.spawn_floor_pool(fighter.global_position, 0.95)
	if fighter == _enemy:
		_hud.show_banner("MENANG (%s) — Tekan [R] untuk duel ulang" % cause, Color(0.55, 0.96, 0.62))
	else:
		_hud.show_banner("KALAH (%s) — Tekan [R] untuk duel ulang" % cause, Color(1.0, 0.4, 0.4))
