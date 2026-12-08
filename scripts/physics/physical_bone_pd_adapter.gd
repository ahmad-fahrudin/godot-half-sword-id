class_name PhysicalBonePDAdapter
extends Node
## Adapter siap pakai ketika karakter sudah memakai Skeleton3D (Mixamo) + PhysicalBoneSimulator3D.
## Pasang sebagai child dari node yang memiliki `target_skeleton` dan `physical_simulator`.

@export var target_skeleton_path: NodePath
@export var physical_skeleton_path: NodePath
@export var simulator_path: NodePath
@export var active_bone_names: PackedStringArray = PackedStringArray([
	"mixamorig_Spine",
	"mixamorig_Spine1",
	"mixamorig_Spine2",
	"mixamorig_Neck",
	"mixamorig_Head",
	"mixamorig_LeftArm",
	"mixamorig_LeftForeArm",
	"mixamorig_LeftHand",
	"mixamorig_RightArm",
	"mixamorig_RightForeArm",
	"mixamorig_RightHand",
])
@export var kp: float = 160.0
@export var kd: float = 18.0
@export var max_torque: float = 140.0
@export var enabled: bool = false

var _target_skeleton: Skeleton3D
var _physical_skeleton: Skeleton3D
var _simulator: PhysicalBoneSimulator3D
var _bone_pairs: Array[Dictionary] = []


func _ready() -> void:
	_target_skeleton = get_node_or_null(target_skeleton_path) as Skeleton3D
	_physical_skeleton = get_node_or_null(physical_skeleton_path) as Skeleton3D
	_simulator = get_node_or_null(simulator_path) as PhysicalBoneSimulator3D
	if not enabled:
		return
	rebuild_bone_map()


func rebuild_bone_map() -> void:
	_bone_pairs.clear()
	if not _target_skeleton or not _physical_skeleton or not _simulator:
		return

	var bone_nodes: Array[StringName] = []
	for child in _simulator.get_children():
		if child is PhysicalBone3D:
			var pb := child as PhysicalBone3D
			if active_bone_names.has(pb.bone_name):
				var idx := _target_skeleton.find_bone(pb.bone_name)
				if idx != -1:
					_bone_pairs.append({"pb": pb, "bone_idx": idx})
					bone_nodes.append(StringName(pb.bone_name))

	if not bone_nodes.is_empty():
		_simulator.physical_bones_start_simulation(bone_nodes)


func trigger_full_ragdoll() -> void:
	enabled = false
	if _simulator:
		_simulator.physical_bones_start_simulation()


func _physics_process(_delta: float) -> void:
	if not enabled or _bone_pairs.is_empty():
		return

	var skel_global := _target_skeleton.global_transform
	for entry in _bone_pairs:
		var pb: PhysicalBone3D = entry["pb"]
		var bone_idx: int = entry["bone_idx"]
		var target_pose := skel_global * _target_skeleton.get_bone_global_pose(bone_idx)
		var torque := PDController.compute_angular_torque(
			pb.global_transform.basis,
			target_pose.basis,
			pb.angular_velocity,
			kp,
			kd,
			max_torque
		)
		pb.apply_torque(torque)
