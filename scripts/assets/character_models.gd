extends RefCounted
# Original character appearance presets, independent of AI and gameplay.
# Joint hierarchy follows the existing +X forward, Y up convention.
const MeshProfiles = preload("res://scripts/rendering/operator_mesh_library.gd")
const CLOTH_N = preload("res://assets/environment/licensed/cotton_jersey_nor_gl_1k.jpg")
const SPECS := {
	"police_patrol": {"height": 1.78, "shirt": "#354b65", "pants": "#303d4e", "skin": "#b9957b", "hair": "#3b3029", "headwear": "cap", "vest": true},
	"police_response": {"height": 1.80, "shirt": "#343e49", "pants": "#343e49", "skin": "#b7a18f", "hair": "#38312c", "headwear": "helmet", "vest": true},
	"police_medic": {"height": 1.73, "shirt": "#3f514d", "pants": "#343f40", "skin": "#986d54", "hair": "#2c2623", "headwear": "cap", "vest": true},
	"civilian_casual": {"height": 1.74, "shirt": "#687e85", "pants": "#3e5068", "skin": "#c49c80", "hair": "#40352c", "headwear": "hair", "vest": false},
	"civilian_office": {"height": 1.82, "shirt": "#c2c7c4", "pants": "#444949", "skin": "#93694f", "hair": "#292722", "headwear": "hair", "vest": false},
	"civilian_worker": {"height": 1.76, "shirt": "#a99266", "pants": "#535a54", "skin": "#ad8269", "hair": "#4e3b2e", "headwear": "hardhat", "vest": false},
	"civilian_jacket": {"height": 1.65, "shirt": "#75665c", "pants": "#333e4c", "skin": "#d1ac90", "hair": "#594432", "headwear": "hair", "vest": false}
}
static var materials: Dictionary = {}
static var meshes: Dictionary = {}

static func ids() -> Array:
	return SPECS.keys()

static func specification(id: String) -> Dictionary:
	return SPECS.get(id, {}).duplicate(true)

static func _material(color: String, cloth: bool) -> StandardMaterial3D:
	var key := color + str(cloth)
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color)
		m.roughness = 0.86 if cloth else 0.58
		if cloth:
			m.normal_enabled = true
			m.normal_texture = CLOTH_N
			m.normal_scale = 0.16
		materials[key] = m
	return materials[key]

static func _pivot(parent: Node3D, id: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.position = at
	parent.add_child(node)
	return node

static func _part(parent: Node3D, id: String, at: Vector3, dimensions: Vector3, color: String, cloth: bool = false, shape: String = "rounded") -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = id
	if MeshProfiles.has_profile(id):
		part.mesh = MeshProfiles.mesh_for(id)
	else:
		if not meshes.has(shape):
			if shape == "box":
				var box := BoxMesh.new()
				box.size = Vector3.ONE
				meshes[shape] = box
			else:
				var sphere := SphereMesh.new()
				sphere.radius = 0.5
				sphere.height = 1.0
				sphere.radial_segments = 24
				sphere.rings = 12
				meshes[shape] = sphere
		part.mesh = meshes[shape]
	part.scale = dimensions
	part.position = at
	part.material_override = _material(color, cloth)
	parent.add_child(part)
	return part

static func build(id: String) -> Node3D:
	var spec := specification(id)
	if spec.is_empty():
		return null
	var root := Node3D.new()
	root.name = id
	root.set_meta("asset_id", id)
	root.set_meta("height_metres", spec["height"])
	var body := _pivot(root, "Body", Vector3.ZERO)
	# All presets share one proportioned bind hierarchy. Scaling represents
	# character height only and does not modify gameplay collision.
	body.scale = Vector3.ONE * float(spec["height"]) / 1.80
	var shirt: String = spec["shirt"]
	var pants: String = spec["pants"]
	var skin: String = spec["skin"]
	var hair: String = spec["hair"]
	var headwear: String = spec["headwear"]
	var torso := _pivot(body, "TorsoPivot", Vector3(0, 0.92, 0))
	_part(torso, "Waist", Vector3(0, 0, 0), Vector3(0.27, 0.22, 0.35), pants, true)
	_part(torso, "Torso", Vector3(-0.015, 0.27, 0), Vector3(0.28, 0.53, 0.40), shirt, true)
	_part(torso, "Neck", Vector3(0.01, 0.56, 0), Vector3(0.14, 0.16, 0.15), skin)
	_part(torso, "Face", Vector3(0.025, 0.70, 0), Vector3(0.21, 0.27, 0.205), skin)
	_part(torso, "Hair", Vector3(-0.02, 0.78, 0), Vector3(0.22, 0.19, 0.218), hair)
	if headwear == "helmet" or headwear == "hardhat":
		var color := "#a49143" if headwear == "hardhat" else "#545c58"
		_part(torso, "Helmet", Vector3(0, 0.77, 0), Vector3(0.27, 0.22, 0.26), color)
		_part(torso, "HelmetRim", Vector3(0.03, 0.71, 0), Vector3(0.28, 0.035, 0.28), color)
	elif headwear == "cap":
		_part(torso, "Cap", Vector3(0, 0.80, 0), Vector3(0.235, 0.13, 0.23), shirt)
		_part(torso, "CapPeak", Vector3(0.115, 0.75, 0), Vector3(0.15, 0.025, 0.18), "#28343c")
	if spec["vest"]:
		_part(torso, "VestFront", Vector3(0.12, 0.27, 0), Vector3(0.12, 0.39, 0.34), "#454d50", true)
		_part(torso, "VestBack", Vector3(-0.15, 0.28, 0), Vector3(0.10, 0.40, 0.34), "#454d50", true)
		_part(torso, "Belt", Vector3(0, 0.03, 0), Vector3(0.30, 0.07, 0.37), "#262d30", false, "box")
		_part(torso, "Badge", Vector3(0.185, 0.38, -0.08), Vector3(0.012, 0.045, 0.04), "#b2b9bc", false, "box")
	for side in [-1.0, 1.0]:
		var sign_value := float(side)
		var suffix := "L" if side < 0.0 else "R"
		var shoulder := _pivot(torso, "Shoulder" + suffix, Vector3(-0.01, 0.43, sign_value * 0.225))
		_part(shoulder, "Arm", Vector3(0, -0.145, 0), Vector3(0.15, 0.32, 0.145), shirt, true)
		var elbow := _pivot(shoulder, "Elbow", Vector3(0, -0.29, 0))
		_part(elbow, "Forearm", Vector3(0, -0.115, 0), Vector3(0.12, 0.25, 0.12), shirt, true)
		_part(elbow, "Hand", Vector3(0.012, -0.255, 0), Vector3(0.10, 0.14, 0.105), skin)
		var hip := _pivot(body, "Hip" + suffix, Vector3(0, 0.89, sign_value * 0.105))
		_part(hip, "Thigh", Vector3(0, -0.205, 0), Vector3(0.18, 0.44, 0.17), pants, true)
		var knee := _pivot(hip, "Knee", Vector3(0, -0.425, 0))
		_part(knee, "Shin", Vector3(0, -0.19, 0), Vector3(0.145, 0.40, 0.14), pants, true)
		var ankle := _pivot(knee, "Ankle", Vector3(0, -0.385, 0))
		_part(ankle, "Shoe", Vector3(0.055, 0, 0), Vector3(0.27, 0.15, 0.16), "#252c30")
	return root
