extends Node
# Imported CC0 Kenney mesh; one static render per default floor, never per frame.
signal projection_ready
const MODEL: PackedScene = preload("res://assets/environment/licensed/kenney_table.glb")
const WOOD: Texture2D = preload("res://assets/environment/licensed/wood_floor_worn.jpg")
const RESOLUTION := Vector2i(192, 128)
const CAMERA_SIZE := 1.0
const TARGET_SIZE := Vector3(1.45, 0.68, 0.90)
var viewport: SubViewport
var image_ready := false


static func fit_scale(bounds: AABB) -> Vector3:
	return TARGET_SIZE / Vector3(maxf(bounds.size.x, 0.001), maxf(bounds.size.y, 0.001), maxf(bounds.size.z, 0.001))


func build() -> void:
	if is_instance_valid(viewport) or DisplayServer.get_name() == "headless":
		return
	var model := MODEL.instantiate() as Node3D
	if model == null:
		return
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	# This verified source asset has a single mesh with identity transform.
	if meshes.size() != 1:
		model.free()
		return
	var mesh_instance := meshes[0] as MeshInstance3D
	var bounds := mesh_instance.get_aabb()
	if not bounds.has_volume():
		model.free()
		return
	viewport = SubViewport.new()
	viewport.name = "StaticFurnitureViewport"
	viewport.size = RESOLUTION
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var mount := Node3D.new()
	world.add_child(mount)
	mount.add_child(model)
	mount.scale = fit_scale(bounds)
	model.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	var material := StandardMaterial3D.new()
	material.albedo_texture = WOOD
	material.albedo_color = Color("#d3c1a7")
	material.roughness = 0.82
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(2.0, 2.0, 2.0)
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = CAMERA_SIZE
	camera.position = Vector3(0.0, 4.0, 0.45)
	world.add_child(camera)
	camera.look_at(Vector3(0.0, 0.34, 0.0), Vector3.UP)
	camera.current = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d5d9db")
	environment.ambient_light_energy = 0.65
	camera.environment = environment
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.light_color = Color("#fff0db")
	light.light_energy = 1.0
	light.shadow_enabled = false
	world.add_child(light)
	RenderingServer.frame_post_draw.connect(_on_rendered, CONNECT_ONE_SHOT)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _on_rendered() -> void:
	if is_instance_valid(viewport):
		image_ready = true
		projection_ready.emit()


func texture() -> Texture2D:
	return viewport.get_texture() if image_ready and is_instance_valid(viewport) else null
