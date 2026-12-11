extends RefCounted
const Library = preload("res://scripts/assets/realistic_visuals.gd")
const ROOT := "res://assets/environment/blender_runtime/"

static func attach(parent: Node3D, kind: String, palette: String, footprint: Vector2) -> Node3D:
	if kind not in ["bed","nightstand","cabinet"] or palette not in ["sage","slate"]:
		return null
	var path := ROOT + palette + "_" + kind + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var visual := scene.instantiate() as Node3D
	if visual == null:
		return null
	visual.name = "BlenderRuntime"
	parent.add_child(visual)
	var bounds := Library._bounds(visual, parent)
	if not bounds.has_volume() or bounds.size.x > footprint.x + 0.005 or bounds.size.z > footprint.y + 0.005 or absf(bounds.position.y) > 0.005 or absf(bounds.get_center().x) > 0.005 or absf(bounds.get_center().z) > 0.005:
		visual.free()
		return null
	visual.set_meta("blender_palette", palette)
	return visual
