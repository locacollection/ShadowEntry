extends RefCounted
# A0.6: original static vehicle meshes. Metres, Y up, nose towards +Z.
# The centred footprint is a placement proxy; vehicles do not install physics.
const SPECS := {
	"sedan": {"size": Vector3(1.82, 1.48, 4.65), "body": "sedan", "paint": "silver", "wheel": 0.32},
	"hatchback": {"size": Vector3(1.76, 1.50, 4.10), "body": "hatch", "paint": "blue", "wheel": 0.31},
	"suv": {"size": Vector3(1.95, 1.79, 4.80), "body": "suv", "paint": "green", "wheel": 0.37},
	"police_sedan": {"size": Vector3(1.86, 1.63, 4.80), "body": "sedan", "paint": "white", "wheel": 0.33, "police": true},
	"police_suv": {"size": Vector3(1.98, 1.98, 4.95), "body": "suv", "paint": "white", "wheel": 0.38, "police": true},
	"cargo_van": {"size": Vector3(2.02, 2.45, 5.40), "body": "van", "paint": "white", "wheel": 0.37},
	"pickup": {"size": Vector3(1.95, 1.80, 5.35), "body": "pickup", "paint": "sand", "wheel": 0.37},
	"delivery_truck": {"size": Vector3(2.30, 3.15, 6.50), "body": "truck", "paint": "white", "wheel": 0.44},
	"abandoned_sedan": {"size": Vector3(1.82, 1.48, 4.65), "body": "sedan", "paint": "weathered", "wheel": 0.32}
}
static var materials: Dictionary = {}
static var meshes: Dictionary = {}

static func ids() -> Array:
	return SPECS.keys()

static func specification(id: String) -> Dictionary:
	return SPECS.get(id, {}).duplicate(true)

static func solid_footprint(id: String) -> Rect2:
	var spec := specification(id)
	if spec.is_empty():
		return Rect2()
	var size: Vector3 = spec["size"]
	var bounds := Vector2(size.x, size.z)
	return Rect2(-bounds * 0.5, bounds)

static func _mat(id: String) -> StandardMaterial3D:
	if materials.has(id):
		return materials[id]
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.42
	match id:
		"silver":
			mat.albedo_color = Color("#a6adb0")
			mat.metallic = 0.62
		"blue":
			mat.albedo_color = Color("#3d566c")
			mat.metallic = 0.48
		"green":
			mat.albedo_color = Color("#58665c")
			mat.metallic = 0.42
		"white":
			mat.albedo_color = Color("#d9dcd7")
		"sand":
			mat.albedo_color = Color("#a49881")
		"weathered":
			mat.albedo_color = Color("#8a7361")
			mat.roughness = 0.95
		"glass":
			# Dark reflective opaque glazing avoids sorting problems in top view.
			mat.albedo_color = Color("#344a55")
			mat.metallic = 0.45
			mat.roughness = 0.19
		"rubber":
			mat.albedo_color = Color("#24292a")
			mat.roughness = 0.98
		"steel":
			mat.albedo_color = Color("#9ca3a1")
			mat.metallic = 0.75
			mat.roughness = 0.39
		"headlamp":
			mat.albedo_color = Color("#dce5df")
			mat.roughness = 0.22
		"tail", "red":
			mat.albedo_color = Color("#a92d2f")
			mat.roughness = 0.24
		"blue_light":
			mat.albedo_color = Color("#365ca3")
			mat.roughness = 0.24
		"police_band":
			mat.albedo_color = Color("#273d56")
		_:
			mat.albedo_color = Color("#535b59")
	if id == "glass":
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	materials[id] = mat
	return mat

static func _piece(parent: Node3D, mesh: Mesh, at: Vector3, material: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.material_override = _mat(material)
	parent.add_child(part)
	return part

static func _box(parent: Node3D, at: Vector3, size: Vector3, material: String) -> MeshInstance3D:
	var key := "box:" + str(size)
	if not meshes.has(key):
		var shape := BoxMesh.new()
		shape.size = size
		meshes[key] = shape
	return _piece(parent, meshes[key], at, material)

static func _wheel(parent: Node3D, at: Vector3, radius: float, width: float, side: float) -> void:
	var key := "tire:" + str(Vector2(radius, width))
	if not meshes.has(key):
		var tire := CylinderMesh.new()
		tire.top_radius = radius
		tire.bottom_radius = radius
		tire.height = width
		tire.radial_segments = 32
		meshes[key] = tire
	var wheel_part := _piece(parent, meshes[key], at, "rubber")
	wheel_part.rotation.z = PI * 0.5
	var rim_key := "rim:" + str(radius)
	if not meshes.has(rim_key):
		var rim := CylinderMesh.new()
		rim.top_radius = radius * 0.62
		rim.bottom_radius = radius * 0.62
		rim.height = 0.022
		rim.radial_segments = 24
		meshes[rim_key] = rim
	var hub := _piece(parent, meshes[rim_key], at + Vector3(side * (width * 0.5 + 0.005), 0, 0), "steel")
	hub.rotation.z = PI * 0.5

# Bevelled body shell from cross-sections. Each section stores
# z, half-width, base height, top height, and corner bevel.
static func _ring(section: Vector4, bevel: float) -> Array[Vector3]:
	var z := section.x
	var w := section.y
	var low := section.z
	var high := section.w
	var b := minf(bevel, minf(w * 0.45, (high - low) * 0.42))
	return [
		Vector3(-w+b, low, z), Vector3(w-b, low, z),
		Vector3(w, low+b, z), Vector3(w, high-b, z),
		Vector3(w-b, high, z), Vector3(-w+b, high, z),
		Vector3(-w, high-b, z), Vector3(-w, low+b, z)
	]

static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _shell(parent: Node3D, sections: Array, bevel: float, material: String) -> void:
	var key := "shell:" + str(sections) + ":" + str(bevel)
	if not meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(sections.size() - 1):
			var a := _ring(sections[i], bevel)
			var b := _ring(sections[i+1], bevel)
			for j in range(8):
				var k := (j+1) % 8
				_triangle(st, a[j], b[k], a[k])
				_triangle(st, a[j], b[j], b[k])
		for end_index in [0, sections.size()-1]:
			var section: Vector4 = sections[end_index]
			var ring := _ring(section, bevel)
			var center := Vector3(0, (section.z+section.w)*0.5, section.x)
			for j in range(8):
				var k := (j+1)%8
				if end_index == 0:
					_triangle(st, center, ring[j], ring[k])
				else:
					_triangle(st, center, ring[k], ring[j])
		st.generate_normals()
		meshes[key] = st.commit()
	_piece(parent, meshes[key], Vector3.ZERO, material)

static func _glass_quad(parent: Node3D, points: Array[Vector3]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_triangle(st, points[0], points[1], points[2])
	_triangle(st, points[0], points[2], points[3])
	st.generate_normals()
	_piece(parent, st.commit(), Vector3.ZERO, "glass")

static func _cabin(parent: Node3D, width: float, belt: float, roof: float, rear: float, front: float, rear_roof: float, front_roof: float, paint: String) -> void:
	# Tapered roof and independent sloped window panels with visible pillars.
	var base_w := width * 0.44
	var roof_w := width * 0.36
	var lower := belt + 0.025
	var upper := roof - 0.045
	_box(parent, Vector3(0, roof-0.035, (rear_roof+front_roof)*0.5), Vector3(roof_w*2.0, 0.07, front_roof-rear_roof), paint)
	_glass_quad(parent, [Vector3(-base_w,lower,front),Vector3(base_w,lower,front),Vector3(roof_w,upper,front_roof),Vector3(-roof_w,upper,front_roof)])
	_glass_quad(parent, [Vector3(base_w,lower,rear),Vector3(-base_w,lower,rear),Vector3(-roof_w,upper,rear_roof),Vector3(roof_w,upper,rear_roof)])
	for side in [-1.0,1.0]:
		var s := float(side)
		_glass_quad(parent, [Vector3(s*base_w,lower,rear),Vector3(s*base_w,lower,front),Vector3(s*roof_w,upper,front_roof),Vector3(s*roof_w,upper,rear_roof)])
		var mid_z := (rear+front)*0.5
		var roof_z := (rear_roof+front_roof)*0.5
		# Centre pillar follows the taper; box lies just outside glass.
		var post_low := Vector3(s*base_w,lower,mid_z)
		var post_high := Vector3(s*roof_w,upper,roof_z)
		var offset := post_high-post_low
		var pillar := _box(parent, (post_low+post_high)*0.5, Vector3(0.045,offset.length(),0.085), paint)
		pillar.quaternion = Quaternion(Vector3.UP, offset.normalized())

static func build(id: String) -> Node3D:
	var spec := specification(id)
	if spec.is_empty():
		return null
	var root := Node3D.new()
	root.name = id
	var size: Vector3 = spec["size"]
	var w := size.x
	var h := size.y
	var length := size.z
	var paint: String = spec["paint"]
	var body: String = spec["body"]
	var radius: float = spec["wheel"]
	var police: bool = spec.get("police", false)
	var roof := h - (0.15 if police else 0.0)
	var belt := roof*0.64 if body in ["sedan","hatch","suv","pickup"] else minf(1.25,roof*0.55)
	var half_l := length*0.5
	root.set_meta("asset_id", id)
	root.set_meta("size_metres", size)
	root.set_meta("placement_class", "solid")
	root.set_meta("collision_footprint_metres", Vector2(w,length))
	_shell(root, [
		Vector4(-half_l+0.08,w*0.43,radius*0.86,belt-0.12),
		Vector4(-half_l+0.37,w*0.49,radius*0.78,belt),
		Vector4(-half_l*0.48,w*0.49,radius*0.78,belt),
		Vector4(half_l*0.48,w*0.49,radius*0.78,belt),
		Vector4(half_l-0.35,w*0.48,radius*0.86,belt-0.08),
		Vector4(half_l-0.08,w*0.42,radius*0.91,belt-0.16)
	],0.11,paint)
	var tire_width := 0.22 if body != "truck" else 0.28
	for side in [-1.0,1.0]:
		for axle in [-1.0,1.0]:
			_wheel(root, Vector3(float(side)*(w*0.5-tire_width*0.5),radius,float(axle)*length*0.32), radius, tire_width, float(side))
	if body == "truck":
		_box(root, Vector3(0, (roof+belt)*0.5, -length*0.19), Vector3(w*0.96, roof-belt, length*0.57), paint)
		_cabin(root,w,belt,roof*0.80,length*0.15,length*0.43,length*0.18,length*0.36,paint)
		_box(root, Vector3(0,belt+0.50,-half_l+0.045), Vector3(w*0.89,0.93,0.05), "steel")
	elif body == "van":
		_box(root, Vector3(0,(roof+belt)*0.5,-length*0.16), Vector3(w*0.93,roof-belt,length*0.62), paint)
		_cabin(root,w,belt,roof,length*0.13,length*0.43,length*0.14,length*0.27,paint)
	elif body == "pickup":
		_cabin(root,w,belt,roof,-length*0.07,length*0.31,-length*0.04,length*0.14,paint)
		_box(root, Vector3(0,belt+0.015,-length*0.29), Vector3(w*0.80,0.03,length*0.33), "rubber")
		for side in [-1.0,1.0]:
			_box(root, Vector3(float(side)*w*0.45,belt+0.14,-length*0.29), Vector3(w*0.09,0.28,length*0.36),paint)
		_box(root, Vector3(0,belt+0.14,-half_l+0.12),Vector3(w*0.90,0.28,0.09),paint)
	else:
		var rear := -length*0.23 if body == "sedan" else -length*0.40
		var rear_roof := rear+length*(0.13 if body == "sedan" else 0.045)
		_cabin(root,w,belt,roof,rear,length*0.29,rear_roof,length*0.12,paint)
	for side in [-1.0,1.0]:
		var sx := float(side)
		_box(root, Vector3(sx*w*0.32,belt-0.16,half_l-0.055), Vector3(w*0.23,0.12,0.05),"headlamp")
		_box(root, Vector3(sx*w*0.34,belt-0.17,-half_l+0.055), Vector3(w*0.21,0.11,0.05),"tail")
		_box(root, Vector3(sx*(w*0.5-0.05),belt+0.02,length*0.18), Vector3(0.10,0.095,0.18),"rubber")
		for z in [-0.10,0.12]:
			_box(root, Vector3(sx*(w*0.5-0.015),belt-0.10,length*float(z)), Vector3(0.026,0.035,0.16),"steel")
		if police:
			_box(root, Vector3(sx*(w*0.5-0.022),belt-0.24,0), Vector3(0.03,0.13,length*0.52),"police_band")
	_box(root, Vector3(0,belt-0.25,half_l-0.035), Vector3(w*0.51,0.16,0.055),"rubber")
	for end in [-1.0,1.0]:
		_box(root, Vector3(0,radius*1.16,float(end)*(half_l-0.035)), Vector3(w*0.89,0.13,0.07),"rubber")
		_box(root, Vector3(0,radius*1.40,float(end)*(half_l-0.017)), Vector3(0.34,0.10,0.034),"white")
	if police:
		_box(root, Vector3(0,roof+0.035,0), Vector3(w*0.65,0.07,0.23),"rubber")
		_box(root, Vector3(-w*0.17,roof+0.11,0), Vector3(w*0.28,0.08,0.21),"red")
		_box(root, Vector3(w*0.17,roof+0.11,0), Vector3(w*0.28,0.08,0.21),"blue_light")
	if id == "abandoned_sedan":
		_box(root, Vector3(0.22,belt+0.003,length*0.35), Vector3(0.28,0.006,0.40),"weathered")
	return root
