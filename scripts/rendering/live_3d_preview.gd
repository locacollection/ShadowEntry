extends PanelContainer
## Read-only live mirror. The existing 2D scene owns input, collision and time.
const Pilot = preload("res://scripts/world/visual_world_pilot.gd")
const Scale = preload("res://scripts/world/world_scale.gd")
const Prop = preload("res://scripts/world/interactive_map_object.gd")
const PREVIEW_SIZE := Vector2i(640, 400)
var host
var target: SubViewport
var pilot: Node3D
var camera: Camera3D
var caption: Label
var mirrored_floor: StringName = &""
var actors: Dictionary = {}
var openings: Dictionary = {}

func setup(game) -> void:
	host = game
	name = "Live3DPreview"
	mouse_filter = Control.MOUSE_FILTER_STOP
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -442
	offset_right = -12
	offset_top = 100
	offset_bottom = 390
	var column := VBoxContainer.new()
	add_child(column)
	caption = Label.new()
	caption.text = "3D DEPTH PREVIEW • READ ONLY"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(caption)
	target = SubViewport.new()
	target.name = "PreviewViewport"
	target.size = PREVIEW_SIZE
	target.own_world_3d = true
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	target.gui_disable_input = true
	add_child(target)
	var image := TextureRect.new()
	image.texture = target.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(420, 260)
	image.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(image)
	hide()
	set_process(false)

func set_open(enabled: bool) -> void:
	if enabled:
		show()
		_sync()
		target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		set_process(true)
	else:
		hide()
		target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)

func _process(_delta: float) -> void:
	_sync()

func _rebuild(floor_key: StringName) -> void:
	if is_instance_valid(pilot):
		target.remove_child(pilot)
		pilot.queue_free()
	actors.clear()
	openings.clear()
	mirrored_floor = floor_key
	var floor_node: TacticalFloor = host.floor_registry.floors[floor_key]
	pilot = Pilot.new()
	pilot.live_mode = true
	pilot.furniture_override = floor_node.furniture_specs()
	target.add_child(pilot)
	camera = pilot.get_node("PilotCamera") as Camera3D

func _mesh_box(parent: Node3D, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _actor_proxy() -> Node3D:
	var proxy := Node3D.new()
	pilot.add_child(proxy)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Scale.OPERATOR_BODY_METERS
	capsule.height = Scale.OPERATOR_ORTHO_METERS
	body.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#435c59")
	body.material_override = material
	body.position.y = capsule.height * 0.5
	proxy.add_child(body)
	var heading := _mesh_box(proxy, Vector3(0.32, 0.15, 0.13), Color("#b7d4c5"))
	heading.position = Vector3(0.23, 1.25, 0)
	return proxy

func _sync() -> void:
	if not is_instance_valid(host):
		return
	var floor_key: StringName = host.viewed_floor
	if not is_instance_valid(pilot) or mirrored_floor != floor_key:
		_rebuild(floor_key)
	var origin: Vector2 = host.floor_registry.origin(floor_key)
	var active: Dictionary = {}
	for member in host.operator_roster:
		if not is_instance_valid(member) or member.floor_id != floor_key:
			continue
		var id: StringName = member.name
		active[id] = true
		if not actors.has(id):
			actors[id] = _actor_proxy()
		var proxy: Node3D = actors[id]
		proxy.position = Pilot.to_world(member.global_position - origin)
		proxy.rotation.y = -member.facing_direction.angle()
	for id in actors:
		var proxy: Node3D = actors[id]
		proxy.visible = active.has(id)
	for id in host.map_objects.objects_on_floor(floor_key):
		var prop: Prop = host.map_objects.get_object(id)
		if not is_instance_valid(prop):
			continue
		if not openings.has(id):
			var dimensions: Vector2 = prop.body_size() / Scale.UNITS_PER_METER
			openings[id] = _mesh_box(pilot, Vector3(0.065, 1.9 if prop.kind == "door" else 0.9, dimensions.y), Color("#98795b") if prop.kind == "door" else Color("#799fa8"))
		var leaf: MeshInstance3D = openings[id]
		if prop.kind == "door":
			var geometry: Dictionary = prop.integrated_door_geometry(prop.visual_open_fraction)
			var bounds: Rect2 = geometry["leaf"]
			var hinge: Vector2 = geometry["hinge"]
			var angle: float = geometry["angle"]
			var center := hinge + (bounds.get_center() - hinge).rotated(angle)
			leaf.position = Pilot.to_world(prop.to_global(center) - origin, 0.95)
			leaf.rotation.y = -(prop.global_rotation + angle)
		else:
			leaf.position = Pilot.to_world(prop.global_position - origin, 1.15)
			leaf.rotation.y = -prop.global_rotation
	var center: Vector2 = host.map_camera.global_position - origin
	var focus := Pilot.to_world(center)
	var zoom: float = clampf(host.map_camera.zoom.x, 0.65, 3.8)
	camera.position = focus + Vector3(0, 13.5, 9.5) * (1.1 / zoom)
	camera.look_at(focus)
	caption.text = "3D DEPTH PREVIEW • %s • READ ONLY" % String(floor_key).to_upper()
