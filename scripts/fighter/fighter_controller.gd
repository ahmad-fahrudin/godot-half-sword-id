class_name FighterController
extends Node
## Kelas dasar pemberi input untuk HybridFighter (di-override oleh PlayerController atau AIController).

var move_input: Vector2 = Vector2.ZERO
var hand_aim: Vector2 = Vector2(0.25, 0.1)
var aim_velocity: Vector2 = Vector2.ZERO
var is_thrusting: bool = false
var is_half_sword: bool = false
var enabled: bool = true
