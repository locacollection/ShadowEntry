extends RefCounted
# Original interior prop meshes. Metres, Y up, centered ground footprint.
# Geometry and placement metadata only; no automatic gameplay blockers.
const WOOD = preload("res://assets/environment/licensed/american_walnut_veneer_diff_1k.jpg")
const WOOD_N = preload("res://assets/environment/licensed/american_walnut_veneer_nor_gl_1k.jpg")
const CLOTH_N = preload("res://assets/environment/licensed/cotton_jersey_nor_gl_1k.jpg")
const SPECS := {
	"refrigerator": {"size": Vector3(0.75, 1.85, 0.72), "group": "kitchen"},
	"oven_range": {"size": Vector3(0.60, 0.90, 0.62), "group": "kitchen"},
	"kitchen_sink": {"size": Vector3(1.20, 1.08, 0.65), "group": "kitchen"},
	"kitchen_island": {"size": Vector3(1.65, 0.92, 0.85), "group": "kitchen"},
	"toilet": {"size": Vector3(0.42, 0.82, 0.72), "group": "bathroom"},
	"washbasin": {"size": Vector3(0.62, 1.05, 0.48), "group": "bathroom"},
	"bathtub": {"size": Vector3(1.70, 0.66, 0.76), "group": "bathroom"},
	"washing_machine": {"size": Vector3(0.60, 0.85, 0.62), "group": "utility"},
	"office_desk": {"size": Vector3(1.60, 1.24, 0.78), "group": "office"},
	"office_chair": {"size": Vector3(0.68, 1.12, 0.68), "group": "office"},
	"filing_cabinet": {"size": Vector3(0.48, 1.30, 0.62), "group": "office"},
	"bookshelf": {"size": Vector3(0.95, 1.85, 0.34), "group": "residential"},
	"wardrobe": {"size": Vector3(1.55, 2.05, 0.62), "group": "residential"},
	"tv_console": {"size": Vector3(1.50, 1.20, 0.45), "group": "residential"},
	"retail_shelf": {"size": Vector3(1.20, 1.70, 0.50), "group": "commercial"},
	"checkout_counter": {"size": Vector3(1.70, 1.30, 0.72), "group": "commercial"},
	"storage_rack": {"size": Vector3(1.80, 2.00, 0.65), "group": "industrial"},
	"wooden_crate": {"size": Vector3(0.70, 0.65, 0.60), "group": "industrial"}
}
static var material_cache: Dictionary = {}
static var mesh_cache: Dictionary = {}

static func ids() -> Array:
	return SPECS.keys()

static func specification(id: String) -> Dictionary:
	return SPECS.get(id, {}).duplicate(true)

static func _material(id: String) -> StandardMaterial3D:
	if material_cache.has(id):
		return material_cache[id]
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.83
	match id:
		"wood", "darkwood":
			mat.albedo_color = Color("#b9a188") if id == "wood" else Color("#765e4c")
			mat.albedo_texture = WOOD
			mat.normal_enabled = true
			mat.normal_texture = WOOD_N
			mat.normal_scale = 0.23
		"steel":
			mat.albedo_color = Color("#a1a9aa")
			mat.metallic = 0.7
			mat.roughness = 0.36
		"ceramic":
			mat.albedo_color = Color("#e5e3d9")
			mat.roughness = 0.26
		"white":
			mat.albedo_color = Color("#d7dbd8")
			mat.roughness = 0.44
		"rubber":
			mat.albedo_color = Color("#303537")
			mat.roughness = 0.98
		"screen":
			mat.albedo_color = Color("#161f24")
			mat.roughness = 0.23
		"cloth":
			mat.albedo_color = Color("#4b595e")
			mat.normal_enabled = true
			mat.normal_texture = CLOTH_N
			mat.normal_scale = 0.15
		"blue":
			mat.albedo_color = Color("#546d83")
		"paper":
			mat.albedo_color = Color("#c1b59d")
		"green":
			mat.albedo_color = Color("#647663")
		_:
			mat.albedo_color = Color("#777b76")
	if mat.albedo_texture != null or mat.normal_enabled:
		mat.uv1_triplanar = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	material_cache[id] = mat
	return mat

static func _piece(parent: Node3D, mesh: Mesh, at: Vector3, material: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = _material(material)
	piece.position = at
	parent.add_child(piece)
	return piece

static func _box(parent: Node3D, at: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	var key := "box:" + str(size)
	if not mesh_cache.has(key):
		var box := BoxMesh.new()
		box.size = size
		mesh_cache[key] = box
	return _piece(parent, mesh_cache[key], at, material)

static func _cylinder(parent: Node3D, at: Vector3, radius: float, height: float, material: String) -> MeshInstance3D:
	var key := "cyl:" + str(radius) + ":" + str(height)
	if not mesh_cache.has(key):
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = radius
		cylinder.bottom_radius = radius
		cylinder.height = height
		cylinder.radial_segments = 24
		mesh_cache[key] = cylinder
	return _piece(parent, mesh_cache[key], at, material)

static func _rounded(parent: Node3D, at: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	var key := "sphere"
	if not mesh_cache.has(key):
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 24
		sphere.rings = 12
		mesh_cache[key] = sphere
	var piece := _piece(parent, mesh_cache[key], at, material)
	piece.scale = size
	return piece

static func _monitor(parent: Node3D, center: Vector3, w: float, h: float) -> void:
	_box(parent, center, Vector3(w, h, 0.04), "rubber")
	_box(parent, center + Vector3(0, 0, 0.025), Vector3(w - 0.035, h - 0.035, 0.008), "screen")
	_box(parent, center - Vector3(0, h * 0.5 + 0.055, 0), Vector3(0.07, 0.11, 0.07), "steel")
	_box(parent, center - Vector3(0, h * 0.5 + 0.12, 0), Vector3(w * 0.4, 0.025, 0.20), "rubber")

static func _shelving(parent: Node3D, size: Vector3, material: String, levels: int, stocked: bool) -> void:
	var w := size.x
	var h := size.y
	var d := size.z
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_box(parent, Vector3(float(x) * (w - 0.05) * 0.5, h * 0.5, float(z) * (d - 0.05) * 0.5), Vector3(0.045, h, 0.045), material)
	for i in range(levels):
		var y := 0.12 + (h - 0.16) * float(i) / float(levels - 1)
		_box(parent, Vector3(0, y, 0), Vector3(w - 0.08, 0.035, d - 0.055), material)
		if stocked and i < levels - 1:
			for j in range(4):
				var item_h := 0.16 + float((i + j) % 3) * 0.035
				_box(parent, Vector3(-w * 0.34 + float(j) * w * 0.22, y + 0.018 + item_h * 0.5, 0), Vector3(w * 0.17, item_h, d * 0.62), ["paper", "green", "blue", "darkwood"][(i + j) % 4])

static func build(id: String) -> Node3D:
	var spec := specification(id)
	if spec.is_empty():
		return null
	var root := Node3D.new()
	root.name = id
	var size: Vector3 = spec["size"]
	var w := size.x
	var h := size.y
	var d := size.z
	root.set_meta("asset_id", id)
	root.set_meta("size_metres", size)
	root.set_meta("placement_class", "solid")
	match id:
		"refrigerator":
			_box(root, Vector3(0, h * 0.5, -0.02), Vector3(w, h, d - 0.04), "white")
			for i in range(2):
				var door_h := h * (0.34 if i == 1 else 0.64)
				var y := h - door_h * 0.5 if i == 1 else door_h * 0.5
				_box(root, Vector3(0, y, d * 0.5 - 0.027), Vector3(w - 0.025, door_h - 0.018, 0.045), "white")
				_box(root, Vector3(w * 0.34, y, d * 0.5 - 0.008), Vector3(0.025, door_h * 0.38, 0.014), "steel")
		"oven_range":
			_box(root, Vector3(0, h * 0.48, 0), Vector3(w, h * 0.96, d), "steel")
			_box(root, Vector3(0, h * 0.43, d * 0.5 - 0.018), Vector3(w * 0.86, h * 0.52, 0.035), "screen")
			_box(root, Vector3(0, h * 0.73, d * 0.5 - 0.025), Vector3(w * 0.75, 0.025, 0.04), "rubber")
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					_cylinder(root, Vector3(float(x) * w * 0.24, h - 0.009, float(z) * d * 0.24), 0.105, 0.018, "rubber")
			for i in range(5):
				var knob := _cylinder(root, Vector3(-w * 0.32 + float(i) * w * 0.16, h * 0.88, d * 0.5 - 0.015), 0.025, 0.025, "rubber")
				knob.rotation.x = PI * 0.5
		"kitchen_sink", "kitchen_island":
			var counter_h := 0.90
			_box(root, Vector3(0, counter_h * 0.47, 0), Vector3(w - 0.025, counter_h * 0.94, d - 0.035), "wood")
			_box(root, Vector3(0, counter_h - 0.025, 0), Vector3(w, 0.05, d), "steel" if id == "kitchen_sink" else "darkwood")
			for i in range(3):
				var x := -w / 3.0 + float(i) * w / 3.0
				_box(root, Vector3(x, 0.44, d * 0.5 - 0.018), Vector3(w / 3.0 - 0.025, 0.76, 0.025), "wood")
				_box(root, Vector3(x, 0.72, d * 0.5 - 0.006), Vector3(0.12, 0.02, 0.012), "steel")
			if id == "kitchen_sink":
				_box(root, Vector3(-0.19, 0.905, 0.015), Vector3(0.49, 0.012, 0.39), "rubber")
				_box(root, Vector3(-0.19, 0.916, 0.015), Vector3(0.42, 0.012, 0.32), "steel")
				_cylinder(root, Vector3(-0.19, 0.99, -0.23), 0.018, 0.18, "steel")
				_box(root, Vector3(-0.19, 1.068, -0.16), Vector3(0.03, 0.024, 0.14), "steel")
		"toilet":
			_rounded(root, Vector3(0, 0.18, 0.06), Vector3(w * 0.65, 0.36, d * 0.56), "ceramic")
			_rounded(root, Vector3(0, 0.39, 0.10), Vector3(w, 0.25, d * 0.70), "ceramic")
			_rounded(root, Vector3(0, 0.51, 0.10), Vector3(w * 0.76, 0.025, d * 0.48), "rubber")
			_box(root, Vector3(0, 0.61, -d * 0.35), Vector3(w * 0.88, 0.42, d * 0.30), "ceramic")
			_cylinder(root, Vector3(w * 0.22, 0.818, -d * 0.35), 0.025, 0.004, "steel")
		"washbasin":
			_box(root, Vector3(0, 0.39, 0), Vector3(w * 0.55, 0.78, d * 0.65), "white")
			_rounded(root, Vector3(0, 0.82, 0), Vector3(w, 0.20, d), "ceramic")
			_rounded(root, Vector3(0, 0.918, 0.025), Vector3(w * 0.70, 0.012, d * 0.63), "steel")
			_cylinder(root, Vector3(0, 0.98, -d * 0.35), 0.016, 0.12, "steel")
			_box(root, Vector3(0, 1.038, -d * 0.22), Vector3(0.03, 0.024, 0.12), "steel")
		"bathtub":
			_box(root, Vector3(0, 0.12, 0), Vector3(w, 0.24, d), "ceramic")
			for side in [-1.0, 1.0]:
				_box(root, Vector3(0, 0.42, float(side) * (d - 0.10) * 0.5), Vector3(w, 0.48, 0.10), "ceramic")
				_box(root, Vector3(float(side) * (w - 0.10) * 0.5, 0.42, 0), Vector3(0.10, 0.48, d - 0.20), "ceramic")
			_cylinder(root, Vector3(-w * 0.35, 0.25, 0), 0.025, 0.015, "steel")
		"washing_machine":
			_box(root, Vector3(0, h * 0.5, 0), size, "white")
			var drum := _cylinder(root, Vector3(0, 0.38, d * 0.5 - 0.018), 0.21, 0.036, "steel")
			drum.rotation.x = PI * 0.5
			var glass := _cylinder(root, Vector3(0, 0.38, d * 0.5 - 0.008), 0.165, 0.016, "screen")
			glass.rotation.x = PI * 0.5
			_box(root, Vector3(-0.13, 0.75, d * 0.5 - 0.012), Vector3(0.22, 0.055, 0.024), "screen")
		"office_desk":
			_box(root, Vector3(0, 0.73, 0), Vector3(w, 0.05, d), "wood")
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					_box(root, Vector3(float(x) * w * 0.43, 0.355, float(z) * d * 0.39), Vector3(0.055, 0.71, 0.055), "steel")
			_monitor(root, Vector3(-0.18, 1.10, -0.19), 0.49, 0.28)
			_box(root, Vector3(-0.18, 0.765, 0.10), Vector3(0.36, 0.02, 0.13), "rubber")
			_rounded(root, Vector3(0.12, 0.772, 0.10), Vector3(0.07, 0.03, 0.11), "rubber")
		"office_chair":
			_cylinder(root, Vector3(0, 0.25, 0), 0.04, 0.42, "steel")
			for i in range(5):
				var angle := TAU * float(i) / 5.0
				var leg := _box(root, Vector3(sin(angle) * 0.15, 0.07, cos(angle) * 0.15), Vector3(0.06, 0.06, 0.30), "rubber")
				leg.rotation.y = angle
				_rounded(root, Vector3(sin(angle) * 0.28, 0.04, cos(angle) * 0.28), Vector3(0.07, 0.08, 0.07), "rubber")
			_rounded(root, Vector3(0, 0.48, 0), Vector3(0.51, 0.13, 0.49), "cloth")
			_rounded(root, Vector3(0, 0.83, -0.21), Vector3(0.49, 0.58, 0.13), "cloth")
			for side in [-1.0, 1.0]:
				_box(root, Vector3(float(side) * 0.29, 0.57, 0), Vector3(0.045, 0.18, 0.045), "steel")
				_box(root, Vector3(float(side) * 0.29, 0.67, 0), Vector3(0.08, 0.035, 0.27), "rubber")
		"filing_cabinet", "wardrobe":
			_box(root, Vector3(0, h * 0.5, 0), Vector3(w, h, d - 0.035), "steel" if id == "filing_cabinet" else "wood")
			var count := 4 if id == "filing_cabinet" else 2
			for i in range(count):
				var panel_size := Vector3(w - 0.035, h / float(count) - 0.025, 0.035) if id == "filing_cabinet" else Vector3(w / float(count) - 0.025, h - 0.06, 0.035)
				var center := Vector3(0, h * (float(i) + 0.5) / float(count), d * 0.5 - 0.0175) if id == "filing_cabinet" else Vector3(-w * 0.5 + w * (float(i) + 0.5) / float(count), h * 0.5, d * 0.5 - 0.0175)
				_box(root, center, panel_size, "steel" if id == "filing_cabinet" else "wood")
				_box(root, center + Vector3(0, 0.07, 0.011), Vector3(0.12, 0.025, 0.013), "rubber")
		"bookshelf", "retail_shelf", "storage_rack":
			_shelving(root, size, "wood" if id == "bookshelf" else "steel", 5 if id != "storage_rack" else 4, true)
		"tv_console":
			_box(root, Vector3(0, 0.25, 0), Vector3(w, 0.50, d), "darkwood")
			_monitor(root, Vector3(0, 0.95, 0), 0.95, 0.50)
		"checkout_counter":
			_box(root, Vector3(0, 0.47, 0), Vector3(w, 0.94, d), "blue")
			_box(root, Vector3(0.15, 0.96, 0), Vector3(w - 0.30, 0.035, d * 0.80), "rubber")
			_monitor(root, Vector3(-0.57, 1.17, -0.12), 0.25, 0.22)
		"wooden_crate":
			_box(root, Vector3(0, h * 0.5, 0), Vector3(w - 0.035, h, d - 0.035), "wood")
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					_box(root, Vector3(float(x) * (w - 0.06) * 0.5, h * 0.5, float(z) * (d - 0.06) * 0.5), Vector3(0.06, h, 0.06), "darkwood")
			for z in [-1.0, 1.0]:
				for y in [0.07, h - 0.07]:
					_box(root, Vector3(0, float(y), float(z) * (d - 0.025) * 0.5), Vector3(w, 0.10, 0.025), "darkwood")
	return root

static func solid_footprint(id: String) -> Rect2:
	var spec := specification(id)
	if spec.is_empty():
		return Rect2()
	var size: Vector3 = spec["size"]
	var footprint := Vector2(size.x, size.z)
	return Rect2(-footprint * 0.5, footprint)
