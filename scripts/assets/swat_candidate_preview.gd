extends RefCounted
# Library-only, artist-authored candidate. No gameplay actor references.
const Compatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")
const MODEL := "res://assets/characters/swat_preview/mobile-balanced.glb"
const LIBRARY := "res://assets/characters/swat_preview/retargeted_swat_library.res"
const HEIGHT := 1.80
const MODES := ["idle", "walk", "walk_b", "strafe_l", "strafe_r"]
const CREDIT := "S.W.A.T. Operator by Mateusz Woliński (jeandiz), CC BY 4.0. Mesh simplified and textures resized by Shadow Entry. Motion: Quaternius (CC0), 100STYLE by Ian Mason, Sebastian Starke and Taku Komura (CC BY 4.0), adapted via cktang88/3d-fps."
const SOURCE := "https://sketchfab.com/3d-models/swat-operator-9e82fabf26194896b5ad4a364d864eab"
const MOTION_SOURCE := "https://zenodo.org/records/8127870 | https://quaternius.com/ | https://github.com/cktang88/3d-fps"
const LICENSE := "https://creativecommons.org/licenses/by/4.0/"

static func available() -> bool:
	return ResourceLoader.exists(MODEL, "PackedScene") and ResourceLoader.exists(LIBRARY, "AnimationLibrary")

static func reset_rest(rig: Skeleton3D) -> void:
	for i in range(rig.get_bone_count()):
		rig.set_bone_pose(i, rig.get_bone_rest(i))
	rig.force_update_all_bone_transforms()

static func rest_bounds(model: Node3D, parent: Node3D) -> AABB:
	var snapshot := Compatibility.pose_snapshot(model, parent, true)
	var bounds: AABB = snapshot["bounds"]
	if is_instance_valid(snapshot["mount"]):
		snapshot["mount"].free()
	if not bool(snapshot["usable"]):
		return AABB()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null or mesh.has_meta("diagnostic_valid_skin") or not mesh.is_visible_in_tree():
			continue
		var box: AABB = (parent.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		if box.has_volume() and box.position.is_finite() and box.size.is_finite():
			bounds = bounds.merge(box)
	return bounds

static func attach(parent: Node3D) -> Node3D:
	if not available():
		return null
	var packed := load(MODEL) as PackedScene
	var library := load(LIBRARY) as AnimationLibrary
	if packed == null or library == null:
		return null
	for mode in MODES:
		if not library.has_animation(StringName(mode)):
			return null
	var mount := Node3D.new()
	mount.name = "SWATCandidatePreview"
	parent.add_child(mount)
	var wrapper := Node3D.new()
	mount.add_child(wrapper)
	var model := packed.instantiate() as Node3D
	if model == null:
		mount.free()
		return null
	wrapper.add_child(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		mount.free()
		return null
	var rig := rigs[0] as Skeleton3D
	for node in model.find_children("*", "AnimationPlayer", true, false):
		var original := node as AnimationPlayer
		original.stop()
		original.active = false
	reset_rest(rig)
	var skin := Compatibility.prepare(model)
	if not bool(skin["usable"]):
		mount.free()
		return null
	var raw := rest_bounds(model, mount)
	if not raw.has_volume() or raw.size.y < 0.5 or raw.size.y > 3.5:
		mount.free()
		return null
	var factor := HEIGHT / raw.size.y
	wrapper.scale = Vector3.ONE * factor
	wrapper.position = -Vector3(raw.get_center().x, raw.position.y, raw.get_center().z) * factor
	var fit := rest_bounds(model, mount)
	if absf(fit.size.y - HEIGHT) > 0.015 or absf(fit.position.y) > 0.015:
		mount.free()
		return null
	var player := AnimationPlayer.new()
	player.name = "RetargetedPreviewAnimations"
	model.add_child(player)
	player.root_node = NodePath("..")
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.add_animation_library(&"", library)
	# Verify all baked tracks resolve against the actual imported skeleton.
	var expected_path := String(model.get_path_to(rig)) + ":"
	for mode in MODES:
		var clip := library.get_animation(StringName(mode))
		if clip.get_track_count() < 15 or clip.length <= 0.0:
			mount.free()
			return null
		for track in range(clip.get_track_count()):
			var track_path := String(clip.track_get_path(track))
			if not track_path.begins_with(expected_path) or rig.find_bone(track_path.trim_prefix(expected_path)) < 0:
				mount.free()
				return null
	mount.set_meta("preview_player", player)
	mount.set_meta("preview_rig", rig)
	mount.set_meta("reference_bounds", fit)
	mount.set_meta("source", SOURCE)
	sample(mount, "idle", 0.0)
	return mount

static func player_of(mount: Node3D) -> AnimationPlayer:
	return mount.get_meta("preview_player", null) as AnimationPlayer

static func sample(mount: Node3D, mode: String, fraction: float) -> void:
	var player := player_of(mount)
	if player == null or not player.has_animation(StringName(mode)):
		return
	var rig := mount.get_meta("preview_rig", null) as Skeleton3D
	if rig != null:
		reset_rest(rig)
	player.speed_scale = 0.0
	player.play(StringName(mode))
	player.seek(clampf(fraction, 0.0, 0.999) * player.get_animation(StringName(mode)).length, true)
	if rig != null:
		rig.force_update_all_bone_transforms()

static func play(mount: Node3D, mode: String) -> void:
	var player := player_of(mount)
	if player == null or not player.has_animation(StringName(mode)):
		return
	sample(mount, mode, 0.0)
	player.speed_scale = 1.0
