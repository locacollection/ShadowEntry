extends SceneTree
# Isolated imported-asset validation. No gameplay or production model changes.
const Compatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")
const HEIGHT := 1.80
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
		push_error(message)

func canonical(value: String) -> String:
	var suffix := RegEx.new()
	suffix.compile("_[0-9]+$")
	var name_value := suffix.sub(value.to_lower(), "")
	return name_value.replace("mixamorig", "").replace("_", "").replace(":", "").replace(" ", "")

func named_bone(rig: Skeleton3D, wanted: String) -> int:
	for i in range(rig.get_bone_count()):
		if canonical(rig.get_bone_name(i)) == wanted:
			return i
	return -1

func mesh_bounds(model: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var box: AABB = (model.global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds

func inspect_profile(profile: String) -> void:
	var scene := load("res://" + profile + ".glb") as PackedScene
	check(scene != null, profile + " imports as Godot scene")
	if scene == null:
		return
	var mount := Node3D.new()
	root.add_child(mount)
	var model := scene.instantiate() as Node3D
	if model == null:
		check(false, profile + " has a Node3D root")
		mount.free()
		return
	mount.add_child(model)
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	check(skeletons.size() == 1, profile + " contains exactly one imported skeleton")
	if skeletons.size() != 1:
		mount.free()
		return
	var rig := skeletons[0] as Skeleton3D
	var raw := mesh_bounds(model)
	check(raw.has_volume() and raw.size.is_finite() and raw.size.y > 0.001 and raw.size.y < 10000.0, profile + " finite source bounds")
	if not raw.has_volume() or not raw.size.is_finite() or raw.size.y <= 0.001 or raw.size.y >= 10000.0:
		mount.free()
		return
	# Preserve the source basis/mesh dimensions, normalize all parts together.
	var factor := HEIGHT / raw.size.y
	var original_basis := model.transform.basis
	var wrapper := Node3D.new()
	mount.add_child(wrapper)
	model.reparent(wrapper, false)
	wrapper.scale = Vector3.ONE * factor
	wrapper.position = -(original_basis * Vector3(raw.get_center().x, raw.position.y, raw.get_center().z)) * factor
	var roles := {}
	for role in ["hips", "spine", "head", "leftupleg", "leftleg", "leftfoot", "rightupleg", "rightleg", "rightfoot", "leftarm", "leftforearm", "lefthand", "rightarm", "rightforearm", "righthand"]:
		var index := named_bone(rig, role)
		check(index >= 0, profile + " resolves retarget role " + role)
		if index >= 0:
			roles[role] = rig.get_bone_name(index)
	var skin_report := Compatibility.prepare(model)
	check(bool(skin_report["usable"]), profile + " valid explicit skin bindings")
	var players := model.find_children("*", "AnimationPlayer", true, false)
	check(players.size() > 0, profile + " has imported animation player")
	var clips: Array[Dictionary] = []
	if not players.is_empty():
		var player := players[0] as AnimationPlayer
		for clip in player.get_animation_list():
			if String(clip) == "RESET":
				continue
			var animation := player.get_animation(clip)
			clips.append({"name": String(clip), "seconds": animation.length, "tracks": animation.get_track_count()})
			check(animation.length > 0.0 and animation.get_track_count() > 0, profile + " source animation contains motion")
			player.play(clip)
			for phase in [0.0, 0.25, 0.5, 0.75]:
				player.seek(float(phase) * animation.length, true)
				rig.force_update_all_bone_transforms()
				for bone in range(rig.get_bone_count()):
					check(rig.get_bone_global_pose(bone).is_finite(), profile + " finite sampled skeleton")
			player.stop()
		check(not clips.is_empty(), profile + " non-reset animation available")
	# Bake actual skinned rest geometry with the existing CPU diagnostic.
	# This detects missing or broken imported bindings, not just valid JSON.
	var rest_report := Compatibility.pose_snapshot(model, mount, true)
	check(bool(rest_report["usable"]), profile + " normalized baked rest mesh usable")
	var baked_bounds: AABB = rest_report["bounds"]
	if is_instance_valid(rest_report["mount"]):
		rest_report["mount"].free()
	print("SWAT_IMPORT ", JSON.stringify({
		"profile": profile, "source_bounds": str(raw), "scale": factor,
		"bones": rig.get_bone_count(), "retarget_roles": roles,
		"skin": skin_report, "clips": clips, "baked_rest_bounds": str(baked_bounds),
		"baked_rest_usable": rest_report["usable"]
	}))
	mount.free()

func _run() -> void:
	for profile in ["mobile-detail", "mobile-balanced"]:
		inspect_profile(profile)
	print("SWAT_IMPORT_RESULT failures=", failures.size())
	quit(0 if failures.is_empty() else 1)
