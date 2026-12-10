extends Node
# Original articulated 3D character, rendered through an off-axis perspective
# camera aligned to the overhead map. Physics remains on the 2D ground plane.
# Keep the established mobile GPU budget; perspective is independent of raster resolution.
const RESOLUTION := Vector2i(192, 192)
const PERSPECTIVE_EXTENT_METERS := 2.8
const PROJECTION_ANCHOR_HEIGHT := 0.90
const PROJECTION_NEAR := 0.1
const WorldScale = preload("res://scripts/world/world_scale.gd")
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


func _material(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.84
		m.metallic = 0.03
		materials[color] = m
	return materials[color]


func _part(parent: Node3D, name_value: String, at: Vector3, dimensions: Vector3, color: Color, rounded: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name_value
	if rounded:
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 12
		mesh.rings = 6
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


func _leg(parent: Node3D, side: float, color: Color, boots: Color) -> Node3D:
	var leg := _pivot(parent, "LeftLeg" if side < 0.0 else "RightLeg", Vector3(0.0, 0.0, side * 0.115))
	_part(leg, "Thigh", Vector3(0.0, 0.69, 0.0), Vector3(0.22, 0.38, 0.19), color, true)
	_part(leg, "Shin", Vector3(0.01, 0.36, 0.0), Vector3(0.18, 0.42, 0.16), color, true)
	_part(leg, "KneePanel", Vector3(0.075, 0.48, 0.0), Vector3(0.075, 0.14, 0.16), boots, true)
	_part(leg, "Boot", Vector3(0.055, 0.10, 0.0), Vector3(0.31, 0.20, 0.18), boots, true)
	_part(leg, "Sole", Vector3(0.055, 0.035, 0.0), Vector3(0.30, 0.055, 0.18), Color("#151c22"))
	return leg


func build() -> void:
	if is_instance_valid(viewport):
		return
	viewport = SubViewport.new()
	viewport.name = "CharacterViewport"
	viewport.size = RESOLUTION
	viewport.own_world_3d = true
	viewport.transparent_bg = true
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
	environment.ambient_light_energy = 0.68
	camera.environment = environment
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-55, -35, 0)
	key.light_color = Color("#fff3e3")
	key.light_energy = 0.95
	key.shadow_enabled = false
	world.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-48, 125, 0)
	fill.light_color = Color("#adcae7")
	fill.light_energy = 0.32
	fill.shadow_enabled = false
	world.add_child(fill)
	var cloth := Color("#354b60")
	var dark := Color("#263641")
	var armor := Color("#48515a")
	var boots := Color("#202a31")
	lower = _pivot(world, "LowerBody", Vector3.ZERO)
	left_leg = _leg(lower, -1.0, cloth, boots)
	right_leg = _leg(lower, 1.0, cloth, boots)
	upper = _pivot(world, "UpperBody", Vector3.ZERO)
	_part(upper, "Waist", Vector3(-0.01, 0.91, 0), Vector3(0.28, 0.22, 0.38), dark, true)
	_part(upper, "Torso", Vector3(-0.025, 1.16, 0), Vector3(0.32, 0.54, 0.48), cloth, true)
	_part(upper, "FrontVest", Vector3(0.105, 1.17, 0), Vector3(0.14, 0.42, 0.42), armor, true)
	_part(upper, "BackPanel", Vector3(-0.155, 1.18, 0), Vector3(0.13, 0.42, 0.40), armor, true)
	_part(upper, "UtilityPack", Vector3(-0.20, 1.23, 0), Vector3(0.16, 0.31, 0.30), dark, true)
	_part(upper, "PackTop", Vector3(-0.20, 1.39, 0), Vector3(0.14, 0.035, 0.27), armor)
	_part(upper, "Belt", Vector3(0.0, 0.96, 0), Vector3(0.32, 0.075, 0.39), boots)
	for side in [-1.0, 1.0]:
		var z := float(side)
		# Joint pivots retain the original bind geometry; only rotation changes.
		var shoulder_origin := Vector3(-0.025, 1.36, z * 0.255)
		var elbow_origin := Vector3(0.035, 1.045, z * 0.28)
		var shoulder := _pivot(upper, "ShoulderJointL" if z < 0.0 else "ShoulderJointR", shoulder_origin)
		var elbow := _pivot(shoulder, "ElbowJoint", elbow_origin - shoulder_origin)
		_part(upper, "Shoulder", shoulder_origin, Vector3(0.25, 0.22, 0.22), cloth, true)
		_part(shoulder, "Arm", Vector3(0.01, 1.18, z * 0.28) - shoulder_origin, Vector3(0.20, 0.37, 0.18), cloth, true)
		_part(elbow, "Forearm", Vector3(0.15, 1.08, z * 0.25) - elbow_origin, Vector3(0.29, 0.15, 0.16), cloth, true)
		_part(elbow, "Glove", Vector3(0.27, 1.09, z * 0.22) - elbow_origin, Vector3(0.14, 0.13, 0.13), boots, true)
		_part(upper, "ShoulderPatch", Vector3(-0.025, 1.445, z * 0.255), Vector3(0.12, 0.025, 0.09), Color("#7d94a6"))
		arm_joints.append({"shoulder": shoulder, "elbow": elbow, "side": z})
		_part(upper, "Pouch", Vector3(0.17, 1.05, z * 0.12), Vector3(0.12, 0.15, 0.13), dark)
		_part(upper, "EarProtection", Vector3(0.02, 1.59, z * 0.15), Vector3(0.13, 0.15, 0.065), dark, true)
		_part(upper, "VestStrap", Vector3(-0.035, 1.405, z * 0.125), Vector3(0.24, 0.035, 0.055), dark)
	_part(upper, "Neck", Vector3(0.02, 1.43, 0), Vector3(0.16, 0.19, 0.17), dark, true)
	_part(upper, "Face", Vector3(0.052, 1.58, 0), Vector3(0.23, 0.29, 0.22), Color("#b7a18f"), true)
	_part(upper, "Helmet", Vector3(0.01, 1.665, 0), Vector3(0.33, 0.27, 0.32), Color("#59656e"), true)
	_part(upper, "HelmetRim", Vector3(0.045, 1.6, 0), Vector3(0.36, 0.085, 0.335), Color("#2b3944"), true)
	_part(upper, "Visor", Vector3(0.166, 1.59, 0), Vector3(0.055, 0.10, 0.21), Color("#35404a"), true)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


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
	_apply_compact_pose(compact)
	upper.rotation.y = yaw
	lower.rotation.y = yaw
	upper.position.y = bob_value
	left_leg.position = Vector3(offset_l.x * (1.0 - compact * 0.4), lift_l, -0.115 + offset_l.y * (1.0 - compact * 0.4))
	right_leg.position = Vector3(offset_r.x * (1.0 - compact * 0.4), lift_r, 0.115 + offset_r.y * (1.0 - compact * 0.4))
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func texture() -> Texture2D:
	return viewport.get_texture() if is_instance_valid(viewport) else null
