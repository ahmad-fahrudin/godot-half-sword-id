class_name DuelHUD
extends CanvasLayer
## HUD duel 1v1 dengan status trauma/pendarahan, kilatan luka, dan banner KO.

@onready var _player_bar: ProgressBar = $MarginContainer/VBoxContainer/TopRow/PlayerBox/PlayerHP
@onready var _enemy_bar: ProgressBar = $MarginContainer/VBoxContainer/TopRow/EnemyBox/EnemyHP
@onready var _player_status: Label = $MarginContainer/VBoxContainer/TopRow/PlayerBox/PlayerStatus
@onready var _enemy_status: Label = $MarginContainer/VBoxContainer/TopRow/EnemyBox/EnemyStatus
@onready var _event_label: Label = $MarginContainer/VBoxContainer/EventLabel
@onready var _banner_label: Label = $BannerLabel
@onready var _vignette: ColorRect = $DamageVignette

var _event_timer: float = 0.0
var _vignette_alpha: float = 0.0


func _ready() -> void:
	_banner_label.visible = false
	_event_label.text = ""
	_player_status.text = ""
	_enemy_status.text = ""


func _process(delta: float) -> void:
	if _event_timer > 0.0:
		_event_timer -= delta
		if _event_timer <= 0.0:
			_event_label.text = ""

	if _vignette_alpha > 0.001:
		_vignette_alpha = maxf(_vignette_alpha - delta * 0.85, 0.0)
		_vignette.color.a = _vignette_alpha


func update_player_hp(new_hp: float, max_hp: float) -> void:
	_player_bar.max_value = max_hp
	_player_bar.value = new_hp


func update_enemy_hp(new_hp: float, max_hp: float) -> void:
	_enemy_bar.max_value = max_hp
	_enemy_bar.value = new_hp


func update_player_status(status_text: String) -> void:
	_player_status.text = status_text


func update_enemy_status(status_text: String) -> void:
	_enemy_status.text = status_text


func flash_damage(intensity: float = 0.28) -> void:
	_vignette_alpha = clampf(maxf(_vignette_alpha, intensity), 0.0, 0.48)
	_vignette.color.a = _vignette_alpha


func show_event(text: String, color: Color = Color.WHITE) -> void:
	_event_label.text = text
	_event_label.modulate = color
	_event_timer = 1.8


func show_banner(text: String, color: Color = Color.WHITE) -> void:
	_banner_label.text = text
	_banner_label.modulate = color
	_banner_label.visible = true
