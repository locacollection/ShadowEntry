extends RefCounted
# Original reusable architectural meshes. X is width, Y is height, Z is depth.
# Origin is the centre of the ground footprint; all dimensions are metres.
# Geometry only: runtime placement and interaction remain the map loader's job.
const TIMBER = preload("res://assets/environment/licensed/american_walnut_veneer_diff_1k.jpg")
const PLASTER = preload("res://assets/environment/licensed/grey_plaster_03_diff_1k.jpg")
const CONCRETE = preload("res://assets/environment/licensed/concrete_floor.jpg")
const SPECS := {
	"door_wood": {"size": Vector3(1.05, 2.10, 0.20), "class": "opening", "material": "wood"},
	"door_metal": {"size": Vector3(1.05, 2.10, 0.20), "class": "opening", "material": "metal"},
	"door_glass": {"size": Vector3(1.05, 2.10, 0.20), "class": "opening", "material": "glass"},
	"window_single": {"size": Vector3(1.20, 2.10, 0.35), "class": "opening", "material": "glass"},
	"window_double": {"size": Vector3(1.80, 2.10, 0.35), "class": "opening", "material": "glass"},
	"wall_plaster": {"size": Vector3(2.00, 2.70, 0.35), "class": "solid", "material": "plaster"},
	"wall_concrete": {"size": Vector3(2.00, 2.70, 0.25), "class": "solid", "material": "concrete"},
	"stairs_straight": {"size": Vector3(1.20, 3.00, 4.20), "class": "floor_link", "material": "concrete"},
	"railing_metal": {"size": Vector3(2.00, 1.05, 0.08), "class": "solid", "material": "metal"},
	"fence_panel": {"size": Vector3(2.00, 1.80, 0.08), "class": "solid", "material": "metal"},
	"roof_flat": {"size": Vector3(3.00, 0.24, 3.00), "class": "roof", "material": "concrete"},
	"gate_metal": {"size": Vector3(2.40, 1.80, 0.16), "class": "opening", "material": "metal"}
}
static var materials: Dictionary = {}

static func specification(id: String) -> Dictionary:
	return SPECS.get(id, {}).duplicate(true)

static func ids() -> Array:
	return SPECS.keys()

static func _mat(id: String) -> StandardMaterial3D:
	if materials.has(id):
		return materials[id]
	var m := StandardMaterial3D.new()
	m.roughness = 0.88
	match id:
		"wood":
			m.albedo_color = Color("#b59a7e")
			m.albedo_texture = TIMBER
		"plaster":
			m.albedo_color = Color("#d1cbbd")
			m.albedo_texture = PLASTER
		"concrete":
			m.albedo_color = Color("#a6aaa5")
			m.albedo_texture = CONCRETE
		"metal":
			m.albedo_color = Color("#626e72")
			m.metallic = 0.65
			m.roughness = 0.48
		"glass":
			m.albedo_color = Color(0.42, 0.65, 0.73, 0.38)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.18
		_:
			m.albedo_color = Color("#aaa59a")
	if m.albedo_texture != null:
		m.uv1_triplanar = true
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	materials[id] = m
	return m

static func _box(parent: Node3D, at: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _mat(material)
	instance.position = at
	parent.add_child(instance)
	return instance

static func _frame(root: Node3D, w: float, h: float, bottom: float, depth: float, material: String, sill: bool) -> void:
	var t := 0.055
	for side in [-1.0, 1.0]:
		_box(root, Vector3(float(side) * (w - t) * 0.5, bottom + h * 0.5, 0), Vector3(t, h, depth), material)
	_box(root, Vector3(0, bottom + h - t * 0.5, 0), Vector3(w - 2.0 * t, t, depth), material)
	if sill:
		_box(root, Vector3(0, bottom + t * 0.5, 0), Vector3(w - 2.0 * t, t, depth), material)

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
	root.set_meta("placement_class", spec["class"])
	match id:
		"door_wood", "door_metal", "door_glass":
			_frame(root, w, h, 0.0, d, "metal" if id != "door_wood" else "wood", false)
			var leaf := Node3D.new()
			leaf.name = "DoorLeaf"
			leaf.position = Vector3(-w * 0.5 + 0.055, 0, 0)
			root.add_child(leaf)
			var span := w - 0.11
			var leaf_h := h - 0.065
			if id == "door_glass":
				_frame(leaf, span, leaf_h, 0.0, 0.055, "metal", true)
				# Move the glass assembly to the centre of the hinged leaf.
				for child in leaf.get_children():
					var part := child as Node3D
					part.position.x += span * 0.5
				_box(leaf, Vector3(span * 0.5, leaf_h * 0.5, 0), Vector3(span - 0.11, leaf_h - 0.11, 0.018), "glass")
			else:
				_box(leaf, Vector3(span * 0.5, leaf_h * 0.5, 0), Vector3(span, leaf_h, 0.045), spec["material"])
				if id == "door_wood":
					for y in [0.55, 1.47]:
						for side in [-1.0, 1.0]:
							_box(leaf, Vector3(span * 0.5, float(y), float(side) * 0.026), Vector3(span - 0.18, 0.64, 0.007), "wood")
			for side in [-1.0, 1.0]:
				_box(leaf, Vector3(span - 0.13, 1.0, float(side) * 0.048), Vector3(0.10, 0.025, 0.045), "metal")
		"window_single", "window_double":
			var bottom := 0.90
			var window_h := h - bottom
			_frame(root, w, window_h, bottom, d, "metal", true)
			_box(root, Vector3(0, bottom - 0.035, 0), Vector3(w, 0.07, d), "concrete")
			var count := 2 if id == "window_double" else 1
			var pane_w := (w - 0.11) / float(count)
			for i in range(count):
				_box(root, Vector3(-w * 0.5 + 0.055 + pane_w * (float(i) + 0.5), bottom + window_h * 0.5, 0), Vector3(pane_w - 0.025, window_h - 0.11, 0.018), "glass")
			if count == 2:
				_box(root, Vector3(0, bottom + window_h * 0.5, 0), Vector3(0.045, window_h - 0.11, 0.07), "metal")
		"wall_plaster", "wall_concrete":
			_box(root, Vector3(0, h * 0.5, 0), size, spec["material"])
			if id == "wall_plaster":
				for side in [-1.0, 1.0]:
					_box(root, Vector3(0, 0.06, float(side) * (d * 0.5 - 0.008)), Vector3(w, 0.12, 0.016), "wood")
		"stairs_straight":
			# Fifteen risers, 20 cm high and 28 cm deep. A visual module;
			# no automatic navigation or collision is installed.
			for i in range(15):
				var step_h := h * float(i + 1) / 15.0
				var run := d / 15.0
				_box(root, Vector3(0, step_h * 0.5, -d * 0.5 + run * (float(i) + 0.5)), Vector3(w, step_h, run), "concrete")
		"railing_metal", "fence_panel", "gate_metal":
			var thickness := 0.045
			_frame(root, w, h, 0.0, d, "metal", true)
			var count := maxi(2, int(w / 0.16))
			for i in range(1, count):
				_box(root, Vector3(-w * 0.5 + w * float(i) / float(count), h * 0.5, 0), Vector3(thickness, h - 0.11, thickness), "metal")
		"roof_flat":
			_box(root, Vector3(0, h * 0.5, 0), size, "concrete")
	return root

# Static solid proxies only. Openings and floor links have explicit placement
# classes and must be resolved by their owning map/interaction systems.
static func solid_footprint(id: String) -> Rect2:
	var spec := specification(id)
	if spec.is_empty() or spec["class"] != "solid":
		return Rect2()
	var size: Vector3 = spec["size"]
	var footprint := Vector2(size.x, size.z)
	return Rect2(-footprint * 0.5, footprint)
