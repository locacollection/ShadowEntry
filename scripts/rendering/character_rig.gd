extends Node
# Original articulated 3D character, rendered through an off-axis perspective
# camera aligned to the overhead map. Physics remains on the 2D ground plane.
# Keep the established mobile GPU budget; perspective is independent of raster resolution.
const RESOLUTION := Vector2i(320, 320)
const PERSPECTIVE_EXTENT_METERS := 2.8
const PROJECTION_ANCHOR_HEIGHT := 0.90
const PROJECTION_NEAR := 0.1
const WorldScale = preload("res://scripts/world/world_scale.gd")
const MaterialCache = preload("res://scripts/rendering/shared_furniture_scene.gd")
const OperatorMeshLibrary = preload("res://scripts/rendering/operator_mesh_library.gd")
const LicensedCharacter = preload("res://scripts/assets/licensed_character.gd")
# A1.1 loaded successfully but rendered invisible on Android build 208.
# Enable live skeletal rendering only after a real GPU visual regression check.
# The licensed asset remains available in the asset browser for diagnosis.
const ENABLE_EXPERIMENTAL_SKELETAL_GAMEPLAY := false
var imported_character: Node3D
const CLOTH_NORMAL: Texture2D = preload("res://assets/environment/licensed/cotton_jersey_nor_gl_1k.jpg")
const ORTHO_SIZE := WorldScale.OPERATOR_ORTHO_METERS
const CAMERA_POSITION := Vector3(0.0, 4.0, 0.28)
const CAMERA_TARGET := Vector3(0.0, 0.87, 0.0)
var viewport: SubViewport
var view_camera: Camera3D
var last_view := Vector3(INF, INF, INF)
var projected_center := Vector2.ZERO
var perspective_active := false
var upper: Node3D
var lower: Node3D
var left_leg: Node3D
var right_leg: Node3D
var last_pose: Array = []
var materials: Dictionary = {}
var arm_joints: Array[Dictionary] = []
var leg_joints: Array[Dictionary] = []
const THIGH_LENGTH := 0.425
const SHIN_LENGTH := 0.405
const HIP_HEIGHT := 0.89
const ANKLE_HEIGHT := 0.11
const DEPTH_BOX_LIMIT := 96
const BODY_DEPTH_CODE := """
shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform vec4 cloth_color : source_color = vec4(0.3, 0.35, 0.4, 1.0);
uniform sampler2D cloth_weave : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float weave_strength = 0.0;
uniform float surface_roughness = 0.88;
uniform float surface_metallic = 0.02;
uniform int depth_count = 0;
uniform vec4 depth_boxes[96];
uniform vec4 depth_heights[96];
uniform vec3 eye_position = vec3(0.0, 5.0, 0.0);
varying vec3 local_world;

void vertex() {
	local_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

bool blocked(vec3 ray, vec4 box, vec2 heights) {
	// Intersect camera-to-surface segment, not camera-to-ground.
	float lo = 0.0;
	float hi = 0.9999;
	if (abs(ray.y) < 0.00001) {
		if (eye_position.y < heights.x || eye_position.y > heights.y) { return false; }
	} else {
		float t0 = (heights.x - eye_position.y) / ray.y;
		float t1 = (heights.y - eye_position.y) / ray.y;
		lo = max(lo, min(t0, t1));
		hi = min(hi, max(t0, t1));
	}
	if (abs(ray.x) < 0.00001) {
		if (eye_position.x < box.x || eye_position.x > box.z) { return false; }
	} else {
		float t0 = (box.x - eye_position.x) / ray.x;
		float t1 = (box.z - eye_position.x) / ray.x;
		lo = max(lo, min(t0, t1));
		hi = min(hi, max(t0, t1));
	}
	if (abs(ray.z) < 0.00001) {
		if (eye_position.z < box.y || eye_position.z > box.w) { return false; }
	} else {
		float t0 = (box.y - eye_position.z) / ray.z;
		float t1 = (box.w - eye_position.z) / ray.z;
		lo = max(lo, min(t0, t1));
		hi = min(hi, max(t0, t1));
	}
	return lo <= hi;
}

void fragment() {
	vec3 ray = local_world - eye_position;
	for (int i = 0; i < 96; i++) {
		if (i >= depth_count) { break; }
		if (blocked(ray, depth_boxes[i], depth_heights[i].xy)) { discard; }
	}
	ALBEDO = cloth_color.rgb;
	if (weave_strength > 0.0) {
		NORMAL_MAP = texture(cloth_weave, UV * 2.0).rgb;
		NORMAL_MAP_DEPTH = weave_strength;
	}
	ROUGHNESS = surface_roughness;
	METALLIC = surface_metallic;
}
"""
static var body_depth_shader: Shader
var last_depth_boxes := PackedVector4Array()
var last_depth_eye := Vector3(INF, INF, INF)
var last_depth_count := -1
var last_depth_heights := PackedVector4Array()


func _material(color: Color) -> ShaderMaterial:
	if not materials.has(color):
		if body_depth_shader == null:
			body_depth_shader = Shader.new()
			body_depth_shader.code = BODY_DEPTH_CODE
		var m := ShaderMaterial.new()
		m.shader = body_depth_shader
		m.set_shader_parameter("cloth_color", color)
		m.set_shader_parameter("cloth_weave", MaterialCache.mipmapped(CLOTH_NORMAL, true))
		var woven := color == Color("#343e49") or color == Color("#242d34") or color == Color("#454b49")
		m.set_shader_parameter("weave_strength", 0.18 if woven else 0.0)
		# Coated helmet, polymer protection and rubber are dielectrics.
		# Keep the fabric matte instead of giving the uniform a metal sheen.
		var hard_shell := color == Color("#545c58") or color == Color("#35404a")
		var rubber := color == Color("#202a31") or color == Color("#151c22")
		var roughness := 0.63 if hard_shell else (0.76 if rubber else 0.88)
		m.set_shader_parameter("surface_roughness", roughness)
		m.set_shader_parameter("surface_metallic", 0.0)
		materials[color] = m
	return materials[color]


# World-space boxes and independent vertical intervals are in map units.
# Convert them to the character viewport's metre coordinates before the
# fragment shader intersects the camera-to-body segment.
func update_scene_depth(boxes: PackedVector4Array, heights: PackedVector4Array, actor_origin: Vector2) -> void:
	if not perspective_active or not is_instance_valid(view_camera):
		return
	var count := mini(mini(boxes.size(), heights.size()), DEPTH_BOX_LIMIT)
	var local_boxes := PackedVector4Array()
	var local_heights := PackedVector4Array()
	for i in range(count):
		var b := boxes[i]
		local_boxes.append(Vector4(b.x - actor_origin.x, b.y - actor_origin.y, b.z - actor_origin.x, b.w - actor_origin.y) / WorldScale.UNITS_PER_METER)
		local_heights.append(heights[i] / WorldScale.UNITS_PER_METER)
	local_boxes.resize(DEPTH_BOX_LIMIT)
	local_heights.resize(DEPTH_BOX_LIMIT)
	var eye := view_camera.position
	if local_boxes == last_depth_boxes and local_heights == last_depth_heights and count == last_depth_count and eye == last_depth_eye:
		return
	for value in materials.values():
		var m: ShaderMaterial = value
		m.set_shader_parameter("depth_boxes", local_boxes)
		m.set_shader_parameter("depth_heights", local_heights)
		m.set_shader_parameter("depth_count", count)
		m.set_shader_parameter("eye_position", eye)
	last_depth_boxes = local_boxes
	last_depth_heights = local_heights
	last_depth_count = count
	last_depth_eye = eye
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _part(parent: Node3D, name_value: String, at: Vector3, dimensions: Vector3, color: Color, rounded: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name_value
	if OperatorMeshLibrary.has_profile(name_value):
		node.mesh = OperatorMeshLibrary.mesh_for(name_value)
		node.scale = dimensions
	elif rounded:
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 24
		mesh.rings = 12
		node.mesh = mesh
		node.scale = dimensions
	else:
		var mesh := BoxMesh.new()
		mesh.size = dimensions
		node.mesh = mesh
	node.material_override = _material(color)
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _pivot(parent: Node3D, name_value: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = name_value
	n.position = at
	parent.add_child(n)
	return n


# Solve a two-segment leg in the actor's local frame. Hip stays attached
# to pelvis; the ankle follows actual movement, not the planned route.
static func solve_leg(hip: Vector3, desired_ankle: Vector3) -> Dictionary:
	var delta := desired_ankle - hip
	var distance := clampf(delta.length(), absf(THIGH_LENGTH - SHIN_LENGTH) + 0.001, THIGH_LENGTH + SHIN_LENGTH - 0.001)
	var axis := delta.normalized() if delta.length_squared() > 0.000001 else Vector3.DOWN
	var bend := Vector3.RIGHT - axis * axis.dot(Vector3.RIGHT)
	if bend.length_squared() < 0.000001:
		bend = Vector3.BACK - axis * axis.dot(Vector3.BACK)
	bend = bend.normalized()
	var along := (THIGH_LENGTH * THIGH_LENGTH - SHIN_LENGTH * SHIN_LENGTH + distance * distance) / (2.0 * distance)
	var out := sqrt(maxf(0.0, THIGH_LENGTH * THIGH_LENGTH - along * along))
	return {"knee": hip + axis * along + bend * out, "ankle": hip + axis * distance}

func _leg(parent: Node3D, side: float, color: Color, boots: Color) -> Node3D:
	var leg := _pivot(parent, "LeftLeg" if side < 0.0 else "RightLeg", Vector3(0.0, 0.0, side * 0.115))
	var hip := _pivot(leg, "HipJoint", Vector3(0, HIP_HEIGHT, 0))
	var knee := _pivot(leg, "KneeJoint", Vector3(0, HIP_HEIGHT - THIGH_LENGTH, 0))
	var foot := _pivot(leg, "AnkleJoint", Vector3(0, ANKLE_HEIGHT, 0))
	_part(hip, "Thigh", Vector3(0, -THIGH_LENGTH * 0.5, 0), Vector3(0.188, THIGH_LENGTH + 0.045, 0.17), color, true)
	_part(hip, "TrouserSeam", Vector3(0.008, -THIGH_LENGTH * 0.47, side * 0.082), Vector3(0.025, 0.24, 0.009), Color("#48535b"), true)
	_part(knee, "Shin", Vector3(0, -SHIN_LENGTH * 0.48, 0), Vector3(0.148, SHIN_LENGTH + 0.035, 0.145), color, true)
	_part(knee, "KneePanel", Vector3(0.074, -0.02, 0), Vector3(0.072, 0.13, 0.15), boots, true)
	_part(foot, "Boot", Vector3(0.055, -0.01, 0), Vector3(0.29, 0.18, 0.17), boots, true)
	_part(foot, "Sole", Vector3(0.055, -0.083, 0), Vector3(0.28, 0.05, 0.17), Color("#151c22"))
	_part(foot, "AnkleCuff", Vector3(0.01, 0.085, 0), Vector3(0.145, 0.075, 0.145), color, true)
	leg_joints.append({"hip": hip, "knee": knee, "foot": foot, "side": side})
	return leg

func _pose_leg(joint: Dictionary, offset: Vector2, lift: float, bob: float, compact: float) -> void:
	var hip: Node3D = joint["hip"]
	var knee: Node3D = joint["knee"]
	var foot: Node3D = joint["foot"]
	var step := offset * (1.0 - compact * 0.4)
	var hip_point := Vector3(0, HIP_HEIGHT + bob, 0)
	var ankle_target := Vector3(step.x, ANKLE_HEIGHT + lift, step.y)
	var solved := solve_leg(hip_point, ankle_target)
	var knee_point: Vector3 = solved["knee"]
	var ankle_point: Vector3 = solved["ankle"]
	hip.position = hip_point
	knee.position = knee_point
	foot.position = ankle_point
	hip.quaternion = Quaternion(Vector3.DOWN, (knee_point - hip_point).normalized())
	knee.quaternion = Quaternion(Vector3.DOWN, (ankle_point - knee_point).normalized())


func build() -> void:
	if is_instance_valid(viewport):
		return
	viewport = SubViewport.new()
	viewport.name = "CharacterViewport"
	viewport.size = RESOLUTION
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var camera := Camera3D.new()
	view_camera = camera
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = ORTHO_SIZE
	camera.position = CAMERA_POSITION
	world.add_child(camera)
	camera.look_at(CAMERA_TARGET, Vector3.UP)
	camera.current = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#b9c9d8")
	environment.ambient_light_energy = 0.48
	camera.environment = environment
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-55, -35, 0)
	key.light_color = Color("#fff3e3")
	key.light_energy = 0.85
	key.shadow_enabled = false
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-48, 125, 0)
	fill.light_color = Color("#adcae7")
	fill.light_energy = 0.23
	fill.shadow_enabled = false
	world.add_child(fill)
	build_world_body(world)
	# Keep the last device-verified gameplay rig until skeletal rendering passes
	# a real visual check. Successful scene import alone is not sufficient.
	if ENABLE_EXPERIMENTAL_SKELETAL_GAMEPLAY:
		imported_character = LicensedCharacter.attach(world)
		if imported_character != null:
			_apply_imported_materials()
			upper.hide()
			lower.hide()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func build_world_body(world: Node3D) -> void:
	if is_instance_valid(upper):
		return
	var cloth := Color("#343e49")
	var dark := Color("#242d34")
	var armor := Color("#454b49")
	var boots := Color("#202a31")
	lower = _pivot(world, "LowerBody", Vector3.ZERO)
	left_leg = _leg(lower, -1.0, cloth, boots)
	right_leg = _leg(lower, 1.0, cloth, boots)
	upper = _pivot(world, "UpperBody", Vector3.ZERO)
	_part(upper, "Waist", Vector3(-0.01, 0.91, 0), Vector3(0.28, 0.22, 0.38), dark, true)
	_part(upper, "Torso", Vector3(-0.025, 1.16, 0), Vector3(0.29, 0.54, 0.43), cloth, true)
	_part(upper, "FrontVest", Vector3(0.105, 1.17, 0), Vector3(0.12, 0.40, 0.38), armor, true)
	_part(upper, "BackPanel", Vector3(-0.155, 1.18, 0), Vector3(0.12, 0.40, 0.37), armor, true)
	_part(upper, "UtilityPack", Vector3(-0.20, 1.23, 0), Vector3(0.16, 0.31, 0.30), dark, true)
	_part(upper, "PackTop", Vector3(-0.20, 1.39, 0), Vector3(0.14, 0.035, 0.27), armor)
	_part(upper, "Belt", Vector3(0.0, 0.96, 0), Vector3(0.32, 0.075, 0.39), boots)
	for side in [-1.0, 1.0]:
		var z := float(side)
		# Joint pivots retain the original bind geometry; only rotation changes.
		var shoulder_origin := Vector3(-0.025, 1.36, z * 0.225)
		var elbow_origin := Vector3(0.035, 1.045, z * 0.25)
		var shoulder := _pivot(upper, "ShoulderJointL" if z < 0.0 else "ShoulderJointR", shoulder_origin)
		var elbow := _pivot(shoulder, "ElbowJoint", elbow_origin - shoulder_origin)
		_part(upper, "Shoulder", shoulder_origin, Vector3(0.165, 0.205, 0.155), cloth, true)
		_part(shoulder, "Arm", Vector3(0.01, 1.18, z * 0.28) - shoulder_origin, Vector3(0.165, 0.37, 0.155), cloth, true)
		_part(elbow, "Forearm", Vector3(0.15, 1.08, z * 0.25) - elbow_origin, Vector3(0.29, 0.125, 0.135), cloth, true)
		_part(elbow, "Glove", Vector3(0.27, 1.09, z * 0.22) - elbow_origin, Vector3(0.14, 0.13, 0.13), boots, true)
		_part(upper, "ShoulderPatch", Vector3(-0.025, 1.445, z * 0.255), Vector3(0.09, 0.018, 0.06), Color("#657078"))
		arm_joints.append({"shoulder": shoulder, "elbow": elbow, "side": z})
		_part(upper, "Pouch", Vector3(0.17, 1.05, z * 0.12), Vector3(0.12, 0.15, 0.13), dark)
		_part(upper, "EarProtection", Vector3(0.02, 1.59, z * 0.15), Vector3(0.13, 0.15, 0.065), dark, true)
		_part(upper, "VestStrap", Vector3(-0.035, 1.405, z * 0.125), Vector3(0.24, 0.035, 0.055), dark)
	_part(upper, "Neck", Vector3(0.02, 1.43, 0), Vector3(0.16, 0.19, 0.17), dark, true)
	_part(upper, "Face", Vector3(0.052, 1.58, 0), Vector3(0.22, 0.28, 0.205), Color("#b7a18f"), true)
	_part(upper, "Helmet", Vector3(0.01, 1.665, 0), Vector3(0.265, 0.24, 0.255), Color("#545c58"), true)
	_part(upper, "HelmetRim", Vector3(0.045, 1.6, 0), Vector3(0.285, 0.055, 0.27), Color("#2b3944"), true)
	_part(upper, "Visor", Vector3(0.166, 1.59, 0), Vector3(0.055, 0.10, 0.21), Color("#35404a"), true)
	# Small silhouette details are geometry, not a flat top-facing decal.
	_part(upper, "HelmetCenterStrip", Vector3(0.0, 1.783, 0), Vector3(0.15, 0.013, 0.045), dark, true)
	for side in [-1.0, 1.0]:
		var z := float(side)
		_part(upper, "HelmetSideRail", Vector3(-0.022, 1.664, z * 0.119), Vector3(0.14, 0.033, 0.021), dark, true)
		_part(upper, "HelmetFastener", Vector3(0.041, 1.668, z * 0.130), Vector3(0.017, 0.017, 0.009), Color("#657078"), true)
	_part(upper, "PackPanel", Vector3(-0.26, 1.25, 0), Vector3(0.075, 0.25, 0.26), armor, true)
	_part(upper, "PackZipper", Vector3(-0.298, 1.25, 0), Vector3(0.009, 0.19, 0.012), dark, true)
	_part(upper, "PackHandle", Vector3(-0.205, 1.414, 0), Vector3(0.035, 0.025, 0.085), dark, true)
	_part(upper, "PoliceBackPatch", Vector3(-0.303, 1.32, 0), Vector3(0.010, 0.045, 0.17), Color("#87949a"))
	for band in [1.12, 1.20, 1.28]:
		_part(upper, "VestWebbing", Vector3(0.169, float(band), 0), Vector3(0.014, 0.025, 0.28), dark)
	for side in [-1.0, 1.0]:
		var z := float(side)
		_part(upper, "PackWebbing", Vector3(-0.30, 1.28, z * 0.085), Vector3(0.02, 0.22, 0.035), dark, true)
		_part(upper, "BeltPouch", Vector3(-0.04, 0.94, z * 0.22), Vector3(0.13, 0.13, 0.085), armor, true)
		_part(upper, "PouchFlap", Vector3(-0.03, 1.003, z * 0.22), Vector3(0.125, 0.020, 0.082), dark, true)
	for joint in leg_joints:
		_pose_leg(joint, Vector2.ZERO, 0.0, 0.0, 0.0)


func _apply_imported_materials() -> void:
	# Existing scene-depth shader is retained for each imported surface.
	# This source rig has material factors, not photographic texture maps.
	for node in imported_character.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in range(mesh_node.mesh.get_surface_count()):
			var source := mesh_node.get_active_material(i) as StandardMaterial3D
			if source == null:
				continue
			var original := _material(source.albedo_color)
			var imported := original.duplicate() as ShaderMaterial
			imported.set_shader_parameter("surface_roughness", source.roughness)
			imported.set_shader_parameter("surface_metallic", source.metallic)
			var hint := source.resource_name.to_lower()
			if hint.contains("cloth") or hint.contains("fabric"):
				imported.set_shader_parameter("weave_strength", 0.18)
			materials["licensed_" + str(mesh_node.get_instance_id()) + "_" + str(i)] = imported
			mesh_node.set_surface_override_material(i, imported)


# A crop of the same conceptual overhead camera used to project wall height.
# The camera looks straight down with an asymmetric frustum, so the view
# changes with relative position, yet ground scale and input remain stable.
func update_view(optical_origin: Vector2, actor_origin: Vector2, wall_height: float, height_ratio: float) -> void:
	if not is_instance_valid(view_camera) or not is_instance_valid(viewport):
		return
	var height_m := wall_height / WorldScale.UNITS_PER_METER / maxf(height_ratio, 0.001)
	var relative := (optical_origin - actor_origin) / WorldScale.UNITS_PER_METER
	var view := Vector3(relative.x, height_m, relative.y)
	if perspective_active and view.distance_squared_to(last_view) < 0.00000025:
		return
	last_view = view
	perspective_active = true
	# The frustum crop is centered at torso height to avoid clipping the
	# mesh as its head and boots shift in opposite directions.
	var anchor_distance := maxf(height_m - PROJECTION_ANCHOR_HEIGHT, 0.1)
	var near_offset := Vector2(-relative.x, relative.y) * PROJECTION_NEAR / anchor_distance
	var near_size := PERSPECTIVE_EXTENT_METERS * PROJECTION_NEAR / height_m
	view_camera.position = view
	view_camera.look_at(view + Vector3.DOWN, Vector3(0, 0, -1))
	view_camera.set_frustum(near_size, near_offset, PROJECTION_NEAR, height_m + 10.0)
	# The crop center in the map's height-zero coordinate system.
	projected_center = -relative * WorldScale.UNITS_PER_METER * PROJECTION_ANCHOR_HEIGHT / anchor_distance
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func composite_bounds() -> Rect2:
	var extent := (PERSPECTIVE_EXTENT_METERS if perspective_active else ORTHO_SIZE) * WorldScale.UNITS_PER_METER
	return Rect2(projected_center - Vector2.ONE * extent * 0.5, Vector2.ONE * extent)


func _apply_compact_pose(amount: float) -> void:
	# Keep body, helmet, limb meshes, and all joint scales constant.
	# Fold the existing abstract arms through their fixed shoulder/elbow pivots.
	var blend := clampf(amount, 0.0, 1.0)
	for joint in arm_joints:
		var shoulder: Node3D = joint["shoulder"]
		var elbow: Node3D = joint["elbow"]
		var side: float = joint["side"]
		shoulder.rotation = Vector3(side * 0.30, 0.0, -0.18) * blend
		elbow.rotation = Vector3(0.0, side * 0.72, 0.48) * blend


func update_pose(facing: Vector2, gait, visible_on_floor: bool, compact: float = 0.0) -> void:
	if not is_instance_valid(viewport):
		return
	if not visible_on_floor:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		last_pose.clear()
		return
	var yaw := -facing.angle()
	var offset_l: Vector2 = gait.foot_offset(-1.0).rotated(-facing.angle())
	var offset_r: Vector2 = gait.foot_offset(1.0).rotated(-facing.angle())
	var lift_l: float = gait.foot_lift(-1.0)
	var lift_r: float = gait.foot_lift(1.0)
	var bob_value: float = gait.bob()
	var pose := [yaw, offset_l, offset_r, lift_l, lift_r, bob_value, compact]
	if pose == last_pose:
		return
	last_pose = pose
	if is_instance_valid(imported_character):
		imported_character.rotation.y = yaw
		var fraction: float = gait.idle_phase / TAU if gait.mode == "idle" else gait.phase / TAU
		LicensedCharacter.sample(imported_character, gait.mode, fraction)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	pose_world_body(facing, gait, compact)

	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func pose_world_body(facing: Vector2, gait, compact: float = 0.0) -> void:
	if not is_instance_valid(upper):
		return
	var yaw := -facing.angle()
	var offset_l: Vector2 = gait.foot_offset(-1.0).rotated(-facing.angle())
	var offset_r: Vector2 = gait.foot_offset(1.0).rotated(-facing.angle())
	var lift_l: float = gait.foot_lift(-1.0)
	var lift_r: float = gait.foot_lift(1.0)
	var bob_value: float = gait.bob()
	_apply_compact_pose(compact)
	upper.rotation.y = yaw
	lower.rotation.y = yaw
	upper.position.y = bob_value
	upper.rotation.z = -0.025 * gait.blend * cos(gait.phase)
	for joint in leg_joints:
		var left: bool = float(joint["side"]) < 0.0
		_pose_leg(joint, offset_l if left else offset_r, lift_l if left else lift_r, bob_value, compact)


func texture() -> Texture2D:
	return viewport.get_texture() if is_instance_valid(viewport) else null
