# Panduan Setup Rig Mixamo / Humanoid ke Active Ragdoll (Godot 4.4+)

Kerangka prototipe saat ini sudah bisa langsung dimainkan menggunakan manekin `RigidBody3D` (`scenes/fighter/hybrid_fighter.tscn`). Ketika Anda siap mengganti visual manekin dengan karakter humanoid dari **Mixamo** atau Blender:

## 1. Persiapan Model di Blender
1. Pastikan skala **1 unit = 1 meter** (tinggi karakter ~1.75 m) dan *Apply All Transforms* (`Ctrl + A`) sebelum ekspor.
2. Pastikan karakter menghadap `-Z` di Godot (atau `+Y` di Blender dengan opsi ekspor `.glb` default Godot).
3. Ekspor ke `assets/characters/knight.glb` beserta animasi minimal: `idle`, `walk`, dan `guard`.

## 2. Setup Dual-Skeleton di Godot
1. Buat dua instance rig di dalam karakter:
   - `TargetSkeleton`: memainkan `AnimationPlayer` / `AnimationTree`, lalu set `visible = false`.
   - `PhysicalSkeleton`: sebagai mesh yang terlihat oleh pemain.
2. Pada `PhysicalSkeleton`, klik kanan atau pilih di menu toolbar **Skeleton3D -> Create Physical Skeleton** (Godot 4.3+ otomatis membungkus tulang ke dalam node `PhysicalBoneSimulator3D`).
3. Rapikan `CollisionShape3D` (kapsul) pada tiap `PhysicalBone3D` untuk `Spine`, `Head`, `Left/RightArm`, `Left/RightForeArm`, dan set *Layer/Mask* menggunakan bitmask di `scripts/core/physics_layers.gd`.

## 3. Pasang `PhysicalBonePDAdapter`
Tambahkan node dengan skrip `res://scripts/physics/physical_bone_pd_adapter.gd`:
- Isi `target_skeleton_path`, `physical_skeleton_path`, dan `simulator_path`.
- Sesuaikan `active_bone_names` dengan nama tulang di rig Anda (prefix `mixamorig_` sudah disiapkan secara default).
- Set `enabled = true`.
- Saat karakter KO (`hp <= 0`), panggil `adapter.trigger_full_ragdoll()` agar seluruh tulang kaki ikut jatuh menjadi ragdoll penuh.
