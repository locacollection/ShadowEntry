extends RefCounted
# Licensed artist-authored mesh and imported skeletal animation.
const MODEL := "res://assets/characters/licensed/soldier.glb"
const HEIGHT := 1.80
const CREDIT := "FREE [Military Soldier] RIGGED by BAMEN (CC BY 4.0); animations Quaternius (CC0) and 100STYLE: Ian Mason, Sebastian Starke, Taku Komura (CC BY 4.0); adapted via cktang88/3d-fps."
const SOURCE := "https://github.com/cktang88/3d-fps/blob/130ac2a5c856401ec36e7d35afcfefe40c5801f4/README.md"
const CLIPS := {"idle":"ready_idle","walk":"mocap_walk_F","walk_b":"mocap_walk_B","strafe_l":"mocap_walk_L","strafe_r":"mocap_walk_R"}
const Locomotion = preload("res://scripts/rendering/skeletal_locomotion.gd")
const CALIBRATION_SAMPLES := 16
const MaterialCache = preload("res://scripts/rendering/shared_furniture_scene.gd")
const CLOTH_NORMAL: Texture2D = preload("res://assets/environment/licensed/cotton_jersey_nor_gl_1k.jpg")
# The pinned artist model contains 11 separate named materials, not an
# image-textured uniform. Modify only known garment/equipment surfaces.
# Colors are original police art direction, not a real agency's uniform.
const POLICE_PALETTE := {
	"soldier_clothes": Color("#354558"),
	"soldier_fabric": Color("#46566a"),
	"soldier_armor": Color("#293441"),
	"soldier_elements": Color("#252e38"),
	"soldier_shoes": Color("#222932"),
	"soldier_boots": Color("#20262e"),
}
const FABRIC_SURFACES := ["soldier_clothes", "soldier_fabric"]
# Reuse the CC0 photographic 1K maps already downloaded and hashed by CI.
# No new downloads, generated patterns or additional texture files.
const TEXTILE_ROOT := "res://assets/environment/realistic/terrain/"
const FABRIC_MAPS := {
	"soldier_clothes": {"prefix": "furniture_cotton", "repeat": 5.0, "normal": 0.25},
	"soldier_fabric": {"prefix": "furniture_linen", "repeat": 4.0, "normal": 0.32},
}
static var textile_cache: Dictionary = {}
static var stride_cache: Dictionary = {}

static func animation_player(model: Node3D) -> AnimationPlayer:
	for node in model.find_children("*","AnimationPlayer",true,false):
		return node as AnimationPlayer
	return null

static func clip_for(player: AnimationPlayer, mode: String) -> StringName:
	var prefix := String(CLIPS.get(mode,"ready_idle"))
	for name_value in player.get_animation_list():
		if String(name_value).get_file().begins_with(prefix):
			return StringName(name_value)
	return &""

static func attach(parent: Node3D) -> Node3D:
	if not ResourceLoader.exists(MODEL):
		return null
	var scene := load(MODEL) as PackedScene
	if scene == null:
		return null
	var model := scene.instantiate() as Node3D
	if model == null:
		return null
	var wrapper := Node3D.new()
	wrapper.name = "LicensedCharacter"
	parent.add_child(wrapper)
	var pivot := Node3D.new()
	wrapper.add_child(pivot)
	pivot.add_child(model)
	var player := animation_player(wrapper)
	if player == null or model.find_children("*","Skeleton3D",true,false).is_empty():
		wrapper.free()
		return null
	for mode in CLIPS.keys():
		if clip_for(player,mode).is_empty():
			wrapper.free()
			return null
	# Source faces +Z; the game uses +X as the unrotated facing direction.
	pivot.rotation.y = PI * 0.5
	var bounds := AABB()
	var first := true
	for node in model.find_children("*","MeshInstance3D",true,false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var box: AABB = (wrapper.global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	if not bounds.has_volume() or not bounds.size.is_finite() or bounds.size.y < 0.8 or bounds.size.y > 3.0:
		push_warning("Rejected non-metre character bounds: %s" % str(bounds))
		wrapper.free()
		return null
	pivot.position = Vector3(-bounds.get_center().x,-bounds.position.y,-bounds.get_center().z)
	wrapper.scale = Vector3.ONE * HEIGHT / bounds.size.y
	wrapper.set_meta("source",SOURCE)
	wrapper.set_meta("credit",CREDIT)
	player.speed_scale = 0.0
	sample(wrapper,"idle",0.0)
	return wrapper

static func sample(model: Node3D, mode: String, fraction: float) -> void:
	var player := animation_player(model)
	if player == null:
		return
	var clip := clip_for(player,mode)
	if clip.is_empty():
		return
	# Always start from the imported scene's unmodified pose. Animation
	# tracks need not cover every bone; procedural IK and crossfades must
	# never become the starting pose of the next raw clip sample.
	var rig := skeleton(model)
	if is_instance_valid(rig):
		if not model.has_meta("imported_base_pose"):
			model.set_meta("imported_base_pose", capture_pose(rig))
		var base_pose: Array[Transform3D] = model.get_meta("imported_base_pose")
		if base_pose.size() == rig.get_bone_count():
			for index in range(base_pose.size()):
				rig.set_bone_pose(index, base_pose[index])
	if player.current_animation != clip:
		player.play(clip)
	var animation := player.get_animation(clip)
	player.seek(fposmod(fraction,1.0) * animation.length,true)
	# Resolve bone transforms before subsequent pose queries.
	if is_instance_valid(rig):
		rig.force_update_all_bone_transforms()

# Preserve the licensed texture maps, but reduce the polished-plastic
# appearance in the shared scene. Never mutate the imported resource.
static func apply_matte_materials(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		for surface in range(part.mesh.get_surface_count()):
			var source := part.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var material := source.duplicate() as StandardMaterial3D
			material.metallic = minf(material.metallic, 0.12)
			material.metallic_specular = minf(material.metallic_specular, 0.25)
			material.roughness = maxf(material.roughness, 0.82)
			# Embedded roughness/metal maps would multiply the scalar values.
			# Keep albedo and normals; prefer predictable matte response here.
			material.metallic_texture = null
			material.roughness_texture = null
			part.set_surface_override_material(surface, material)

# A distinct per-instance material, with the imported mesh and original
# material resources unchanged. Unknown names and skin retain their color.
# Load all channels as a set, then reuse the exact same texture resources
# on every actor. If a local developer lacks the optional downloaded
# maps, retain the previous cotton normal instead.
static func textile_maps(key: String) -> Dictionary:
	if textile_cache.has(key):
		return textile_cache[key]
	if not FABRIC_MAPS.has(key):
		return {}
	var profile: Dictionary = FABRIC_MAPS[key]
	var result: Dictionary = {}
	for channel in ["diff", "nor_gl", "rough"]:
		var path: String = TEXTILE_ROOT + String(profile["prefix"]) + "_" + String(channel) + ".jpg"
		if not ResourceLoader.exists(path, "Texture2D"):
			return {}
		var texture := load(path) as Texture2D
		if texture == null:
			return {}
		result[channel] = MaterialCache.mipmapped(texture, channel == "nor_gl")
	textile_cache[key] = result
	return result


static func police_material(source: StandardMaterial3D, source_name: String, has_tangents: bool, has_uv: bool = true) -> StandardMaterial3D:
	var material := source.duplicate() as StandardMaterial3D
	var key := source_name.to_lower()
	if POLICE_PALETTE.has(key):
		material.albedo_color = POLICE_PALETTE[key]
		material.metallic = 0.0
	if key in FABRIC_SURFACES and has_uv:
		# Color and roughness work without tangents; normal mapping does not.
		# Preserve any future artist-authored texture set and UV scale.
		if material.albedo_texture == null and material.normal_texture == null and material.roughness_texture == null:
			var maps := textile_maps(key)
			if not maps.is_empty():
				var profile: Dictionary = FABRIC_MAPS[key]
				material.albedo_texture = maps["diff"]
				material.roughness_texture = maps["rough"]
				material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
				material.roughness = 0.96
				var repeats: float = profile["repeat"]
				material.uv1_scale = Vector3(repeats, repeats, 1.0)
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				material.texture_repeat = true
				if has_tangents:
					material.normal_enabled = true
					material.normal_texture = maps["nor_gl"]
					material.normal_scale = float(profile["normal"])
			elif has_tangents:
				material.normal_enabled = true
				material.normal_texture = MaterialCache.mipmapped(CLOTH_NORMAL, true)
				material.normal_scale = 0.28
				material.uv1_scale = Vector3(5.0, 5.0, 1.0)
	return material


static func apply_police_materials(model: Node3D) -> int:
	var changed := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var mesh := part.mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in range(mesh.get_surface_count()):
			var source := part.get_active_material(surface) as StandardMaterial3D
			var authored := mesh.surface_get_material(surface)
			if source == null or authored == null or not POLICE_PALETTE.has(authored.resource_name.to_lower()):
				continue
			var format := mesh.surface_get_format(surface)
			var has_uv := bool(format & Mesh.ARRAY_FORMAT_TEX_UV)
			var supports_normal := bool(format & Mesh.ARRAY_FORMAT_TANGENT) and has_uv
			part.set_surface_override_material(surface, police_material(source, authored.resource_name, supports_normal, has_uv))
			changed += 1
	return changed


static func skeleton(model: Node3D) -> Skeleton3D:
	for node in model.find_children("*", "Skeleton3D", true, false):
		return node as Skeleton3D
	return null

static func capture_pose(rig: Skeleton3D) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for index in range(rig.get_bone_count()):
		result.append(rig.get_bone_pose(index))
	return result

static func blend_pose(rig: Skeleton3D, previous: Array[Transform3D], amount: float) -> void:
	if previous.size() != rig.get_bone_count():
		return
	for index in range(rig.get_bone_count()):
		var destination := rig.get_bone_pose(index)
		rig.set_bone_pose(index, previous[index].interpolate_with(destination, clampf(amount, 0.0, 1.0)))
	rig.force_update_all_bone_transforms()


static func foot_bone(rig: Skeleton3D, side: String) -> int:
	for i in range(rig.get_bone_count()):
		var normalized := String(rig.get_bone_name(i)).to_lower().replace(":", "").replace("_", "").replace(" ", "")
		if normalized.ends_with(side + "foot"):
			return i
	return -1


# Sample the imported motion once per application, in model-local metres.
# The wrapper's fixed height normalization is included, and map rotation
# is cancelled. No vertex baking or continuous CPU skinning is involved.
static func calibrate_strides(model: Node3D) -> Dictionary:
	if not stride_cache.is_empty():
		return stride_cache
	var rig := skeleton(model)
	if rig == null:
		return {}
	var left := foot_bone(rig, "left")
	var right := foot_bone(rig, "right")
	if left < 0 or right < 0:
		return {}
	var to_model := model.global_transform.affine_inverse() * rig.global_transform
	# The wrapper's uniform normalization is not part of its local frame.
	var scale_factor := model.scale.x
	for mode in ["walk", "walk_b", "strafe_l", "strafe_r"]:
		var axis_2d: Vector2 = Locomotion.DIRECTIONS[mode]
		var axis := Vector3(axis_2d.x, 0.0, axis_2d.y)
		var lateral := Vector3(-axis.z, 0.0, axis.x)
		var min_l := INF
		var max_l := -INF
		var min_r := INF
		var max_r := -INF
		var width := 0.0
		var min_left_y := INF
		var min_right_y := INF
		for i in range(CALIBRATION_SAMPLES):
			sample(model, mode, float(i) / float(CALIBRATION_SAMPLES))
			var l := (to_model * rig.get_bone_global_pose(left).origin) * scale_factor
			var r := (to_model * rig.get_bone_global_pose(right).origin) * scale_factor
			min_l = minf(min_l, l.dot(axis))
			max_l = maxf(max_l, l.dot(axis))
			min_r = minf(min_r, r.dot(axis))
			max_r = maxf(max_r, r.dot(axis))
			width = maxf(width, absf((l - r).dot(lateral)))
			min_left_y = minf(min_left_y, l.y)
			min_right_y = minf(min_right_y, r.y)
		var cycle := Locomotion.estimate_cycle(max_l - min_l, max_r - min_r)
		stride_cache[mode] = {"cycle": cycle, "max_lateral_span": width, "left_span": max_l - min_l, "right_span": max_r - min_r, "left_min_y": min_left_y, "right_min_y": min_right_y}
	sample(model, "idle", 0.0)
	print("F3_STRIDE_CALIBRATION ", stride_cache)
	return stride_cache
