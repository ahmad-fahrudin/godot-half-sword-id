class_name BloodSystem
extends Node
## Mengelola tekstur darah prosedural dan pool genangan darah permanen di lantai arena.

@export var max_floor_decals: int = 90
@export var floor_y: float = 0.006

var _splat_texture: ImageTexture
var _splat_material: StandardMaterial3D
var _pool: Array[MeshInstance3D] = []
var _pool_cursor: int = 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_build_splat_resources()


func _build_splat_resources() -> void:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size * 0.5, size * 0.5)
	var max_r := size * 0.46

	for y in range(size):
		for x in range(size):
			var p := Vector2(x, y) - center
			var dist := p.length()
			var angle := atan2(p.y, p.x)
			# Bentuk bercak organik tidak simetris.
			var lobe := 1.0 + 0.22 * sin(angle * 3.0 + 0.7) + 0.14 * cos(angle * 5.0 - 1.1)
			var norm_d := dist / (max_r * lobe)
			if norm_d >= 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				var edge_alpha := clampf((1.0 - norm_d) * 2.4, 0.0, 0.92)
				var shade := lerpf(0.28, 0.52, 1.0 - norm_d)
				img.set_pixel(x, y, Color(shade, 0.02, 0.02, edge_alpha))

	_splat_texture = ImageTexture.create_from_image(img)
	_splat_material = StandardMaterial3D.new()
	_splat_material.albedo_texture = _splat_texture
	_splat_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_splat_material.roughness = 0.22
	_splat_material.metallic = 0.05


func spawn_floor_pool(world_pos: Vector3, radius_scale: float = 0.45) -> void:
	if not _splat_material:
		return

	var decal: MeshInstance3D
	if _pool.size() < max_floor_decals:
		decal = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(1.0, 1.0)
		decal.mesh = plane
		decal.material_override = _splat_material
		decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(decal)
		_pool.append(decal)
	else:
		decal = _pool[_pool_cursor]
		_pool_cursor = (_pool_cursor + 1) % max_floor_decals

	var s := radius_scale * _rng.randf_range(0.8, 1.35)
	var yaw := _rng.randf_range(0.0, TAU)
	var y_offset := floor_y + float(_pool.find(decal)) * 0.00015
	decal.global_position = Vector3(world_pos.x, y_offset, world_pos.z)
	decal.rotation = Vector3(0.0, yaw, 0.0)
	decal.scale = Vector3(s, 1.0, s * _rng.randf_range(0.75, 1.25))


func spawn_directional_splatter(world_pos: Vector3, swing_dir: Vector3, intensity: float = 1.0) -> void:
	var flat_dir := Vector3(swing_dir.x, 0.0, swing_dir.z)
	if flat_dir.length_squared() < 0.001:
		flat_dir = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
	flat_dir = flat_dir.normalized()

	var drops := clampi(int(round(2.0 + intensity * 2.5)), 2, 6)
	for i in range(drops):
		var forward_dist := _rng.randf_range(0.15, 0.85 * intensity)
		var side_offset := Vector3(-flat_dir.z, 0.0, flat_dir.x) * _rng.randf_range(-0.35, 0.35)
		var drop_pos := world_pos + flat_dir * forward_dist + side_offset
		spawn_floor_pool(drop_pos, _rng.randf_range(0.18, 0.42) * clampf(intensity, 0.7, 1.6))
