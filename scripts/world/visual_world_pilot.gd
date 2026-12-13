extends Node3D
## Standalone visual-only fixture. No gameplay collision or input ownership.
const Scale = preload("res://scripts/world/world_scale.gd")
const WallSection = preload("res://scripts/rendering/wall_section_profile.gd")
const DynamicShadow = preload("res://scripts/rendering/operator_dynamic_shadow.gd")
const Layout = preload("res://scripts/world/interior_layout.gd")
const WALL_HEIGHT := Scale.WALL_CUTAWAY_METERS
var live_mode := false
var furniture_override: Array = []
var detailed_art := false
var ground_override: Array = []
var outdoor_override: Array = []
const Lighting = preload("res://scripts/rendering/map_lighting_profile.gd")
const Art = preload("res://scripts/rendering/preview_art_profile.gd")
var preview_palette := false
const FurnitureBuilder = preload("res://scripts/rendering/shared_furniture_scene.gd")

static func to_world(point: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(point.x / Scale.UNITS_PER_METER, height, point.y / Scale.UNITS_PER_METER)

static func to_game(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z) * Scale.UNITS_PER_METER

static func ground_intersection(origin: Vector3, direction: Vector3) -> Variant:
	if absf(direction.y) < 0.00001:
		return null
	var t := -origin.y / direction.y
	if t < 0.0:
		return null
	return to_game(origin + direction * t)

# Partition the rectangular union at every boundary. Emit caps and exposed
# sides only: no overlapping caps or hidden faces at wall intersections.
static func wall_quads(rectangles: Array[Rect2], height: float) -> Array[Dictionary]:
	var xs: Array[float] = []
	var ys: Array[float] = []
	for r in rectangles:
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		for x in [r.position.x, r.end.x]:
			if not xs.has(x):
				xs.append(x)
		for y in [r.position.y, r.end.y]:
			if not ys.has(y):
				ys.append(y)
	xs.sort()
	ys.sort()
	var occupied: Dictionary = {}
	for i in range(xs.size() - 1):
		for j in range(ys.size() - 1):
			var center := Vector2((xs[i] + xs[i + 1]) * 0.5, (ys[j] + ys[j + 1]) * 0.5)
			for r in rectangles:
				if r.has_point(center):
					occupied[Vector2i(i, j)] = true
					break
	var quads: Array[Dictionary] = []
	for key in occupied:
		var cell: Vector2i = key
		var a := Vector2(xs[cell.x], ys[cell.y])
		var b := Vector2(xs[cell.x + 1], ys[cell.y])
		var c := Vector2(xs[cell.x + 1], ys[cell.y + 1])
		var d := Vector2(xs[cell.x], ys[cell.y + 1])
		quads.append({"normal": Vector3.UP, "points": [to_world(a, height), to_world(b, height), to_world(c, height), to_world(d, height)]})
		if not occupied.has(cell + Vector2i(0, -1)):
			quads.append(_side(a, b, Vector3.FORWARD, height))
		if not occupied.has(cell + Vector2i(1, 0)):
			quads.append(_side(b, c, Vector3.RIGHT, height))
		if not occupied.has(cell + Vector2i(0, 1)):
			quads.append(_side(c, d, Vector3.BACK, height))
		if not occupied.has(cell + Vector2i(-1, 0)):
			quads.append(_side(d, a, Vector3.LEFT, height))
	return quads

static func _side(a: Vector2, b: Vector2, normal: Vector3, height: float) -> Dictionary:
	return {"normal": normal, "points": [to_world(a), to_world(b), to_world(b, height), to_world(a, height)]}

static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material

static func build_walls(rectangles: Array[Rect2], detailed: bool = false) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var quads := wall_quads(rectangles, WALL_HEIGHT)
	var band_base := WALL_HEIGHT - WallSection.thickness(WALL_HEIGHT)
	# Surface order stays body, top, then the exposed vertical cap band.
	for surface in range(3 if detailed else 2):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count := 0
		for q in quads:
			var n: Vector3 = q["normal"]
			if (n == Vector3.UP) != (surface == 1):
				continue
			var p: Array = q["points"].duplicate()
			if detailed and surface != 1:
				for vertex_index in range(p.size()):
					var vertex: Vector3 = p[vertex_index]
					if surface == 0:
						vertex.y = minf(vertex.y, band_base)
					else:
						vertex.y = maxf(vertex.y, band_base)
					p[vertex_index] = vertex
			var a: Vector3 = p[0]
			var b: Vector3 = p[1]
			var c: Vector3 = p[2]
			# Godot front faces use clockwise winding.
			var indices: Array[int] = [0, 1, 2, 0, 2, 3]
			if (b - a).cross(c - a).dot(n) > 0.0:
				indices = [0, 2, 1, 0, 3, 2]
			for index in indices:
				st.set_normal(n)
				st.add_vertex(p[index])
				count += 1
		if count > 0:
			st.set_material(_material(Color("#c4b9a6") if surface == 1 else Color("#80776a")))
			st.commit(mesh)
	return mesh

func _box(label: String, bounds: Rect2, height: float, bottom: float, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := BoxMesh.new()
	mesh.size = Vector3(bounds.size.x / Scale.UNITS_PER_METER, height, bounds.size.y / Scale.UNITS_PER_METER)
	node.mesh = mesh
	node.material_override = _material(color)
	node.position = to_world(bounds.get_center(), bottom + height * 0.5)
	add_child(node)
	return node

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#263338")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#c5c2b7")
	env.environment.ambient_light_energy = 0.58 if detailed_art else 0.65
	add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Lighting.SUN["rotation"] if detailed_art else Vector3(-55, -25, 0)
	light.light_energy = 0.43 if detailed_art else 0.85
	light.shadow_enabled = true
	add_child(light)
	if detailed_art:
		light.name = "SceneSun"
		light.light_color = Lighting.SUN["color"]
		DynamicShadow.configure_sun(light)
		light.directional_shadow_max_distance = 35.0
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-65, 145, 0)
		fill.light_color = Color("#c4d4df")
		fill.light_energy = 0.17
		fill.light_specular = 0.0
		add_child(fill)
	var camera := Camera3D.new()
	camera.name = "PilotCamera"
	camera.fov = 48.0
	camera.near = 0.1
	camera.far = 60.0
	add_child(camera)
	camera.position = Vector3(0, 13.5, 9.5)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var builder: FurnitureBuilder
	if detailed_art:
		builder = FurnitureBuilder.new()
		builder.name = "ArtBuilder"
		builder.preview_art = preview_palette
		builder.lighting_zones = Art.zones(Lighting.zones_for_rooms(Layout.ROOM_SPECS))
		add_child(builder)
		var ground_specs := ground_override.duplicate(true)
		# Extend only visual terrain and street beyond the playable apron.
		for spec in ground_specs:
			var rect: Rect2 = spec["bounds"]
			if spec["id"] == "Landscape":
				spec["bounds"] = rect.grow(2200.0)
			elif spec["id"] in ["Street", "Sidewalk"]:
				spec["bounds"] = Rect2(rect.position - Vector2(2200, 0), rect.size + Vector2(4400, 0))
		builder.build_ground_geometry(self, ground_specs)
	else:
		_box("Ground", Rect2(-560, -410, 1120, 820), 0.12, -0.14, Color("#555e50"))
		for room in Layout.ROOM_SPECS:
			var bounds: Rect2 = room["bounds"]
			_box("RoomFloor", bounds, 0.02, -0.02, Color("#99958b") if room["material"] == "tile" else Color("#a2896c"))
	var rectangles: Array[Rect2] = []
	for spec in Layout.wall_specs():
		rectangles.append(spec["bounds"])
	var walls := MeshInstance3D.new()
	walls.name = "JoinedWalls"
	walls.mesh = build_walls(rectangles, detailed_art)
	add_child(walls)
	if detailed_art:
		var side := walls.mesh.surface_get_material(0) as StandardMaterial3D
		side.albedo_color = Color("#bdb7ac")
		side.albedo_texture = FurnitureBuilder.mipmapped(FurnitureBuilder.PLASTER)
		side.uv1_triplanar = true
		side.uv1_world_triplanar = true
		side.uv1_scale = Vector3.ONE * 0.5
		side.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		builder._apply_surface_maps(side, "interior_plaster", 0.28)
		var cap := WallSection.material()
		walls.set_surface_override_material(1, cap)
		walls.set_surface_override_material(2, cap)
		# Derive the rim from the exact exposed faces of the joined mesh.
		var edges: Array = []
		for quad in wall_quads(rectangles, WALL_HEIGHT):
			var normal: Vector3 = quad["normal"]
			if normal == Vector3.UP:
				continue
			var points: Array = quad["points"]
			edges.append([to_game(points[0]), to_game(points[1]), Vector2(normal.x, normal.z)])
		WallSection.attach_rim(walls, edges, WALL_HEIGHT)
		builder.build_geometry(self, furniture_override)
		builder.build_outdoor_geometry(self, outdoor_override)
		builder.build_zone_lights(self)
		builder.build_contact_ambient(self, {"strips": rectangles}, furniture_override, ground_override)
		return
	# Original primitives for the depth/scale test, not production artwork.
	var heights := {"bed": 0.55, "nightstand": 0.55, "cabinet": 1.55, "counter": 0.9, "sofa": 0.8, "table": 0.75, "chair": 0.9}
	for spec in (furniture_override if live_mode else Layout.furniture_specs(false)):
		var height: float = heights.get(spec["kind"], 0.75)
		_box(spec["id"], spec["bounds"], height, 0.0, Color("#6d695b"))
	if live_mode:
		return
	var reserved: Array = []
	for preferred in Layout.START_POINTS:
		var point := Layout.find_clear_spawn(preferred, false, Scale.OPERATOR_BODY_RADIUS, reserved)
		if not point.is_finite():
			continue
		reserved.append(point)
		var actor := MeshInstance3D.new()
		actor.name = "ActorProxy"
		var capsule := CapsuleMesh.new()
		capsule.radius = Scale.OPERATOR_BODY_METERS
		capsule.height = Scale.OPERATOR_ORTHO_METERS
		actor.mesh = capsule
		actor.material_override = _material(Color("#536d69"))
		actor.position = to_world(point, capsule.height * 0.5)
		add_child(actor)
