class_name PhysicsLayers
extends RefCounted
## Konstanta bitmask collision layer agar konfigurasi tabrakan konsisten.

const WORLD: int = 1 << 0
const PLAYER_CAPSULE: int = 1 << 1
const PLAYER_RAGDOLL: int = 1 << 2
const PLAYER_WEAPON: int = 1 << 3
const ENEMY_CAPSULE: int = 1 << 4
const ENEMY_RAGDOLL: int = 1 << 5
const ENEMY_WEAPON: int = 1 << 6


static func get_capsule_layer(is_player: bool) -> int:
	return PLAYER_CAPSULE if is_player else ENEMY_CAPSULE


static func get_capsule_mask(is_player: bool) -> int:
	var other_capsule := ENEMY_CAPSULE if is_player else PLAYER_CAPSULE
	return WORLD | other_capsule


static func get_ragdoll_layer(is_player: bool) -> int:
	return PLAYER_RAGDOLL if is_player else ENEMY_RAGDOLL


static func get_ragdoll_mask(is_player: bool) -> int:
	var other_ragdoll := ENEMY_RAGDOLL if is_player else PLAYER_RAGDOLL
	var other_weapon := ENEMY_WEAPON if is_player else PLAYER_WEAPON
	return WORLD | other_ragdoll | other_weapon


static func get_weapon_layer(is_player: bool) -> int:
	return PLAYER_WEAPON if is_player else ENEMY_WEAPON


static func get_weapon_mask(is_player: bool) -> int:
	var other_ragdoll := ENEMY_RAGDOLL if is_player else PLAYER_RAGDOLL
	var other_weapon := ENEMY_WEAPON if is_player else PLAYER_WEAPON
	return WORLD | other_ragdoll | other_weapon
