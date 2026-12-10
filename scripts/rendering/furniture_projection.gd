extends Node
# Imported CC0 Kenney meshes, projected through the shared overhead camera.
# Re-render only when the visible camera-relative view changes.
signal projection_ready
const MODEL: PackedScene = preload("res://assets/environment/licensed/kenney_table.glb")
const COFFEE: PackedScene = preload("res://assets/environment/licensed/kenney_coffee_table.glb")
const BED: PackedScene = preload("res://assets/environment/licensed/kenney_bed.glb")
const SOFA: PackedScene = preload("res://assets/environment/licensed/kenney_sofa.glb")
const CABINET: PackedScene = preload("res://assets/environment/licensed/kenney_cabinet.glb")
const WOOD: Texture2D = preload("res://assets/environment/licensed/wood_floor_worn.jpg")
const RESOLUTION := Vector2i(192, 128)
const CAMERA_SIZE := 1.0
const TARGET_SIZE := Vector3(1.45, 0.68, 0.90)
var viewport: SubViewport
var image_ready := false
var source_scene: PackedScene = MODEL
var target_size := TARGET_SIZE
var turn := 0.0
var wood_override := true
var prop_id := ""
var view_camera: Camera3D
var last_view := Vector3(INF, INF, INF)
var projected_bounds := Rect2()
const NEAR := 0.1


static func fit_scale(bounds: AABB, target: Vector3 = TARGET_SIZE) -> Vector3:
	return target / Vector3(maxf(bounds.size.x, 0.001), maxf(bounds.size.y, 0.001), maxf(bounds.size.z, 0.001))


static func source_for(id: String) -> PackedScene:
	match id:
		"DiningTable": return MODEL
		"CoffeeTable": return COFFEE
		"Bed": return BED
		"Sofa": return SOFA
		"Cabinet", "BedroomCabinet": return CABINET
		_: return null


func configure(id: String, footprint: Vector2) -> void:
	prop_id = id
	source_scene = source_for(id)
	var height := 0.72
	match id:
		"CoffeeTable": height = 0.45
		"Bed": height = 0.60
		"Sofa":
			height = 0.85
			turn = PI * 0.5
		"Cabinet", "BedroomCabinet": height = 0.75
	target_size = Vector3(footprint.x / 80.0, height, footprint.y / 80.0)
	wood_override = id == "DiningTable" or id == "CoffeeTable"


func build() -> void:
	if is_instance_valid(viewport) or DisplayServer.get_name() == "headless":
		return
	if source_scene == null:
		return
	var model := source_scene.instantiate() as Node3D
	if model == null:
		return
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	if meshes.is_empty():
		model.free()
		return
	viewport = SubViewport.new()
	viewport.name = "StaticFurnitureViewport"
	var aspect := target_size.x / target_size.z
	viewport.size = Vector2i(192, maxi(64, roundi(192.0 / aspect))) if aspect >= 1.0 else Vector2i(maxi(64, roundi(192.0 * aspect)), 192)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var mount := Node3D.new()
	world.add_child(mount)
	var centered := Node3D.new()
	mount.add_child(centered)
	centered.add_child(model)
	model.rotation.y = turn
	# Include transformed child meshes (bedding, cushions, doors) before fit.
	var bounds := AABB()
	var first := true
	for child in meshes:
		var mesh_instance := child as MeshInstance3D
		var child_bounds: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		bounds = child_bounds if first else bounds.merge(child_bounds)
		first = false
	if not bounds.has_volume():
		viewport.queue_free()
		viewport = null
		return
	centered.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	mount.scale = fit_scale(bounds, target_size)
	var material := StandardMaterial3D.new()
	material.albedo_texture = WOOD
	material.albedo_color = Color("#887762")
	material.roughness = 0.82
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(2.0, 2.0, 2.0)
	for child in meshes:
		var mesh_instance := child as MeshInstance3D
		if wood_override or prop_id.contains("Cabinet"):
			mesh_instance.material_override = material
		else:
			for index in range(mesh_instance.mesh.get_surface_count()):
				var original := mesh_instance.get_active_material(index)
				var name_hint := (mesh_instance.name + " " + (original.resource_name if original != null else "")).to_lower()
				var replacement := StandardMaterial3D.new()
				replacement.roughness = 0.92
				# Avoid pink/bright toy palette from the imported asset on mobile.
				# Keep original mesh detail, but use neutral interior fabric colors.
				if name_hint.contains("wood") or name_hint.contains("frame") or name_hint.contains("leg"):
					mesh_instance.set_surface_override_material(index, material)
					continue
				if prop_id == "Sofa":
					replacement.albedo_color = Color("#596660")
				else:
					replacement.albedo_color = Color("#b8b6a8") if name_hint.contains("pillow") or name_hint.contains("mattress") else Color("#64777d")
				mesh_instance.set_surface_override_material(index, replacement)
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var camera := Camera3D.new()
	view_camera = camera
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	# Modest fixed tilt shows side depth; conservative fit keeps all pixels
	# within the existing 2D footprint. No render-time dynamic shadows.
	var focus := Vector3(0.0, target_size.y * 0.5, 0.0)
	var ratio := float(viewport.size.x) / float(viewport.size.y)
	var tilt := 0.24
	camera.size = maxf(target_size.x / ratio, target_size.z + target_size.y * tilt) * 1.04
	camera.position = focus + Vector3(0.0, 4.0, 4.0 * tilt)
	world.add_child(camera)
	camera.look_at(focus, Vector3.UP)
	camera.current = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d5d9db")
	environment.ambient_light_energy = 0.48
	camera.environment = environment
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.light_color = Color("#fff0db")
	light.light_energy = 1.15
	light.shadow_enabled = false
	world.add_child(light)
	RenderingServer.frame_post_draw.connect(_on_rendered, CONNECT_ONE_SHOT)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


# Compute a tight off-axis crop from the eight corners of the prop's fitted
# 3D volume. The crop is in floor-world units and follows the same projection
# as the walls; the feet/base never slide when the camera moves.
func update_view(optical_origin: Vector2, prop_center: Vector2, wall_height: float, height_ratio: float) -> bool:
	if not is_instance_valid(view_camera) or not is_instance_valid(viewport):
		return false
	var height := wall_height / 80.0 / maxf(height_ratio, 0.001)
	var rel := (optical_origin - prop_center) / 80.0
	var view := Vector3(rel.x, height, rel.y)
	if view.distance_squared_to(last_view) < 0.000004:
		return false
	last_view = view
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for x in [-target_size.x * 0.5, target_size.x * 0.5]:
		for z in [-target_size.z * 0.5, target_size.z * 0.5]:
			for y in [0.0, target_size.y]:
				var point := rel + (Vector2(x, z) - rel) * height / maxf(height - float(y), 0.1)
				low = low.min(point)
				high = high.max(point)
	var center := (low + high) * 0.5
	var size := (high - low) * 1.07 + Vector2.ONE * 0.04
	var aspect := float(viewport.size.x) / float(viewport.size.y)
	size.y = maxf(size.y, size.x / aspect)
	size.x = size.y * aspect
	view_camera.position = view
	view_camera.look_at(view + Vector3.DOWN, Vector3(0, 0, -1))
	var offset := Vector2(center.x - rel.x, rel.y - center.y) * NEAR / height
	view_camera.set_frustum(size.y * NEAR / height, offset, NEAR, height + 10.0)
	projected_bounds = Rect2((center - size * 0.5) * 80.0, size * 80.0)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true


func composite_bounds(ground_bounds: Rect2) -> Rect2:
	if projected_bounds.has_area():
		return Rect2(ground_bounds.get_center() + projected_bounds.position, projected_bounds.size)
	return ground_bounds


func _on_rendered() -> void:
	if is_instance_valid(viewport):
		image_ready = true
		projection_ready.emit()


func texture() -> Texture2D:
	return viewport.get_texture() if image_ready and is_instance_valid(viewport) else null
