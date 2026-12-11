extends RefCounted
# Licensed static visual meshes; game collision, routing and existing
# operator occlusion remain independent of these decorative resources.
const ROOT := "res://assets/environment/realistic/"
const KEYS := {"sofa":"sofa","chair":"chair","cabinet":"cabinet","outdoor_shrub":"outdoor_shrub","outdoor_tree":"outdoor_tree","outdoor_bench":"outdoor_bench","bed":"bed","electric_stove":"electric_stove","nightstand":"nightstand","cutting_board":"cutting_board","television":"television","alarm_clock":"alarm_clock","tea_set":"tea_set"}

# Catalog membership is not scene approval. These models stay available
# for inspection, but are not suitable replacements for the current room.
const REVIEW_ONLY := ["bed", "cabinet", "electric_stove", "television", "tea_set", "nightstand"]

static func approved_for_scene(kind: String, id: String) -> bool:
	var key := key_for(kind, id)
	return not key.is_empty() and key not in REVIEW_ONLY

static func key_for(kind: String, id: String) -> String:
	if kind == "table":
		return "coffee_table" if id == "CoffeeTable" else "dining_table"
	return String(KEYS.get(kind,""))

static func path_for(kind: String, id: String) -> String:
	var key := key_for(kind,id)
	return ROOT + key + "/model.gltf" if not key.is_empty() else ""

static func _bounds(root: Node3D, reference: Node3D) -> AABB:
	var result := AABB()
	var found := false
	var parts := root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D:
		parts.push_front(root)
	for child in parts:
		var part := child as MeshInstance3D
		if part.mesh == null:
			continue
		var local_transform := reference.global_transform.affine_inverse() * part.global_transform
		var box: AABB = local_transform * part.get_aabb()
		result = result.merge(box) if found else box
		found = true
	return result

# A specific room trial, not global approval of previously rejected replacements.
# Measured from the actual Phase 0 benchmark, converted Blender XYZ to Godot XZY.
const BEDROOM_TRIAL := {
	"Bed": {"kind":"bed", "yaw":PI * 0.5, "size":Vector3(0.8548,1.1273,1.9726)},
	"BedroomNightstand": {"kind":"nightstand", "yaw":0.0, "size":Vector3(0.5046,0.6155,0.5087)},
	"BedroomCabinet": {"kind":"cabinet", "yaw":0.0, "size":Vector3(1.1411,1.8813,0.4881)}
}

static func attach_room_trial(parent: Node3D, id: String, footprint: Vector2) -> Node3D:
	if not BEDROOM_TRIAL.has(id):
		return null
	var profile: Dictionary = BEDROOM_TRIAL[id]
	var visual := attach(parent, String(profile["kind"]), id, footprint, float(profile["yaw"]), true)
	if visual == null:
		return null
	var measured := _bounds(visual, parent)
	var expected: Vector3 = profile["size"]
	var error := (measured.size - expected).abs()
	if not measured.has_volume() or maxf(error.x, maxf(error.y,error.z)) > 0.035 or absf(measured.position.y) > 0.005 or measured.size.x > footprint.x + 0.005 or measured.size.z > footprint.y + 0.005:
		print("ROOM_TRIAL_REJECTED ", id, " measured=", measured.size, " expected=", expected)
		visual.free()
		return null
	visual.set_meta("room_trial", true)
	print("ROOM_TRIAL_NATIVE ", id, " dimensions=", measured.size)
	return visual

static func attach(parent: Node3D, kind: String, id: String, footprint: Vector2, fixed_yaw: float = INF, native_scale: bool = false) -> Node3D:
	var path := path_for(kind,id)
	if path.is_empty() or not ResourceLoader.exists(path) or footprint.x <= 0.0 or footprint.y <= 0.0:
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var model := scene.instantiate() as Node3D
	if model == null:
		return null
	var wrapper := Node3D.new()
	wrapper.name = "LicensedVisual"
	parent.add_child(wrapper)
	var pivot := Node3D.new()
	wrapper.add_child(pivot)
	pivot.add_child(model)
	var bounds := _bounds(model,wrapper)
	if not bounds.has_volume():
		wrapper.free()
		return null
	var direct := minf(footprint.x / bounds.size.x,footprint.y / bounds.size.z)
	var turned := minf(footprint.x / bounds.size.z,footprint.y / bounds.size.x)
	if is_finite(fixed_yaw):
		pivot.rotation.y = fixed_yaw
		bounds = _bounds(model,wrapper)
	elif turned > direct:
		pivot.rotation.y = PI * 0.5
		bounds = _bounds(model,wrapper)
	var fit := minf(footprint.x / bounds.size.x,footprint.y / bounds.size.z)
	# Uniform scale protects real proportions; bottom sits at floor height.
	pivot.position = -Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	wrapper.scale = Vector3.ONE * (1.0 if native_scale else fit)
	wrapper.set_meta("source","Poly Haven / CC0")
	wrapper.set_meta("visual_asset",key_for(kind,id))
	return wrapper
