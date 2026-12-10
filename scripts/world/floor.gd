extends Node2D
class_name TacticalFloor

@export var floor_id: StringName = &"ground"
@export var floor_label: String = "Ground Floor"
@export var floor_elevation: float = 0.0

const WorldScale = preload("res://scripts/world/world_scale.gd")
const ROOM_SIZE := WorldScale.BUILDING_METERS * WorldScale.UNITS_PER_METER
const WALL_THICKNESS := WorldScale.WALL_METERS * WorldScale.UNITS_PER_METER
const EnvironmentVisual = preload("res://scripts/rendering/environment_visual.gd")
const InteriorLayout = preload("res://scripts/world/interior_layout.gd")
const FurnitureProjection = preload("res://scripts/rendering/furniture_projection.gd")
var furniture_projections: Dictionary = {}
var wall_visual_cache: Dictionary = {}
@export var legacy_test_layout := false
# Small furnishing zone in the previously unused lower-right corner.
# Each visible solid shares its exact rectangle with collision.
const FURNITURE := [
	{"id": "Cabinet", "kind": "cabinet", "bounds": Rect2(Vector2(300, 224), WorldScale.CABINET_METERS * WorldScale.UNITS_PER_METER)},
	{"id": "Sofa", "kind": "sofa", "bounds": Rect2(Vector2(370, 80), WorldScale.SOFA_METERS * WorldScale.UNITS_PER_METER)}
]


func furniture_specs() -> Array:
	return FURNITURE.duplicate(true) if legacy_test_layout else InteriorLayout.furniture_specs(floor_id == &"upper")


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if not legacy_test_layout:
		var geometry := get_node("Geometry")
		for child in geometry.get_children():
			geometry.remove_child(child)
			child.free()
		for spec in InteriorLayout.wall_specs():
			_add_solid(geometry, spec)
	var body := StaticBody2D.new()
	body.name = "Furniture"
	body.collision_layer = 1
	body.collision_mask = 0
	for spec in furniture_specs():
		_add_solid(body, spec)
	add_child(body)
	if not legacy_test_layout and DisplayServer.get_name() != "headless":
		for spec in furniture_specs():
			var id: String = spec["id"]
			var key := "Cabinet" if id == "BedroomCabinet" else id
			if FurnitureProjection.source_for(id) == null:
				continue
			if not furniture_projections.has(key):
				var projection := FurnitureProjection.new()
				var footprint: Rect2 = spec["bounds"]
				projection.configure(id, footprint.size)
				add_child(projection)
				furniture_projections[key] = projection
				projection.projection_ready.connect(queue_redraw)
				projection.build()
			else:
				var projection: FurnitureProjection = furniture_projections[key]
				if not projection.projection_ready.is_connected(queue_redraw):
					projection.projection_ready.connect(queue_redraw)
	_build_wall_visual_cache()
	queue_redraw()


func _add_solid(parent: Node, spec: Dictionary) -> void:
	var bounds: Rect2 = spec["bounds"]
	var collision := CollisionShape2D.new()
	collision.name = spec["id"]
	var shape := RectangleShape2D.new()
	shape.size = bounds.size
	collision.shape = shape
	collision.position = bounds.get_center()
	parent.add_child(collision)


func _draw() -> void:
	var room := Rect2(-ROOM_SIZE * 0.5, ROOM_SIZE)
	draw_rect(room.grow(44), Color("#263338"))
	draw_rect(room.grow(12), Color("#252d2e"))
	EnvironmentVisual.draw_surface(self, room, EnvironmentVisual.CONCRETE, Color("#b9c2c0"), 256.0)
	if not legacy_test_layout:
		_draw_connected_rooms()
		_draw_solids()
		return
	# Material zones are decorative, not walls or new navigation regions.
	var partition := get_node("Geometry/Partition") as CollisionShape2D
	var edge := partition.position.x + WALL_THICKNESS * 0.5
	EnvironmentVisual.draw_surface(self, Rect2(Vector2(-446, -296), Vector2(partition.position.x - 14.0 + 446.0, 256)), EnvironmentVisual.WOOD)
	EnvironmentVisual.draw_surface(self, Rect2(Vector2(edge, -296), Vector2(446.0 - edge, 256)), EnvironmentVisual.TILE)
	EnvironmentVisual.draw_surface(self, Rect2(256, 70, 190, 226), EnvironmentVisual.WOOD, Color("#d1c6b5"))
	EnvironmentVisual.draw_rug(self, Rect2(274, 117, 100, 94), Color("#586b68") if floor_id == &"ground" else Color("#77635b"))
	# Soft room lighting is static and does not modify the physics geometry.
	EnvironmentVisual.draw_room_light(self, Rect2(-446, -296, partition.position.x + 432.0, 256.0), Color(1.0, 0.89, 0.72, 0.10))
	EnvironmentVisual.draw_room_light(self, Rect2(edge, -296, 446.0 - edge, 256.0), Color(0.83, 0.91, 1.0, 0.09))
	EnvironmentVisual.draw_room_light(self, Rect2(-446, -40, 892, 336), Color(1.0, 0.93, 0.81, 0.055))
	_draw_solids()


func _draw_connected_rooms() -> void:
	for spec in InteriorLayout.ROOM_SPECS:
		var bounds: Rect2 = spec["bounds"]
		var tiled: bool = spec["material"] == "tile"
		EnvironmentVisual.draw_surface(self, bounds, EnvironmentVisual.TILE if tiled else EnvironmentVisual.WOOD, Color("#b7c5c5") if tiled else Color("#c0b6a6"), 200.0)
		EnvironmentVisual.draw_room_light(self, bounds, Color(0.86, 0.94, 1.0, 0.09) if tiled else Color(1.0, 0.9, 0.75, 0.085))
	EnvironmentVisual.draw_rug(self, Rect2(-405, 60, 170, 135), Color("#596960"))
	EnvironmentVisual.draw_rug(self, Rect2(165, 120, 130, 80), Color("#77635b"))
	for spec in InteriorLayout.OPENINGS:
		if spec["id"] == "window":
			continue
		var center: Vector2 = spec["position"]
		var size := Vector2(InteriorLayout.OPENING, WALL_THICKNESS) if spec["horizontal"] else Vector2(WALL_THICKNESS, InteriorLayout.OPENING)
		EnvironmentVisual.draw_surface(self, Rect2(center - size * 0.5, size), EnvironmentVisual.WOOD, Color("#b6a58e"), 120.0)


func _draw_solids() -> void:
	_draw_joined_wall_shadows()
	for spec in furniture_specs():
		EnvironmentVisual.draw_contact_shadow(self, spec["bounds"], 9.0)
	_draw_joined_walls()
	for spec in furniture_specs():
		var bounds: Rect2 = spec["bounds"]
		var projected_texture: Texture2D = null
		var key: String = "Cabinet" if spec["id"] == "BedroomCabinet" else spec["id"]
		var projection: FurnitureProjection = furniture_projections.get(key)
		if is_instance_valid(projection):
			projected_texture = projection.texture()
		if projected_texture != null:
			draw_texture_rect(projected_texture, bounds, false)
		else:
			EnvironmentVisual.draw_furniture(self, bounds, spec["kind"])
	EnvironmentVisual.draw_stairs(self, Vector2(310, -180), floor_id == &"ground")


# Render-only orthogonal union. Collision rectangles and door apertures stay
# authoritative. Split at every edge, then keep only the occupied cells.

static func _wall_grid(rects: Array[Rect2], margin: Vector4 = Vector4.ZERO) -> Dictionary:
	var xs: Array[float] = []
	var ys: Array[float] = []
	for rect in rects:
		for x in [rect.position.x, rect.end.x]:
			for value in [float(x) + margin.x, float(x) - margin.z]:
				if not xs.has(value):
					xs.append(value)
		for y in [rect.position.y, rect.end.y]:
			for value in [float(y) + margin.y, float(y) - margin.w]:
				if not ys.has(value):
					ys.append(value)
	xs.sort()
	ys.sort()
	var filled: Dictionary = {}
	var cells: Array[Rect2] = []
	for j in range(ys.size() - 1):
		for i in range(xs.size() - 1):
			var cell := Rect2(Vector2(xs[i], ys[j]), Vector2(xs[i + 1] - xs[i], ys[j + 1] - ys[j]))
			var center := cell.get_center()
			var keep := false
			if margin == Vector4.ZERO:
				for rect in rects:
					if rect.has_point(center):
						keep = true
						break
			else:
				# The cap is an erosion of the UNION, not an inset of each
				# segment. Junctions retain their full connected center.
				var sample := Rect2(center - Vector2(margin.x, margin.y), Vector2(margin.x + margin.z, margin.y + margin.w))
				var covered := 0.0
				for rect in rects:
					covered += rect.intersection(sample).get_area()
				keep = covered >= sample.get_area() - 0.001
			if keep:
				filled[Vector2i(i, j)] = true
				cells.append(cell)
	var strips: Array[Rect2] = []
	var edges: Array = []
	# Combine contiguous horizontal cells to reduce fill and hatch draw calls.
	for j in range(ys.size() - 1):
		var start := -1
		for i in range(xs.size()):
			var present := filled.has(Vector2i(i, j))
			if present and start < 0:
				start = i
			elif not present and start >= 0:
				strips.append(Rect2(xs[start], ys[j], xs[i] - xs[start], ys[j + 1] - ys[j]))
				start = -1
	for key in filled:
		var p: Vector2i = key
		var a := Vector2(xs[p.x], ys[p.y])
		var b := Vector2(xs[p.x + 1], ys[p.y + 1])
		if not filled.has(p + Vector2i(0, -1)):
			edges.append([a, Vector2(b.x, a.y), Vector2.UP])
		if not filled.has(p + Vector2i(1, 0)):
			edges.append([Vector2(b.x, a.y), b, Vector2.RIGHT])
		if not filled.has(p + Vector2i(0, 1)):
			edges.append([b, Vector2(a.x, b.y), Vector2.DOWN])
		if not filled.has(p + Vector2i(-1, 0)):
			edges.append([Vector2(a.x, b.y), a, Vector2.LEFT])
	return {"cells": cells, "strips": strips, "edges": edges}


func _build_wall_visual_cache() -> void:
	var rects: Array[Rect2] = []
	for child in get_node("Geometry").get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			rects.append(EnvironmentVisual.bounds_for_shape(child))
	var base := _wall_grid(rects)
	# Fixed camera-facing bevel, in world units, entirely within the solids.
	var margin := Vector4(2.0, 2.0, 5.0, 10.0)
	var base_cells: Array[Rect2] = base["cells"]
	var cap := _wall_grid(base_cells, margin)
	var shadows: Array = []
	for step in range(4, 0, -1):
		var expanded: Array[Rect2] = []
		for rect in rects:
			expanded.append(rect.grow(3.0 * step))
		shadows.append(_wall_grid(expanded)["strips"])
	wall_visual_cache = {"base": base, "cap": cap, "margin": margin, "shadows": shadows}


func _draw_joined_wall_shadows() -> void:
	if wall_visual_cache.is_empty():
		_build_wall_visual_cache()
	for layer in wall_visual_cache["shadows"]:
		for bounds in layer:
			draw_rect(bounds, Color(0.025, 0.044, 0.052, 0.075))


func _draw_wall_surface_cell(bounds: Rect2, tint: Color) -> void:
	# All cells sample the same world-space material, so no UV reset at joints.
	var p := bounds.position
	var q := bounds.end
	var points := PackedVector2Array([p, Vector2(q.x, p.y), q, Vector2(p.x, q.y)])
	var uv := PackedVector2Array()
	for point in points:
		uv.append(point / 180.0)
	draw_colored_polygon(points, tint, uv, EnvironmentVisual.WALL)


func _draw_wall_hatching(bounds: Rect2) -> void:
	# World-anchored diagonal pattern clipped to each disjoint cap cell.
	# x + 0.55*y = constant; no pattern restart at an L, T or cross.
	var first := floori((bounds.position.x + 0.55 * bounds.position.y) / 5.5)
	var last := ceili((bounds.end.x + 0.55 * bounds.end.y) / 5.5)
	for i in range(first, last + 1):
		var intercept := float(i) * 5.5
		var y0 := maxf(bounds.position.y, (intercept - bounds.end.x) / 0.55)
		var y1 := minf(bounds.end.y, (intercept - bounds.position.x) / 0.55)
		if y1 > y0:
			draw_line(Vector2(intercept - 0.55 * y0, y0), Vector2(intercept - 0.55 * y1, y1), Color("#aaa294"), 0.9, false)


func _draw_joined_walls() -> void:
	var base: Dictionary = wall_visual_cache["base"]
	var cap: Dictionary = wall_visual_cache["cap"]
	var margin: Vector4 = wall_visual_cache["margin"]
	for bounds in base["strips"]:
		_draw_wall_surface_cell(bounds, Color("#667c85"))
	# Only exposed contour edges have side faces; internal joins never do.
	for edge in cap["edges"]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var normal: Vector2 = edge[2]
		var depth := margin.x if normal == Vector2.LEFT else margin.y if normal == Vector2.UP else margin.z if normal == Vector2.RIGHT else margin.w
		var offset := normal * depth
		var points := PackedVector2Array([a, b, b + offset, a + offset])
		var uv := PackedVector2Array()
		for point in points:
			uv.append(point / 180.0)
		var tint := Color("#637d8b") if normal == Vector2.DOWN else Color("#526975") if normal == Vector2.RIGHT else Color("#83949a")
		draw_colored_polygon(points, tint, uv, EnvironmentVisual.WALL)
	for bounds in cap["strips"]:
		draw_rect(bounds, Color("#716e66"))
	for bounds in cap["strips"]:
		_draw_wall_hatching(bounds)
	for edge in cap["edges"]:
		draw_line(edge[0], edge[1], Color("#d8cdb6"), 2.0, false)
	for edge in base["edges"]:
		draw_line(edge[0], edge[1], Color(0.12, 0.19, 0.22, 0.60), 0.8, false)
