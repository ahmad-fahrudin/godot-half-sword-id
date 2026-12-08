class_name PDController
extends RefCounted
## Utilitas PD-controller (Proportional-Derivative) untuk active ragdoll & spring-damper tangan.


static func compute_angular_torque(
	current_basis: Basis,
	target_basis: Basis,
	angular_velocity: Vector3,
	kp: float,
	kd: float,
	max_torque: float = 120.0
) -> Vector3:
	## Menghitung torsi dunia agar `current_basis` mengejar `target_basis`.
	var q_curr := current_basis.orthonormalized().get_rotation_quaternion()
	var q_targ := target_basis.orthonormalized().get_rotation_quaternion()
	var q_diff := q_targ * q_curr.inverse()

	# Ambil jalur rotasi terpendek agar tidak berputar 360 derajat.
	if q_diff.w < 0.0:
		q_diff = -q_diff

	var clamped_w := clampf(q_diff.w, -1.0, 1.0)
	var angle := 2.0 * acos(clamped_w)
	var torque := -angular_velocity * kd

	if angle > 0.0005:
		var sin_half := sqrt(maxf(1.0 - clamped_w * clamped_w, 0.0))
		if sin_half > 0.0005:
			var axis := Vector3(q_diff.x, q_diff.y, q_diff.z) / sin_half
			torque += axis * (angle * kp)

	if torque.length_squared() > max_torque * max_torque:
		torque = torque.normalized() * max_torque
	return torque


static func compute_linear_force(
	current_pos: Vector3,
	target_pos: Vector3,
	linear_velocity: Vector3,
	kp: float,
	kd: float,
	max_force: float = 450.0
) -> Vector3:
	## Spring-damper linear untuk menarik tangan/ujung senjata ke titik target mouse/AI.
	var force := (target_pos - current_pos) * kp - linear_velocity * kd
	if force.length_squared() > max_force * max_force:
		force = force.normalized() * max_force
	return force
