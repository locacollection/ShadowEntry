extends Node2D
class_name TacticalFloor

@export var floor_id: StringName = &"ground"
@export var floor_label: String = "Ground Floor"
@export var floor_elevation: float = 0.0

const WorldScale = preload("res://scripts/world/world_scale.gd")
const WallSection = preload("res://scripts/rendering/wall_section_profile.gd")
const ROOM_SIZE := WorldScale.BUILDING_METERS * WorldScale.UNITS_PER_METER
const WALL_THICKNESS := WorldScale.WALL_METERS * WorldScale.UNITS_PER_METER
const EnvironmentVisual = preload("res://scripts/rendering/environment_visual.gd")
const InteriorLayout = preload("res://scripts/world/interior_layout.gd")
const LightingProfile = preload("res://scripts/rendering/map_lighting_profile.gd")
const SharedFurnitureScene = preload("res://scripts/rendering/shared_furniture_scene.gd")
const GroundShadow = preload("res://scripts/rendering/ground_shadow.gd")
var directional_wall_shadows: Array[PackedVector2Array] = []
var directional_prop_shadows: Array[PackedVector2Array] = []
var furniture_scene: SharedFurnitureScene
var legacy_render_suspended := false
var wall_visual_cache: Dictionary = {}
# Overhead perspective: floor coordinates remain the gameplay plane (height 0).
# Rendered cutaway height in the same units as the floor (80 units/metre).
# A high overhead camera with a low optical center reveals room-facing sides.
const WALL_RENDER_HEIGHT := WorldScale.WALL_CUTAWAY_METERS * WorldScale.UNITS_PER_METER
const WALL_VISUAL_INSET := 6.0
# Preserve the existing minimum virtual camera height of 5 metres.
const MAX_WALL_HEIGHT_RATIO := WorldScale.WALL_CUTAWAY_METERS / 5.0
const VERTICAL_FOV := 36.0
const PERSPECTIVE_SCREEN_BIAS := 0.20
var wall_camera_center := Vector2.ZERO
var wall_projection_scale := 1.0
var wall_cap_layer: Node2D
@export var legacy_test_layout := false
var environment_variant := 0
const EnvironmentMode = preload("res://scripts/world/environment_mode.gd")
# Small furnishing zone in the previously unused lower-right corner.
# Each visible solid shares its exact rectangle with collision.
const FURNITURE := [
	{"id": "Cabinet", "kind": "cabinet", "bounds": Rect2(Vector2(300, 224), WorldScale.CABINET_METERS * WorldScale.UNITS_PER_METER)},
	{"id": "Sofa", "kind": "sofa", "bounds": Rect2(Vector2(370, 80), WorldScale.SOFA_METERS * WorldScale.UNITS_PER_METER)}
]


func furniture_specs() -> Array:
	return FURNITURE.duplicate(true) if legacy_test_layout else EnvironmentMode.furniture(floor_id == &"upper", environment_variant)


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
	_build_wall_visual_cache()
	if not legacy_test_layout and DisplayServer.get_name() != "headless":
		furniture_scene = SharedFurnitureScene.new()
		furniture_scene.preview_art = environment_variant != EnvironmentMode.CLASSIC
		add_child(furniture_scene)
		furniture_scene.projection_ready.connect(_on_shared_scene_ready)
		furniture_scene.build(furniture_specs(), wall_visual_cache["base"], WALL_RENDER_HEIGHT, ground_surface_specs(), LightingProfile.zones_for_rooms(InteriorLayout.ROOM_SPECS), outdoor_art_specs())
	_build_directional_shadows()
	# Keep the continuous top plane above props, below operator markers.
	wall_cap_layer = Node2D.new()
	wall_cap_layer.name = "WallCapOverlay"
	wall_cap_layer.z_index = 2
	add_child(wall_cap_layer)
	wall_cap_layer.draw.connect(_draw_wall_caps)
	wall_cap_layer.queue_redraw()
	_update_wall_camera()
	queue_redraw()


func _on_shared_scene_ready() -> void:
	queue_redraw()
	if is_instance_valid(wall_cap_layer):
		wall_cap_layer.queue_redraw()

func _shared_walls_ready() -> bool:
	return is_instance_valid(furniture_scene) and furniture_scene.walls_in_scene and furniture_scene.ready_image


func _shared_ground_ready() -> bool:
	return _shared_walls_ready() and furniture_scene.ground_in_scene

# Every ground material uses the same map coordinates as the 2D fallback.
# Heights in metres are intentionally tiny; no new physical blockers.
# Outside the current floor registry rectangle; no new route blockers.
func outdoor_art_specs() -> Array:
	if floor_id != &"ground" or legacy_test_layout:
		return []
	return [
		{"id":"ShrubWest", "kind":"outdoor_shrub", "position":Vector2(-760,-190), "size":Vector2(1.9,1.3), "yaw":0.35},
		{"id":"ShrubEast", "kind":"outdoor_shrub", "position":Vector2(760,120), "size":Vector2(1.7,1.2), "yaw":2.1},
		{"id":"TreeWest", "kind":"outdoor_tree", "position":Vector2(-850,70), "size":Vector2(2.0,2.0), "yaw":0.8},
		{"id":"BenchEast", "kind":"outdoor_bench", "position":Vector2(820,382), "size":Vector2(1.2,0.55), "yaw":0.0}
	]

func ground_surface_specs() -> Array:
	var specs: Array = [
		{"id": "ExteriorApron", "bounds": Rect2(-ROOM_SIZE * 0.5, ROOM_SIZE).grow(44.0), "material": "concrete", "tint": Color("#67797d"), "repeat": 256.0, "height": -0.018, "light_layer": LightingProfile.OUTSIDE_LAYER},
		{"id": "Foundation", "bounds": Rect2(-ROOM_SIZE * 0.5, ROOM_SIZE), "material": "concrete", "tint": Color("#b9c2c0"), "repeat": 256.0, "height": -0.008, "light_layer": LightingProfile.ARCHITECTURE_LAYER}
	]
	if floor_id == &"ground":
		# Visual-only landscape underneath the existing foundation. The road is
		# outside the building apron; no new collision or mission access points.
		var exterior := Rect2(-ROOM_SIZE * 0.5, ROOM_SIZE).grow(620.0)
		specs.push_front({"id": "Landscape", "bounds": exterior, "material": "grass", "tint": Color("#c9c5ad"), "repeat": 160.0, "height": -0.045, "light_layer": LightingProfile.OUTSIDE_LAYER})
		specs.append({"id": "Street", "bounds": Rect2(exterior.position.x, 416.0, exterior.size.x, 280.0), "material": "asphalt", "tint": Color("#c6c4bf"), "repeat": 168.0, "height": -0.030, "light_layer": LightingProfile.OUTSIDE_LAYER})
		specs.append({"id": "Sidewalk", "bounds": Rect2(exterior.position.x, 354.0, exterior.size.x, 62.0), "material": "concrete", "tint": Color("#b7b2a5"), "repeat": 144.0, "height": -0.022, "light_layer": LightingProfile.OUTSIDE_LAYER})
		specs.append({"id": "Driveway", "bounds": Rect2(290.0, 354.0, 168.0, 62.0), "material": "concrete", "tint": Color("#b6b1a5"), "repeat": 144.0, "height": -0.020, "light_layer": LightingProfile.OUTSIDE_LAYER})
	for index in range(InteriorLayout.ROOM_SPECS.size()):
		var room: Dictionary = InteriorLayout.ROOM_SPECS[index]
		var tiled: bool = room["material"] == "tile"
		specs.append({"id": "Room" + str(index), "bounds": room["bounds"], "material": room["material"], "tint": Color("#d2d0c8") if tiled else Color("#b3b9bb"), "repeat": 160.0 if tiled else 136.0, "height": 0.0})
	var rugs := [
		{"bounds": Rect2(-428, -281, 185, 205) if environment_variant == 0 else Rect2(-432,-282,218,216), "tint": Color("#a6a18b") if environment_variant == 0 else Color("#899589" if environment_variant == 1 else "#8995a6")},
		{"bounds": Rect2(-408, 49, 246, 180), "tint": Color("#88958a")},
		{"bounds": Rect2(177, 119, 211, 91), "tint": Color("#a28e80")}
	]
	for index in range(rugs.size()):
		var rug: Dictionary = rugs[index]
		var bounds: Rect2 = rug["bounds"]
		var tint: Color = rug["tint"]
		specs.append({"id": "RugBorder" + str(index), "bounds": bounds, "material": "solid", "tint": tint.darkened(0.35), "repeat": 180.0, "height": 0.006})
		specs.append({"id": "Rug" + str(index), "bounds": bounds.grow(-3.0), "material": "carpet", "tint": tint.lightened(0.4), "repeat": 180.0, "height": 0.009})
	for opening in InteriorLayout.OPENINGS:
		if opening["id"] == "window":
			continue
		var center: Vector2 = opening["position"]
		var size := Vector2(InteriorLayout.OPENING, WALL_THICKNESS) if opening["horizontal"] else Vector2(WALL_THICKNESS, InteriorLayout.OPENING)
		specs.append({"id": "Threshold_" + String(opening["id"]), "bounds": Rect2(center - size * 0.5, size), "material": "wood", "tint": Color("#b6a58e"), "repeat": 120.0, "height": 0.002, "light_layer": LightingProfile.ARCHITECTURE_LAYER})
	return specs

func set_legacy_render_suspended(suspended: bool) -> void:
	if legacy_render_suspended == suspended:
		return
	legacy_render_suspended = suspended
	if is_instance_valid(furniture_scene):
		furniture_scene.set_legacy_render_suspended(suspended)
	queue_redraw()
	if is_instance_valid(wall_cap_layer):
		wall_cap_layer.queue_redraw()
	for child in get_children():
		if child.has_method("set_legacy_render_suspended"):
			child.set_legacy_render_suspended(suspended)


func _process(_delta: float) -> void:
	if not legacy_render_suspended and is_visible_in_tree():
		_update_wall_camera()
		_update_furniture_camera()


func _update_furniture_camera() -> void:
	if not is_instance_valid(furniture_scene):
		return
	var camera := get_viewport().get_camera_2d()
	if not is_instance_valid(camera):
		return
	var viewport_size := get_viewport_rect().size
	var origin := to_local(perspective_camera_origin(camera, viewport_size))
	var ratio := perspective_height_ratio(camera.zoom.y, viewport_size.y)
	var size := viewport_size / camera.zoom
	var center := to_local(camera.get_screen_center_position())
	var screen_rect := Rect2(center - size * 0.5, size)
	if furniture_scene.update_view(origin, screen_rect, viewport_size, WALL_RENDER_HEIGHT, ratio):
		queue_redraw()


func _update_wall_camera() -> void:
	var camera := get_viewport().get_camera_2d()
	if not is_instance_valid(camera):
		return
	var center := to_local(perspective_camera_origin(camera, get_viewport_rect().size))
	var height_ratio := perspective_height_ratio(camera.zoom.y, get_viewport_rect().size.y)
	var factor := 1.0 / (1.0 - height_ratio)
	if center.distance_squared_to(wall_camera_center) > 0.0025 or not is_equal_approx(factor, wall_projection_scale):
		wall_camera_center = center
		wall_projection_scale = factor
		queue_redraw()
		if is_instance_valid(wall_cap_layer):
			wall_cap_layer.queue_redraw()


# Perspective projection of a vertex at the cutaway height. No collision or
# camera input coordinates are transformed; only the wall surface is projected.
# Shared optical center for walls, openings and future elevated props.
# The ground-plane Camera2D transform is unchanged, preserving exact input.
static func perspective_camera_origin(camera: Camera2D, viewport_size: Vector2) -> Vector2:
	var screen_bias := Vector2(0.0, viewport_size.y * PERSPECTIVE_SCREEN_BIAS / maxf(camera.zoom.y, 0.01))
	return camera.get_screen_center_position() + screen_bias.rotated(camera.global_rotation)


static func perspective_height_ratio(zoom: float, viewport_height: float) -> float:
	var focal_pixels := viewport_height * 0.5 / tan(deg_to_rad(VERTICAL_FOV * 0.5))
	var physical_ratio := WALL_RENDER_HEIGHT * zoom / maxf(focal_pixels, 1.0)
	# Smoothly approach the close-up limit rather than changing depth abruptly.
	return MAX_WALL_HEIGHT_RATIO * (1.0 - exp(-physical_ratio / MAX_WALL_HEIGHT_RATIO))


static func project_wall_top(point: Vector2, center: Vector2, factor: float) -> Vector2:
	return center + (point - center) * factor


func _wall_top(point: Vector2) -> Vector2:
	return project_wall_top(point, wall_camera_center, wall_projection_scale)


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
	if legacy_render_suspended:
		return
	var room := Rect2(-ROOM_SIZE * 0.5, ROOM_SIZE)
	draw_rect(room.grow(44), Color("#263338"))
	draw_rect(room.grow(12), Color("#252d2e"))
	if not _shared_ground_ready():
		EnvironmentVisual.draw_surface(self, room, EnvironmentVisual.CONCRETE, Color("#b9c2c0"), 256.0)
	if not legacy_test_layout:
		if not _shared_ground_ready():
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
		EnvironmentVisual.draw_surface(self, bounds, EnvironmentVisual.TILE if tiled else EnvironmentVisual.WOOD, Color("#d2d0c8") if tiled else Color("#b3b9bb"), 160.0 if tiled else 136.0)
		EnvironmentVisual.draw_room_light(self, bounds, Color(0.86, 0.94, 1.0, 0.09) if tiled else Color(1.0, 0.9, 0.75, 0.085))
	EnvironmentVisual.draw_rug(self, Rect2(-428, -281, 185, 205) if environment_variant == 0 else Rect2(-432,-282,218,216), Color("#807c69") if environment_variant == 0 else Color("#78887b" if environment_variant == 1 else "#78849a"))
	EnvironmentVisual.draw_rug(self, Rect2(-408, 49, 246, 180), Color("#596960"))
	EnvironmentVisual.draw_rug(self, Rect2(177, 119, 211, 91), Color("#77635b"))
	for spec in InteriorLayout.OPENINGS:
		if spec["id"] == "window":
			continue
		var center: Vector2 = spec["position"]
		var size := Vector2(InteriorLayout.OPENING, WALL_THICKNESS) if spec["horizontal"] else Vector2(WALL_THICKNESS, InteriorLayout.OPENING)
		EnvironmentVisual.draw_surface(self, Rect2(center - size * 0.5, size), EnvironmentVisual.WOOD, Color("#b6a58e"), 120.0)


func _draw_solids() -> void:
	if not _shared_ground_ready():
		_draw_joined_wall_shadows()
		for polygon in directional_wall_shadows:
			draw_colored_polygon(polygon, Color(0.075, 0.085, 0.10, 0.14))
		for polygon in directional_prop_shadows:
			draw_colored_polygon(polygon, Color(0.055, 0.065, 0.08, 0.18))
		for spec in furniture_specs():
			EnvironmentVisual.draw_contact_shadow(self, spec["bounds"], 9.0)
	var projected_texture: Texture2D = furniture_scene.texture() if is_instance_valid(furniture_scene) else null
	if projected_texture != null:
		draw_texture_rect(projected_texture, furniture_scene.composite_rect, false)
	else:
		for spec in furniture_specs():
			EnvironmentVisual.draw_furniture(self, spec["bounds"], spec["kind"])
	EnvironmentVisual.draw_stairs(self, Vector2(310, -180), floor_id == &"ground")
	if not _shared_walls_ready():
		_draw_joined_walls()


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
	var collision_union := _wall_grid(rects)
	var collision_cells: Array[Rect2] = collision_union["cells"]
	# Narrow the visual wall uniformly after union, not per segment.
	# The original collision footprint and all openings remain unchanged.
	var base := _wall_grid(collision_cells, Vector4.ONE * WALL_VISUAL_INSET)
	var shadows: Array = []
	for step in range(4, 0, -1):
		var expanded: Array[Rect2] = []
		for rect in rects:
			expanded.append(rect.grow(3.0 * step))
		shadows.append(_wall_grid(expanded)["strips"])
	var hatch := PackedVector2Array()
	for bounds in base["strips"]:
		_append_wall_hatching(hatch, bounds)
	var outlines := PackedVector2Array()
	for edge in base["edges"]:
		outlines.append(edge[0])
		outlines.append(edge[1])
	wall_visual_cache = {"base": base, "shadows": shadows, "hatch": hatch, "outlines": outlines}


# Exact rectangles from the joined visual footprint, not the larger collision
# shapes. The actor compositor uses the same geometry as the rendered walls.
func wall_occlusion_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	if wall_visual_cache.is_empty():
		return result
	var base: Dictionary = wall_visual_cache["base"]
	for bounds in base["strips"]:
		var rect: Rect2 = bounds
		rect.position = to_global(rect.position)
		result.append(rect)
	return result


# The furniture renderer lives in a metre-based 3D world; export its actual
# part bounds in the same global map units as the operator and wall mask.
func furniture_depth_boxes() -> Array[AABB]:
	var result: Array[AABB] = []
	if not is_instance_valid(furniture_scene):
		return result
	for part in furniture_scene.depth_boxes:
		var p := part.position * WorldScale.UNITS_PER_METER
		var size := part.size * WorldScale.UNITS_PER_METER
		var ground := to_global(Vector2(p.x, p.z))
		result.append(AABB(Vector3(ground.x, p.y, ground.y), size))
	return result


# Static world-space shadows stay aligned as the camera moves or zooms.
# Clip each cast to occupied rooms to avoid dark polygons outside the building.
func _build_directional_shadows() -> void:
	directional_wall_shadows.clear()
	directional_prop_shadows.clear()
	if legacy_test_layout:
		return
	var base: Dictionary = wall_visual_cache["base"]
	for bounds in base["strips"]:
		var shadow := GroundShadow.wall(bounds, WALL_RENDER_HEIGHT)
		for room in InteriorLayout.ROOM_SPECS:
			directional_wall_shadows.append_array(GroundShadow.clip_to_room(shadow, room["bounds"]))
	if is_instance_valid(furniture_scene):
		for shadow in furniture_scene.ground_shadows:
			for room in InteriorLayout.ROOM_SPECS:
				directional_prop_shadows.append_array(GroundShadow.clip_to_room(shadow, room["bounds"]))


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


static func _append_wall_hatching(lines: PackedVector2Array, bounds: Rect2) -> void:
	# Continuous hatch on the common top plane, cached once in floor units.
	var period: float = WallSection.HATCH_PERIOD * WorldScale.UNITS_PER_METER
	var slope: float = WallSection.HATCH_SLOPE
	var first := floori((bounds.position.x + slope * bounds.position.y) / period)
	var last := ceili((bounds.end.x + slope * bounds.end.y) / period)
	for i in range(first, last + 1):
		var intercept := float(i) * period
		var y0 := maxf(bounds.position.y, (intercept - bounds.end.x) / slope)
		var y1 := minf(bounds.end.y, (intercept - bounds.position.x) / slope)
		if y1 > y0:
			lines.append(Vector2(intercept - slope * y0, y0))
			lines.append(Vector2(intercept - slope * y1, y1))


func _draw_joined_walls() -> void:
	var base: Dictionary = wall_visual_cache["base"]
	var visible_edges: Array = []
	# Each exterior edge is extruded vertically. The overhead camera sees
	# only the faces oriented toward its ground-plane position.
	for edge in base["edges"]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var normal: Vector2 = edge[2]
		if (wall_camera_center - (a + b) * 0.5).dot(normal) > 0.01:
			visible_edges.append(edge)
	# Painter ordering for the vertical mesh; the top plane is drawn last.
	visible_edges.sort_custom(func(left, right): return wall_camera_center.distance_squared_to((left[0] + left[1]) * 0.5) > wall_camera_center.distance_squared_to((right[0] + right[1]) * 0.5))
	for edge in visible_edges:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var normal: Vector2 = edge[2]
		var top_a := _wall_top(a)
		var top_b := _wall_top(b)
		var points := PackedVector2Array([a, b, top_b, top_a])
		# Continuous coordinates along the wall and independent vertical UV.
		var along_a := a.x if absf(normal.y) > 0.5 else a.y
		var along_b := b.x if absf(normal.y) > 0.5 else b.y
		# Broad plaster face with darker contact edge and soft height shading.
		# The existing licensed texture is retained at a much larger repeat.
		var uv := PackedVector2Array([Vector2(along_a / 360.0, 0.0), Vector2(along_b / 360.0, 0.0), Vector2(along_b / 360.0, WALL_RENDER_HEIGHT / 360.0), Vector2(along_a / 360.0, WALL_RENDER_HEIGHT / 360.0)])
		var lit := Color("#d8d0be") if normal == Vector2.DOWN or normal == Vector2.LEFT else Color("#b1b5b3")
		var foot := lit.darkened(0.24)
		var colors := PackedColorArray([foot, foot, lit, lit])
		draw_polygon(points, colors, uv, EnvironmentVisual.WALL)
		# 12 cm skirting projects with the exact wall camera, not a flat line.
		var ratio := 1.0 - 1.0 / wall_projection_scale
		var skirting_scale := 1.0 / (1.0 - ratio * 9.6 / WALL_RENDER_HEIGHT)
		var trim_a := project_wall_top(a, wall_camera_center, skirting_scale)
		var trim_b := project_wall_top(b, wall_camera_center, skirting_scale)
		var trim := PackedVector2Array([a, b, trim_b, trim_a])
		var trim_color := Color("#796b5b") if normal == Vector2.DOWN or normal == Vector2.LEFT else Color("#5a5751")
		draw_colored_polygon(trim, trim_color)
		draw_line(trim_a, trim_b, trim_color.lightened(0.17), 0.8, true)
		draw_line(a, b, Color(0.08, 0.10, 0.10, 0.40), 0.8)



func _draw_wall_caps() -> void:
	if legacy_render_suspended:
		return
	if not is_instance_valid(wall_cap_layer) or wall_visual_cache.is_empty() or _shared_walls_ready():
		return
	var base: Dictionary = wall_visual_cache["base"]
	# One opaque cap pass masks underlying door faces and wall-face overlap.
	# Camera input, collision and route positions remain on the floor plane.
	var shift := wall_camera_center * (1.0 - wall_projection_scale)
	wall_cap_layer.draw_set_transform(shift, 0.0, Vector2.ONE * wall_projection_scale)
	for bounds in base["strips"]:
		wall_cap_layer.draw_rect(bounds, WallSection.TOP)
	var hatch: PackedVector2Array = wall_visual_cache["hatch"]
	if hatch.size() >= 2:
		wall_cap_layer.draw_multiline(hatch, WallSection.MARK, 0.6, false)
	# Use the same inward width and gradient as the shared 3D rim.
	for edge in base["edges"]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var inward: Vector2 = -Vector2(edge[2]).normalized() * WallSection.RIM_WIDTH * WorldScale.UNITS_PER_METER
		var points := PackedVector2Array([a, b, b + inward, a + inward])
		var colors := PackedColorArray([WallSection.RIM, WallSection.RIM, WallSection.RIM_INNER, WallSection.RIM_INNER])
		wall_cap_layer.draw_polygon(points, colors)
	wall_cap_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
