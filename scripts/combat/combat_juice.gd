class_name CombatJuice
extends Node
## Mengelola micro-hitstop aman tanpa kebocoran Engine.time_scale saat reset scene.

var _hitstop_gen: int = 0


func _ready() -> void:
	Engine.time_scale = 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func trigger_hitstop(duration_real_sec: float = 0.05, slow_scale: float = 0.22) -> void:
	_hitstop_gen += 1
	var my_gen := _hitstop_gen
	Engine.time_scale = minf(Engine.time_scale, slow_scale)

	var timer := get_tree().create_timer(duration_real_sec, true, false, true)
	await timer.timeout
	if is_inside_tree() and my_gen == _hitstop_gen:
		Engine.time_scale = 1.0
