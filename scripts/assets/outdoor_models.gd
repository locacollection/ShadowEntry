extends RefCounted
# A0.5: original outdoor visual modules. Metres, Y up, footprint centred.
# Canopy dimensions are separate from collision: a tree only blocks at its trunk.
const CONCRETE = preload("res://assets/environment/licensed/concrete_floor.jpg")
const WOOD = preload("res://assets/environment/licensed/american_walnut_veneer_diff_1k.jpg")
const SPECS := {
	"tree_broadleaf": {"size": Vector3(4.8, 5.8, 4.8), "footprint": Vector2(0.44, 0.44), "group": "vegetation"},
	"tree_pine": {"size": Vector3(3.0, 6.4, 3.0), "footprint": Vector2(0.36, 0.36), "group": "vegetation"},
	"tree_palm": {"size": Vector3(3.8, 5.7, 3.8), "footprint": Vector2(0.38, 0.38), "group": "vegetation"},
	"shrub": {"size": Vector3(1.35, 0.85, 1.20), "footprint": Vector2.ZERO, "group": "vegetation"},
	"hedge": {"size": Vector3(2.0, 1.1, 0.70), "footprint": Vector2(2.0, 0.70), "group": "vegetation"},
	"grass_patch": {"size": Vector3(1.0, 0.22, 1.0), "footprint": Vector2.ZERO, "group": "vegetation"},
	"planter": {"size": Vector3(0.75, 1.0, 0.75), "footprint": Vector2(0.75, 0.75), "group": "garden"},
	"streetlight": {"size": Vector3(1.30, 4.50, 0.42), "footprint": Vector2(0.32, 0.32), "group": "street"},
	"park_bench": {"size": Vector3(1.65, 0.88, 0.64), "footprint": Vector2(1.65, 0.64), "group": "street"},
	"wheelie_bin": {"size": Vector3(0.65, 1.12, 0.72), "footprint": Vector2(0.65, 0.72), "group": "street"},
	"dumpster": {"size": Vector3(1.85, 1.35, 0.90), "footprint": Vector2(1.85, 0.90), "group": "street"},
	"bollard": {"size": Vector3(0.25, 0.95, 0.25), "footprint": Vector2(0.25, 0.25), "group": "street"},
	"concrete_barrier": {"size": Vector3(2.0, 0.82, 0.60), "footprint": Vector2(2.0, 0.60), "group": "street"},
	"wood_pallet": {"size": Vector3(1.20, 0.15, 0.80), "footprint": Vector2(1.20, 0.80), "group": "industrial"},
	"curb": {"size": Vector3(2.0, 0.15, 0.22), "footprint": Vector2.ZERO, "group": "terrain"},
	"paving_tile": {"size": Vector3(2.0, 0.025, 2.0), "footprint": Vector2.ZERO, "group": "terrain"}
}
static var material_cache: Dictionary = {}
static var mesh_cache: Dictionary = {}

static func ids() -> Array:
	return SPECS.keys()

static func specification(id: String) -> Dictionary:
	return SPECS.get(id, {}).duplicate(true)

static func solid_footprint(id: String) -> Rect2:
	var spec := specification(id)
	if spec.is_empty():
		return Rect2()
	var footprint: Vector2 = spec["footprint"]
	return Rect2(-footprint * 0.5, footprint)

static func _mat(id: String) -> StandardMaterial3D:
	if material_cache.has(id):
		return material_cache[id]
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.92
	match id:
		"bark", "wood":
			mat.albedo_texture = WOOD
			mat.albedo_color = Color("#66513e") if id == "bark" else Color("#b79a75")
		"concrete", "paving":
			mat.albedo_texture = CONCRETE
			mat.albedo_color = Color("#b4b5ad") if id == "concrete" else Color("#999c96")
		"leaf_dark":
			mat.albedo_color = Color("#344c32")
		"leaf_mid":
			mat.albedo_color = Color("#526b3d")
		"leaf_light":
			mat.albedo_color = Color("#70834b")
		"soil":
			mat.albedo_color = Color("#544236")
		"terracotta":
			mat.albedo_color = Color("#a16b50")
		"metal":
			mat.albedo_color = Color("#68716f")
			mat.metallic = 0.55
			mat.roughness = 0.52
		"rubber":
			mat.albedo_color = Color("#303633")
		"paint":
			mat.albedo_color = Color("#4a5a4d")
			mat.roughness = 0.63
		"lamp":
			mat.albedo_color = Color("#e3dcc6")
			mat.emission_enabled = true
			mat.emission = Color("#eee0b9")
			mat.emission_energy_multiplier = 0.25
		_:
			mat.albedo_color = Color("#a4a79d")
	if mat.albedo_texture != null:
		mat.uv1_triplanar = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if id.begins_with("leaf"):
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_cache[id] = mat
	return mat

static func _piece(parent: Node3D, mesh: Mesh, at: Vector3, material: String) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.material_override = _mat(material)
	parent.add_child(instance)
	return instance

static func _box(parent: Node3D, at: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	var key := "box:" + str(size)
	if not mesh_cache.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_cache[key] = mesh
	return _piece(parent, mesh_cache[key], at, material)

static func _taper(parent: Node3D, from: Vector3, to: Vector3, bottom: float, top: float, material: String) -> MeshInstance3D:
	var delta := to - from
	var key := "taper:" + str(Vector3(bottom, top, delta.length()))
	if not mesh_cache.has(key):
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = bottom
		mesh.top_radius = top
		mesh.height = delta.length()
		mesh.radial_segments = 12
		mesh_cache[key] = mesh
	var part := _piece(parent, mesh_cache[key], (from + to) * 0.5, material)
	part.quaternion = Quaternion(Vector3.UP, delta.normalized())
	return part

# Organic uneven canopy, not a flat billboard. Shared geometry with varying
# transforms, material shades and deterministic placement.
static func _crown(parent: Node3D, at: Vector3, size: Vector3, material: String) -> void:
	if not mesh_cache.has("crown"):
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = 14
		mesh.rings = 7
		mesh_cache["crown"] = mesh
	var part := _piece(parent, mesh_cache["crown"], at, material)
	part.scale = size

static func _tree(parent: Node3D, id: String, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if id == "tree_broadleaf":
		_taper(parent, Vector3.ZERO, Vector3(0.05, 3.9, 0), 0.22, 0.075, "bark")
		for i in range(7):
			var angle := TAU * float(i) / 7.0 + rng.randf_range(-0.18, 0.18)
			var end := Vector3(cos(angle) * 1.25, rng.randf_range(3.5, 4.35), sin(angle) * 1.25)
			_taper(parent, Vector3(0, 2.1, 0), end, 0.095, 0.028, "bark")
			_crown(parent, end + Vector3(0, 0.35, 0), Vector3(2.1, 1.85, 2.1), ["leaf_dark", "leaf_mid", "leaf_light"][i % 3])
		_crown(parent, Vector3(0, 4.8, 0), Vector3(2.4, 2.0, 2.4), "leaf_mid")
	elif id == "tree_pine":
		_taper(parent, Vector3.ZERO, Vector3(0, 6.3, 0), 0.18, 0.025, "bark")
		for i in range(6):
			var y := 1.25 + float(i) * 0.76
			var radius := 1.5 - float(i) * 0.21
			_taper(parent, Vector3(0, y, 0), Vector3(0, minf(y + 1.35, 6.4), 0), radius, 0.035, ["leaf_dark", "leaf_mid"][i % 2])
	else:
		# Palm trunk rings and separate fronds with mesh silhouettes.
		for i in range(14):
			var y := float(i) * 0.32
			_taper(parent, Vector3(0, y, 0), Vector3(0, y + 0.32, 0), 0.19 - float(i) * 0.004, 0.178 - float(i) * 0.004, "bark")
		for i in range(9):
			var angle := TAU * float(i) / 9.0
			var direction := Vector3(cos(angle), 0, sin(angle))
			var side := Vector3(-sin(angle), 0, cos(angle))
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in range(8):
				var t0 := float(j) / 8.0
				var t1 := float(j + 1) / 8.0
				var p0 := direction * (t0 * 1.9) + Vector3.UP * (4.48 + sin(t0 * PI) * 0.83 - t0 * 0.27)
				var p1 := direction * (t1 * 1.9) + Vector3.UP * (4.48 + sin(t1 * PI) * 0.83 - t1 * 0.27)
				var half_width := sin((t0 + t1) * PI * 0.5) * 0.25
				for point in [p0 - side * half_width, p1, p0 + side * half_width]:
					st.add_vertex(point)
			st.generate_normals()
			_piece(parent, st.commit(), Vector3.ZERO, ["leaf_mid", "leaf_light"][i % 2])

static func _grass(parent: Node3D, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	# All blades in one mesh: no one-node-per-blade overhead.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(96):
		var p := Vector3(rng.randf_range(-0.46, 0.46), 0, rng.randf_range(-0.46, 0.46))
		var angle := rng.randf_range(0, TAU)
		var side := Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(0.008, 0.018)
		var tip := p + Vector3(rng.randf_range(-0.035, 0.035), rng.randf_range(0.08, 0.22), rng.randf_range(-0.035, 0.035))
		for v in [p - side, tip, p + side]:
			st.add_vertex(v)
	st.generate_normals()
	_piece(parent, st.commit(), Vector3.ZERO, "leaf_mid")

static func build(id: String, seed_value: int = 1) -> Node3D:
	var spec := specification(id)
	if spec.is_empty():
		return null
	var root := Node3D.new()
	root.name = id
	var size: Vector3 = spec["size"]
	var footprint: Vector2 = spec["footprint"]
	root.set_meta("asset_id", id)
	root.set_meta("size_metres", size)
	root.set_meta("collision_footprint_metres", footprint)
	root.set_meta("placement_class", "solid" if footprint != Vector2.ZERO else "decoration")
	match id:
		"tree_broadleaf", "tree_pine", "tree_palm":
			_tree(root, id, seed_value)
		"shrub", "hedge":
			var count := 5 if id == "hedge" else 3
			for i in range(count):
				var x := -size.x * 0.32 + size.x * 0.64 * float(i) / float(count - 1)
				_crown(root, Vector3(x, size.y * 0.47, 0), Vector3(size.x * 0.39, size.y * 0.94, size.z), ["leaf_dark", "leaf_mid", "leaf_light"][i % 3])
		"grass_patch":
			_grass(root, seed_value)
		"planter":
			_taper(root, Vector3.ZERO, Vector3(0, 0.42, 0), 0.25, 0.375, "terracotta")
			_taper(root, Vector3(0, 0.40, 0), Vector3(0, 0.425, 0), 0.34, 0.34, "soil")
			for i in range(5):
				var angle := TAU * float(i) / 5.0
				_crown(root, Vector3(cos(angle) * 0.14, 0.70, sin(angle) * 0.14), Vector3(0.37, 0.60, 0.37), ["leaf_mid", "leaf_light"][i % 2])
		"streetlight":
			_taper(root, Vector3.ZERO, Vector3(0, 0.12, 0), 0.16, 0.16, "concrete")
			_taper(root, Vector3(0, 0.12, 0), Vector3(0, 4.25, 0), 0.08, 0.045, "metal")
			_taper(root, Vector3(0, 4.25, 0), Vector3(0.48, 4.43, 0), 0.045, 0.045, "metal")
			_box(root, Vector3(0.48, 4.43, 0), Vector3(0.34, 0.14, 0.24), "metal")
			_box(root, Vector3(0.48, 4.35, 0), Vector3(0.28, 0.02, 0.18), "lamp")
			var socket := Marker3D.new()
			socket.name = "LightSocket"
			socket.position = Vector3(0.48, 4.30, 0)
			root.add_child(socket)
		"park_bench":
			for x in [-0.65, 0.65]:
				_box(root, Vector3(float(x), 0.22, 0), Vector3(0.09, 0.44, 0.56), "metal")
				_box(root, Vector3(float(x), 0.64, -0.25), Vector3(0.07, 0.44, 0.07), "metal")
			for i in range(4):
				_box(root, Vector3(0, 0.45, -0.22 + float(i) * 0.14), Vector3(1.65, 0.06, 0.12), "wood")
			for i in range(3):
				_box(root, Vector3(0, 0.61 + float(i) * 0.11, -0.25), Vector3(1.65, 0.10, 0.05), "wood")
		"wheelie_bin", "dumpster":
			_box(root, Vector3(0, size.y * 0.49, 0), Vector3(size.x - 0.05, size.y * 0.86, size.z - 0.05), "paint")
			_box(root, Vector3(0, size.y - 0.045, 0), Vector3(size.x, 0.09, size.z), "rubber")
			for x in [-1.0, 1.0]:
				_taper(root, Vector3(float(x) * (size.x * 0.5 - 0.09), 0.10, -size.z * 0.32), Vector3(float(x) * (size.x * 0.5 - 0.025), 0.10, -size.z * 0.32), 0.09, 0.09, "rubber")
		"bollard":
			_taper(root, Vector3.ZERO, Vector3(0, 0.10, 0), 0.125, 0.125, "concrete")
			_taper(root, Vector3(0, 0.1, 0), Vector3(0, 0.95, 0), 0.09, 0.085, "metal")
		"concrete_barrier":
			_box(root, Vector3(0, 0.13, 0), Vector3(2, 0.26, 0.60), "concrete")
			_box(root, Vector3(0, 0.38, 0), Vector3(2, 0.24, 0.42), "concrete")
			_box(root, Vector3(0, 0.66, 0), Vector3(2, 0.32, 0.20), "concrete")
		"wood_pallet":
			for z in [-0.30, 0.0, 0.30]:
				_box(root, Vector3(0, 0.055, float(z)), Vector3(1.2, 0.11, 0.10), "wood")
			for i in range(7):
				_box(root, Vector3(-0.51 + float(i) * 0.17, 0.13, 0), Vector3(0.15, 0.04, 0.8), "wood")
		"curb":
			_box(root, Vector3(0, size.y * 0.5, 0), size, "concrete")
		"paving_tile":
			for x in range(4):
				for z in range(4):
					_box(root, Vector3(-0.75 + float(x) * 0.5, 0.0125, -0.75 + float(z) * 0.5), Vector3(0.492, 0.025, 0.492), "paving")
	return root
