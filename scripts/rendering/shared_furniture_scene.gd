extends Node
# G5: original low-poly prop meshes in one transparent 3D world per floor.
# Gameplay still uses authoritative 2D footprints. No external game assets.
signal projection_ready

const Scale = preload("res://scripts/world/world_scale.gd")
const WOOD: Texture2D = preload("res://assets/environment/licensed/wood_floor_worn.jpg")
const NEAR := 0.1
const MAX_TARGET := Vector2(1280, 900)
var viewport: SubViewport
var camera: Camera3D
var world: Node3D
var ready_image := false
var composite_rect := Rect2()
var last_origin := Vector2(INF, INF)
var last_height := -1.0
var mesh_cache: Dictionary = {}
var materials: Dictionary = {}
# Render-only volumes derived from the same original mesh parts.
var depth_boxes: Array[AABB] = []

func build(specs: Array) -> void:
	if is_instance_valid(viewport) or DisplayServer.get_name() == "headless":
		return
	viewport = SubViewport.new()
	viewport.name = "SharedFurnitureViewport"
	viewport.size = Vector2i(960, 540)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.current = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c6cbd0")
	environment.ambient_light_energy = 0.46
	camera.environment = environment
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_color = Color("#fff1df")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 24.0
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-65, 145, 0)
	fill.light_color = Color("#c4d4df")
	fill.light_energy = 0.22
	world.add_child(fill)
	build_geometry(world, specs)


# This also runs in headless geometry tests, without creating a viewport.
func build_geometry(parent: Node3D, specs: Array) -> void:
	_build_materials()
	for spec in specs:
		var bounds: Rect2 = spec["bounds"]
		var mount := Node3D.new()
		mount.name = String(spec["id"])
		parent.add_child(mount)
		var center := bounds.get_center() / Scale.UNITS_PER_METER
		mount.position = Vector3(center.x, 0.0, center.y)
		_build_prop(mount, String(spec["kind"]), String(spec["id"]), bounds.size / Scale.UNITS_PER_METER)
	depth_boxes.clear()
	# Mesh part AABBs retain the real vertical intervals: table tops, legs,
	# chair backs, cushions and accessories, rather than one solid prop prism.
	for child in parent.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		var bounds: AABB = part.global_transform * part.get_aabb()
		if bounds.has_volume():
			depth_boxes.append(bounds)


func update_view(origin: Vector2, screen_rect: Rect2, screen_pixels: Vector2, wall_height: float, height_ratio: float) -> bool:
	if not is_instance_valid(camera) or screen_rect.size.x <= 0.0 or screen_rect.size.y <= 0.0:
		return false
	var height := wall_height / Scale.UNITS_PER_METER / maxf(height_ratio, 0.001)
	var render_scale := minf(1.0, minf(MAX_TARGET.x / maxf(screen_pixels.x, 1.0), MAX_TARGET.y / maxf(screen_pixels.y, 1.0)))
	var target := Vector2i(maxi(64, roundi(screen_pixels.x * render_scale)), maxi(64, roundi(screen_pixels.y * render_scale)))
	var size := screen_rect.size
	# The texture and camera frustum must have exactly the same aspect.
	var aspect := float(target.x) / float(target.y)
	size.x = size.y * aspect
	var rect := Rect2(screen_rect.get_center() - size * 0.5, size)
	if ready_image and target == viewport.size and origin.distance_squared_to(last_origin) < 0.0001 and rect.is_equal_approx(composite_rect) and is_equal_approx(height, last_height):
		return false
	viewport.size = target
	composite_rect = rect
	last_origin = origin
	last_height = height
	var optical := origin / Scale.UNITS_PER_METER
	var center := rect.get_center() / Scale.UNITS_PER_METER
	camera.position = Vector3(optical.x, height, optical.y)
	camera.look_at(camera.position + Vector3.DOWN, Vector3(0, 0, -1))
	var offset := Vector2(center.x - optical.x, optical.y - center.y) * NEAR / height
	camera.set_frustum(rect.size.y / Scale.UNITS_PER_METER * NEAR / height, offset, NEAR, height + 20.0)
	if not ready_image and not RenderingServer.frame_post_draw.is_connected(_on_rendered):
		RenderingServer.frame_post_draw.connect(_on_rendered, CONNECT_ONE_SHOT)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true

func _on_rendered() -> void:
	if is_instance_valid(viewport):
		ready_image = true
		projection_ready.emit()

func texture() -> Texture2D:
	return viewport.get_texture() if ready_image and is_instance_valid(viewport) else null

func _material(color: Color, roughness: float = 0.86, wood: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if wood:
		mat.albedo_texture = WOOD
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3(1.65, 1.65, 1.65)
	return mat

func _build_materials() -> void:
	materials = {
		"wood": _material(Color("#9c8060"), 0.78, true),
		"darkwood": _material(Color("#59483a"), 0.83, true),
		"fabric": _material(Color("#5b6861")),
		"cushion": _material(Color("#788278")),
		"seam": _material(Color("#434d48")),
		"linen": _material(Color("#bbb8aa")),
		"blanket": _material(Color("#647d83")),
		"metal": _material(Color("#777b77"), 0.48),
		"ceramic": _material(Color("#bab8a4"), 0.45),
		"cup": _material(Color("#41665e"), 0.56),
		"book": _material(Color("#695244")),
		"paper": _material(Color("#c6bfac")),
		"counter": _material(Color("#777b70"), 0.66)
	}

func _box(parent: Node3D, center: Vector3, size: Vector3, material: String, radius: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var key := str(size) + ":" + str(radius)
	if not mesh_cache.has(key):
		if radius > 0.0:
			mesh_cache[key] = _rounded_box(size, radius)
		else:
			var mesh := BoxMesh.new()
			mesh.size = size
			mesh_cache[key] = mesh
	node.mesh = mesh_cache[key]
	node.material_override = materials[material]
	parent.add_child(node)
	node.position = center
	return node

# Bevelled cushions and wood edges use actual low-poly geometry, not a texture.
func _rounded_box(size: Vector3, radius: float) -> ArrayMesh:
	var half := size * 0.5
	var r := minf(radius, minf(half.x, minf(half.y, half.z)) * 0.95)
	var inner := half - Vector3.ONE * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for axis in range(3):
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var us: Array[float] = [-half[u], -inner[u], 0.0, inner[u], half[u]]
		var vs: Array[float] = [-half[v], -inner[v], 0.0, inner[v], half[v]]
		for side in [-1.0, 1.0]:
			var normal: Vector3 = axes[axis] * float(side)
			for i in range(4):
				for j in range(4):
					var a := normal * half[axis] + axes[u] * us[i] + axes[v] * vs[j]
					var b := normal * half[axis] + axes[u] * us[i + 1] + axes[v] * vs[j]
					var c := normal * half[axis] + axes[u] * us[i + 1] + axes[v] * vs[j + 1]
					var d := normal * half[axis] + axes[u] * us[i] + axes[v] * vs[j + 1]
					# Godot uses clockwise front-face winding.
					var points: Array[Vector3] = []
					if float(side) > 0.0:
						points.assign([a, c, b, a, d, c])
					else:
						points.assign([a, b, c, a, c, d])
					for p in points:
						var q := Vector3(clampf(p.x, -inner.x, inner.x), clampf(p.y, -inner.y, inner.y), clampf(p.z, -inner.z, inner.z))
						var n := (p - q).normalized()
						st.set_normal(n)
						st.set_uv(Vector2(p[u] / size[u] + 0.5, p[v] / size[v] + 0.5))
						st.add_vertex(q + n * r)
	st.index()
	return st.commit()

func _cylinder(parent: Node3D, center: Vector3, radius: float, height: float, material: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = materials[material]
	parent.add_child(node)
	node.position = center
	return node

func _legs(parent: Node3D, width: float, depth: float, height: float, material: String, thickness: float = 0.065) -> void:
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_box(parent, Vector3(float(x) * (width * 0.5 - thickness), height * 0.5, float(z) * (depth * 0.5 - thickness)), Vector3(thickness, height, thickness), material, 0.008)

func _build_prop(parent: Node3D, kind: String, id: String, footprint: Vector2) -> void:
	var w := footprint.x
	var d := footprint.y
	match kind:
		"table":
			var h := 0.45 if id == "CoffeeTable" else 0.75
			_legs(parent, w, d, h - 0.06, "darkwood")
			_box(parent, Vector3(0, h - 0.11, 0), Vector3(w - 0.13, 0.10, d - 0.13), "darkwood", 0.012)
			_box(parent, Vector3(0, h - 0.03, 0), Vector3(w, 0.06, d), "wood", 0.018)
			_cylinder(parent, Vector3(w * 0.19, h + 0.012, -d * 0.16), 0.095, 0.024, "ceramic")
			_cylinder(parent, Vector3(w * 0.19, h + 0.055, -d * 0.16), 0.045, 0.09, "cup")
			var book := _box(parent, Vector3(-w * 0.18, h + 0.018, d * 0.12), Vector3(0.18, 0.036, 0.23), "book", 0.008)
			book.rotation.y = 0.19
			_box(book, Vector3(0, 0, 0), Vector3(0.16, 0.020, 0.229), "paper", 0.003)
		"sofa":
			# The length runs along Z, with back on the wall-facing X edge.
			_legs(parent, w, d, 0.10, "darkwood", 0.055)
			_box(parent, Vector3(0, 0.22, 0), Vector3(w, 0.27, d), "fabric", 0.055)
			_box(parent, Vector3(-w * 0.37, 0.54, 0), Vector3(w * 0.26, 0.62, d), "fabric", 0.07)
			for end in [-1.0, 1.0]:
				_box(parent, Vector3(w * 0.04, 0.42, float(end) * (d * 0.5 - 0.085)), Vector3(w * 0.82, 0.42, 0.17), "fabric", 0.055)
			var seat_length := (d - 0.36) / 3.0
			for index in range(3):
				var z := (float(index) - 1.0) * seat_length
				_box(parent, Vector3(w * 0.10, 0.41, z), Vector3(w * 0.68, 0.14, seat_length - 0.025), "cushion", 0.05)
				_box(parent, Vector3(-w * 0.22, 0.62, z), Vector3(w * 0.17, 0.34, seat_length - 0.025), "cushion", 0.05)
			var pillow := _box(parent, Vector3(w * 0.05, 0.56, -d * 0.30), Vector3(0.28, 0.13, 0.28), "blanket", 0.06)
			pillow.rotation.y = -0.22
		"bed":
			_legs(parent, w, d, 0.13, "darkwood")
			_box(parent, Vector3(0, 0.25, 0), Vector3(w, 0.24, d), "wood", 0.025)
			_box(parent, Vector3(0, 0.43, 0), Vector3(w - 0.06, 0.23, d - 0.07), "linen", 0.07)
			_box(parent, Vector3(0, 0.48, -d * 0.5 + 0.055), Vector3(w, 0.70, 0.11), "darkwood", 0.025)
			for x in [-0.24, 0.24]:
				_box(parent, Vector3(w * float(x), 0.60, -d * 0.28), Vector3(w * 0.41, 0.12, 0.38), "linen", 0.055)
			_box(parent, Vector3(0, 0.565, d * 0.16), Vector3(w - 0.09, 0.055, d * 0.63), "blanket", 0.018)
		"cabinet":
			var front := -1.0 if id == "Cabinet" else 1.0
			_legs(parent, w, d, 0.09, "darkwood")
			_box(parent, Vector3(0, 0.41, 0), Vector3(w, 0.66, d - 0.04), "wood", 0.018)
			_box(parent, Vector3(0, 0.765, 0), Vector3(w, 0.05, d), "wood", 0.014)
			for index in range(3):
				var x := (float(index) - 1.0) * w / 3.0
				_box(parent, Vector3(x, 0.40, front * (d * 0.5 - 0.02)), Vector3(w / 3.0 - 0.025, 0.58, 0.035), "darkwood", 0.008)
				_box(parent, Vector3(x, 0.55, front * (d * 0.5 - 0.002)), Vector3(0.12, 0.035, 0.035), "metal", 0.007)
		"counter":
			_box(parent, Vector3(0, 0.43, 0), Vector3(w, 0.86, d - 0.04), "darkwood", 0.015)
			_box(parent, Vector3(0, 0.885, 0), Vector3(w, 0.05, d), "counter", 0.015)
			for index in range(3):
				var x := (float(index) - 1.0) * w / 3.0
				_box(parent, Vector3(x, 0.40, d * 0.5 - 0.025), Vector3(w / 3.0 - 0.025, 0.69, 0.035), "wood", 0.008)
				_box(parent, Vector3(x, 0.68, d * 0.5 - 0.006), Vector3(0.14, 0.035, 0.025), "metal", 0.006)
			_box(parent, Vector3(-w * 0.22, 0.92, 0), Vector3(0.39, 0.035, 0.40), "metal", 0.016)
			_box(parent, Vector3(-w * 0.22, 0.94, 0), Vector3(0.30, 0.012, 0.30), "seam", 0.014)
			_cylinder(parent, Vector3(-w * 0.22, 1.00, -d * 0.30), 0.025, 0.18, "metal")
		"chair":
			_legs(parent, w, d, 0.42, "darkwood", 0.04)
			_box(parent, Vector3(0, 0.46, 0), Vector3(w, 0.09, d), "fabric", 0.045)
			_box(parent, Vector3(-w * 0.42, 0.69, 0), Vector3(0.08, 0.44, d), "fabric", 0.04)
		_:
			_box(parent, Vector3(0, 0.35, 0), Vector3(w, 0.70, d), "wood", 0.02)
