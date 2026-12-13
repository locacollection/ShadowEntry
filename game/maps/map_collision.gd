extends RefCounted
## Physics consumes the same dimensions as the world builder.
const Geometry = preload("res://game/maps/map_geometry.gd")
const Document = preload("res://game/maps/map_document.gd")
const MOVEMENT_LAYER := Geometry.MOVEMENT_LAYER
const VISION_LAYER := Geometry.VISION_LAYER
const COVER_LAYER := Geometry.COVER_LAYER

static func build(data: Dictionary) -> Node3D:
	if not Document.validate(data).is_empty():
		return null
	var root := Node3D.new()
	root.name = "MapCollision"
	for piece in Geometry.pieces(data):
		var mask := int(piece["channels"])
		if mask == 0:
			continue
		var body := StaticBody3D.new()
		body.name = piece["id"]
		body.position = piece["center"]
		body.rotation.y = piece["yaw"]
		body.collision_layer = mask
		body.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = piece["size"]
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		root.add_child(body)
	return root
