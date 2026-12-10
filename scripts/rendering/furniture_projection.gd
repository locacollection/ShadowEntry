extends Node
# Imported CC0 Kenney mesh; one static render per default floor, never per frame.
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
		if wood_override:
			mesh_instance.material_override = material
		else:
			for index in range(mesh_instance.mesh.get_surface_count()):
				var surface_material := mesh_instance.get_active_material(index)
				if surface_material != null and surface_material.resource_name.to_lower().contains("wood"):
					mesh_instance.set_surface_override_material(index, material)
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var camera := Camera3D.new()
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


func _on_rendered() -> void:
	if is_instance_valid(viewport):
		image_ready = true
		projection_ready.emit()


func texture() -> Texture2D:
	return viewport.get_texture() if image_ready and is_instance_valid(viewport) else null
