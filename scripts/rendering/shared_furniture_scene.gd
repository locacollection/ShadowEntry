extends Node
# G5: original low-poly prop meshes in one transparent 3D world per floor.
# Gameplay still uses authoritative 2D footprints. No external game assets.
signal projection_ready

const Scale = preload("res://scripts/world/world_scale.gd")
const LightingProfile = preload("res://scripts/rendering/map_lighting_profile.gd")
const PreviewArt = preload("res://scripts/rendering/preview_art_profile.gd")
var preview_art := false
var legacy_render_suspended := false
const WOOD: Texture2D = preload("res://assets/environment/licensed/american_walnut_veneer_diff_1k.jpg")
const WOOD_NORMAL: Texture2D = preload("res://assets/environment/licensed/american_walnut_veneer_nor_gl_1k.jpg")
const WOOD_ROUGH: Texture2D = preload("res://assets/environment/licensed/american_walnut_veneer_rough_1k.jpg")
const TEXTILE: Texture2D = preload("res://assets/environment/licensed/book_pattern_col1_1k.jpg")
const TEXTILE_NORMAL: Texture2D = preload("res://assets/environment/licensed/cotton_jersey_nor_gl_1k.jpg")
const TEXTILE_ROUGH: Texture2D = preload("res://assets/environment/licensed/book_pattern_rough_1k.jpg")
const PLASTER: Texture2D = preload("res://assets/environment/licensed/grey_plaster_03_diff_1k.jpg")
const FLOOR_WOOD: Texture2D = preload("res://assets/environment/licensed/wood_floor_worn.jpg")
const FLOOR_TILE: Texture2D = preload("res://assets/environment/licensed/floor_tiles_06.jpg")
const FLOOR_CONCRETE: Texture2D = preload("res://assets/environment/licensed/concrete_floor.jpg")
const FLOOR_CARPET: Texture2D = preload("res://assets/environment/licensed/dirty_carpet_diff_1k.jpg")
const WALL_SECTION_SHADER = preload("res://scripts/rendering/wall_section.gdshader")
const WallSection = preload("res://scripts/rendering/wall_section_profile.gd")
const NEAR := 0.1
const MAX_TARGET := Vector2(1920, 1200)
const SUPERSAMPLE := 1.25
static var filtered_maps: Dictionary = {}
var viewport: SubViewport
var camera: Camera3D
var world: Node3D
var sun: DirectionalLight3D
var lighting_zones: Array = []
var zone_materials: Dictionary = {}
var tallest_scene_point := 2.5
var ready_image := false
var composite_rect := Rect2()
var last_origin := Vector2(INF, INF)
var last_height := -1.0
var mesh_cache: Dictionary = {}
var materials: Dictionary = {}
# Render-only volumes derived from the same original mesh parts.
var depth_boxes: Array[AABB] = []
var ground_shadows: Array[PackedVector2Array] = []
var walls_in_scene := false
var ground_in_scene := false
var opening_models: Dictionary = {}
var opening_materials: Dictionary = {}
const GroundShadow = preload("res://scripts/rendering/ground_shadow.gd")
const ContactAmbient = preload("res://scripts/rendering/contact_ambient.gd")

func build(specs: Array, wall_base: Dictionary = {}, wall_height: float = Scale.WALL_CUTAWAY_METERS * Scale.UNITS_PER_METER, ground_specs: Array = [], zones: Array = [], outdoor_specs: Array = []) -> void:
	if is_instance_valid(viewport) or DisplayServer.get_name() == "headless":
		return
	viewport = SubViewport.new()
	viewport.name = "SharedFurnitureViewport"
	viewport.size = Vector2i(960, 540)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.current = true
	lighting_zones = PreviewArt.zones(zones) if preview_art else zones
	tallest_scene_point = maxf(2.5, wall_height / Scale.UNITS_PER_METER)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e1e4e7")
	environment.ambient_light_energy = PreviewArt.AMBIENT if preview_art else LightingProfile.COMMON_AMBIENT + 0.08
	camera.environment = environment
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = LightingProfile.SUN["rotation"]
	sun.light_color = LightingProfile.SUN["color"]
	sun.light_energy = PreviewArt.SUN_ENERGY if preview_art else float(LightingProfile.SUN["energy"]) * 0.88
	# Retain the reference sun direction and lift the darkest shadows.
	# Compatibility does not support physical PCSS directional penumbras.
	sun.shadow_opacity = PreviewArt.SHADOW_OPACITY if preview_art else 0.78
	sun.shadow_blur = PreviewArt.SHADOW_BLUR if preview_art else 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 100.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.97
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 0.35
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-65, 145, 0)
	fill.light_color = Color("#c4d4df")
	fill.light_energy = PreviewArt.FILL_ENERGY if preview_art else 0.18
	fill.light_specular = 0.0
	world.add_child(fill)
	build_geometry(world, specs)
	if not wall_base.is_empty():
		build_wall_geometry(world, wall_base, wall_height)
	if not ground_specs.is_empty():
		build_ground_geometry(world, ground_specs)
	build_outdoor_geometry(world, outdoor_specs)
	build_zone_lights(world)
	build_contact_ambient(world, wall_base, specs, ground_specs)


# One static room-space contact layer. Ground and actual furniture still use
# the existing directional shadows and per-room lights. No gameplay nodes.
func build_contact_ambient(parent: Node3D, wall_base: Dictionary, props: Array, ground_specs: Array) -> void:
	var extent := Rect2()
	for spec in ground_specs:
		if String(spec["id"]).begins_with("Room"):
			var rect: Rect2 = spec["bounds"]
			extent = extent.merge(rect) if extent.has_area() else rect
	if not extent.has_area():
		return
	var footprints: Array[Rect2] = []
	for strip in wall_base.get("strips", []):
		var rect: Rect2 = strip
		footprints.append(rect)
	for spec in props:
		var rect: Rect2 = spec["bounds"]
		footprints.append(rect)
	var image := ContactAmbient.mask(extent, footprints, Vector2i(ContactAmbient.WIDTH, ContactAmbient.HEIGHT), ContactAmbient.RANGE_METRES * Scale.UNITS_PER_METER)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var plane := PlaneMesh.new()
	plane.size = extent.size / Scale.UNITS_PER_METER
	var receiver := MeshInstance3D.new()
	receiver.name = "InteriorContactAmbient"
	receiver.mesh = plane
	receiver.material_override = material
	receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var center := extent.get_center() / Scale.UNITS_PER_METER
	receiver.position = Vector3(center.x, 0.013, center.y)
	parent.add_child(receiver)

# Decorative exterior art has independent mounts and no indoor depth proxies.
# Only place solid-looking scenery outside the current playable rectangle.
func build_outdoor_geometry(parent: Node3D, specs: Array) -> Node3D:
	var mount := Node3D.new()
	mount.name = "OutdoorArt"
	parent.add_child(mount)
	var realistic = preload("res://scripts/assets/realistic_visuals.gd")
	for spec in specs:
		var item := Node3D.new()
		item.name = String(spec["id"])
		mount.add_child(item)
		var center: Vector2 = spec["position"]
		item.position = Vector3(center.x / Scale.UNITS_PER_METER, -0.035, center.y / Scale.UNITS_PER_METER)
		item.rotation.y = float(spec.get("yaw", 0.0))
		var visual: Node3D = realistic.attach(item, String(spec["kind"]), String(spec["id"]), spec["size"])
		if visual == null:
			item.free()
			continue
		for child in visual.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			part.layers = LightingProfile.OUTSIDE_LAYER
			var bounds: AABB = part.global_transform * part.get_aabb()
			tallest_scene_point = maxf(tallest_scene_point, bounds.end.y)
	return mount

# This also runs in headless geometry tests, without creating a viewport.
func build_geometry(parent: Node3D, specs: Array) -> void:
	_build_materials()
	depth_boxes.clear()
	ground_shadows.clear()
	for spec in specs:
		var bounds: Rect2 = spec["bounds"]
		var mount := Node3D.new()
		mount.name = String(spec["id"])
		parent.add_child(mount)
		var center := bounds.get_center() / Scale.UNITS_PER_METER
		mount.position = Vector3(center.x, 0.0, center.y)
		if spec.has("blender_palette"):
			var blender_api = preload("res://scripts/assets/blender_runtime.gd")
			var authored: Node3D = blender_api.attach(mount, String(spec["kind"]), String(spec["blender_palette"]), bounds.size / Scale.UNITS_PER_METER)
			if authored != null:
				var authored_parts: Array[AABB] = []
				for child in authored.find_children("*", "MeshInstance3D", true, false):
					var mesh_part := child as MeshInstance3D
					_apply_zone(mesh_part, LightingProfile.layer_at(bounds.get_center(), lighting_zones))
					var mesh_bounds: AABB = mesh_part.global_transform * mesh_part.get_aabb()
					if mesh_bounds.has_volume():
						depth_boxes.append(mesh_bounds)
						authored_parts.append(mesh_bounds)
						tallest_scene_point = maxf(tallest_scene_point, mesh_bounds.end.y)
				var authored_shadow := GroundShadow.mesh_parts(authored_parts, Scale.UNITS_PER_METER)
				if authored_shadow.size() >= 3:
					ground_shadows.append(authored_shadow)
				continue
		if bool(spec.get("room_trial", false)):
			var library = preload("res://scripts/assets/realistic_visuals.gd")
			var candidate: Node3D = library.attach_room_trial(mount, String(spec["id"]), bounds.size / Scale.UNITS_PER_METER)
			if candidate != null:
				var zone := LightingProfile.layer_at(bounds.get_center(), lighting_zones)
				if String(spec["id"]) == "BedroomNightstand":
					_attach_nightstand_clock(mount, zone)
				# Use imported mesh bounds, not the now-inapplicable double-bed/low-cabinet proxies.
				var trial_parts: Array[AABB] = []
				for child in mount.find_children("*", "MeshInstance3D", true, false):
					var part := child as MeshInstance3D
					_apply_zone(part, zone)
					var box: AABB = part.global_transform * part.get_aabb()
					if box.has_volume():
						depth_boxes.append(box)
						trial_parts.append(box)
						tallest_scene_point = maxf(tallest_scene_point, box.end.y)
				var trial_shadow := GroundShadow.mesh_parts(trial_parts, Scale.UNITS_PER_METER)
				if trial_shadow.size() >= 3:
					ground_shadows.append(trial_shadow)
				continue
		_build_prop(mount, String(spec["kind"]), String(spec["id"]), bounds.size / Scale.UNITS_PER_METER)
		var parts: Array[AABB] = []
		for child in mount.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			_apply_zone(part, LightingProfile.layer_at(bounds.get_center(), lighting_zones))
			var part_bounds: AABB = part.global_transform * part.get_aabb()
			tallest_scene_point = maxf(tallest_scene_point, part_bounds.end.y)
			if part_bounds.has_volume():
				depth_boxes.append(part_bounds)
				parts.append(part_bounds)
		# Preserve tested proxy volumes for operator occlusion, but replace their
		# appearance with a professionally sourced mesh when available.
		var proxy_parts := mount.find_children("*", "MeshInstance3D", true, false)
		var realistic = preload("res://scripts/assets/realistic_visuals.gd")
		var imported: Node3D = null
		# Single-image generated assets failed visual review; keep them out of gameplay.
		if imported == null and not spec.has("blender_palette") and realistic.approved_for_scene(String(spec["kind"]), String(spec["id"])):
			imported = realistic.attach(mount, String(spec["kind"]), String(spec["id"]), bounds.size / Scale.UNITS_PER_METER)
		if imported != null:
			for proxy in proxy_parts:
				(proxy as MeshInstance3D).visible = false
			for child in imported.find_children("*", "MeshInstance3D", true, false):
				var imported_part := child as MeshInstance3D
				_apply_zone(imported_part, LightingProfile.layer_at(bounds.get_center(), lighting_zones))
				var imported_bounds: AABB = imported_part.global_transform * imported_part.get_aabb()
				tallest_scene_point = maxf(tallest_scene_point, imported_bounds.end.y)
		if imported == null:
			_attach_reviewed_surface_detail(mount, String(spec["id"]), bounds.size / Scale.UNITS_PER_METER, LightingProfile.layer_at(bounds.get_center(), lighting_zones))
		# Generated meshes cast their own directional shadow in the shared
		# viewport. Do not overlay a rectangular proxy shadow on their floor.
		if imported == null or not imported.has_meta("semantic_id"):
			var shadow := GroundShadow.mesh_parts(parts, Scale.UNITS_PER_METER)
			if shadow.size() >= 3:
				ground_shadows.append(shadow)


# The nightstand top was measured at 0.6155m in the actual benchmark.
func _attach_nightstand_clock(mount: Node3D, layer: int) -> void:
	var socket := Node3D.new()
	socket.name = "ClockSocket"
	socket.position = Vector3(0.0, 0.616, 0.0)
	mount.add_child(socket)
	var library = preload("res://scripts/assets/realistic_visuals.gd")
	var clock: Node3D = library.attach(socket, "alarm_clock", "BedroomClock", Vector2(0.14,0.075), PI, true)
	if clock == null:
		socket.free()
		return
	for child in clock.find_children("*", "MeshInstance3D", true, false):
		_apply_zone(child as MeshInstance3D, layer)

# Author-defined surface sockets, in local metres. No automatic rotation
# or placement based on the tallest point of unrelated model geometry.
func _attach_reviewed_surface_detail(mount: Node3D, id: String, footprint: Vector2, layer: int) -> void:
	var profiles := {
		"BedroomCabinet": {"kind":"alarm_clock","position":Vector3(0.0,0.793,0.05),"size":Vector2(0.16,0.12),"yaw":PI},
		"KitchenCounter": {"kind":"cutting_board","position":Vector3(0.0,0.913,0.0),"size":Vector2(0.25,0.22),"yaw":0.0}
	}
	if not profiles.has(id):
		return
	var profile: Dictionary = profiles[id]
	var realistic = preload("res://scripts/assets/realistic_visuals.gd")
	var size: Vector2 = profile["size"]
	var at: Vector3 = profile["position"]
	if not realistic.approved_for_scene(String(profile["kind"]),id) or absf(at.x) + size.x * 0.5 > footprint.x * 0.5 or absf(at.z) + size.y * 0.5 > footprint.y * 0.5:
		return
	var support := Node3D.new()
	support.name = "SurfaceSocket_" + String(profile["kind"])
	mount.add_child(support)
	support.position = at
	var detail: Node3D = realistic.attach(support,String(profile["kind"]),id + "Detail",size,float(profile["yaw"]))
	if detail == null:
		support.free()
		return
	for child in detail.find_children("*","MeshInstance3D",true,false):
		_apply_zone(child as MeshInstance3D, layer)

# Shared 3D depth/lighting pass. Wall strips come from the same joined,
# inset footprint as the 2D fallback and actor occlusion mask.
# Kept separate from furniture depth_boxes so the actor mask does not
# receive duplicate wall volumes.
func build_wall_geometry(parent: Node3D, base: Dictionary, height_units: float) -> Node3D:
	var mount := Node3D.new()
	mount.name = "SharedWalls"
	parent.add_child(mount)
	var plaster := _material(Color("#ded8cd"), 0.91)
	plaster.albedo_texture = mipmapped(PLASTER)
	plaster.uv1_triplanar = true
	plaster.uv1_scale = Vector3.ONE * 0.5
	plaster.uv1_world_triplanar = true
	plaster.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_apply_surface_maps(plaster, "interior_plaster", 0.30)
	# The cut section is a readable original architectural notation, not a
	# painted concrete surface. Its world-space pattern stays aligned at joins.
	var cap_material := WallSection.material()
	var trim := _material(PreviewArt.SKIRT if preview_art else Color("#bcb6a9"), 0.88)
	var height := height_units / Scale.UNITS_PER_METER
	# Visual cut surface only; full wall height and ground footprint are unchanged.
	var cap_thickness := WallSection.thickness(height)
	for value in base["strips"]:
		var bounds: Rect2 = value
		var center := bounds.get_center() / Scale.UNITS_PER_METER
		var size := bounds.size / Scale.UNITS_PER_METER
		_wall_piece(mount, Vector3(center.x, (height - cap_thickness) * 0.5, center.y), Vector3(size.x, height - cap_thickness, size.y), plaster)
		_wall_piece(mount, Vector3(center.x, height - cap_thickness * 0.5, center.y), Vector3(size.x, cap_thickness, size.y), cap_material)
	WallSection.attach_rim(mount, base["edges"], height)
	if preview_art:
		_build_room_wall_finishes(mount, base["edges"], height - cap_thickness, plaster)
	for edge in base["edges"]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var normal: Vector2 = edge[2]
		var center := (a + b) * 0.5 / Scale.UNITS_PER_METER + normal * 0.004
		var length := a.distance_to(b) / Scale.UNITS_PER_METER
		var horizontal := absf(normal.y) > 0.5
		var size := Vector3(length if horizontal else 0.016, 0.12, 0.016 if horizontal else length)
		_wall_piece(mount, Vector3(center.x, 0.06, center.y), size, trim)
	walls_in_scene = not base["strips"].is_empty()
	return mount

# Interior faces receive their own room light instead of being lit as exterior.
# Thin render-only panels track existing edge segments, preserving apertures.
func _build_room_wall_finishes(parent: Node3D, edges: Array, height: float, base: StandardMaterial3D) -> Node3D:
	var mount := Node3D.new()
	mount.name = "RoomWallFinishes"
	parent.add_child(mount)
	var finishes: Dictionary = {}
	var rails: Dictionary = {}
	for edge in edges:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var normal: Vector2 = edge[2]
		var sample := (a + b) * 0.5 + normal * 12.0
		var layer := LightingProfile.layer_at(sample, lighting_zones)
		if layer == LightingProfile.OUTSIDE_LAYER:
			continue
		var length := a.distance_to(b) / Scale.UNITS_PER_METER
		if length < 0.035:
			continue
		if not finishes.has(layer):
			var paint := base.duplicate() as StandardMaterial3D
			paint.albedo_color = PreviewArt.wall_tint(layer)
			finishes[layer] = paint
			rails[layer] = _material(PreviewArt.SKIRT, 0.84)
		var center := (a + b) * 0.5 / Scale.UNITS_PER_METER + normal * 0.0015
		var horizontal := absf(normal.y) > 0.5
		var panel_size := Vector3(length, height, 0.002) if horizontal else Vector3(0.002, height, length)
		var panel := _wall_piece(mount, Vector3(center.x, height * 0.5, center.y), panel_size, finishes[layer])
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_zone(panel, layer)
		# Narrow painted top molding on the existing skirting, no collision.
		var rail_center := center + normal * 0.010
		var rail_size := Vector3(length, 0.024, 0.018) if horizontal else Vector3(0.018, 0.024, length)
		var rail := _wall_piece(mount, Vector3(rail_center.x, 0.129, rail_center.y), rail_size, rails[layer])
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_apply_zone(rail, layer)
	return mount

# Openings share the same camera, depth buffer, shadows and wall geometry.
# Each item retains its existing independent 2D gameplay collision.
func build_opening_model(parent: Node3D, id: String, center: Vector2, rotation_2d: float, kind: String, geometry: Dictionary, wall_height: float) -> Node3D:
	var mount := Node3D.new()
	mount.name = id.replace(":", "_")
	parent.add_child(mount)
	mount.position = Vector3(center.x / Scale.UNITS_PER_METER, 0.0, center.y / Scale.UNITS_PER_METER)
	mount.rotation.y = -rotation_2d
	var h := wall_height / Scale.UNITS_PER_METER
	var half_span: float = geometry["half_span"]
	var half_wall: float = geometry["half_wall"]
	var jamb: float = geometry["jamb"]
	var inset: float = geometry["inset"]
	var start: float = geometry["start"]
	var end: float = geometry["end"]
	if opening_materials.is_empty():
		opening_materials["frame"] = _material(Color("#d0c7b4"), 0.84)
		opening_materials["leaf"] = _material(Color("#8f7760"), 0.83, true)
		opening_materials["metal"] = _material(Color("#aeb2b1"), 0.48)
		opening_materials["glass"] = _material(Color("#9eb6bd"), 0.24)
		opening_materials["sill"] = _material(Color("#a7a397"), 0.94)
		opening_materials["lock"] = _material(Color("#e9b76c"), 0.75)
		opening_materials["reveal"] = _material(Color("#817a6e"), 0.88)
		opening_materials["trim"] = _material(Color("#e1d9ca"), 0.82)
		opening_materials["seal"] = _material(Color("#41494a"), 0.96)
		opening_materials["hardware"] = _material(Color("#777f80"), 0.42)
	for y in [-half_span - inset, half_span - jamb]:
		var frame_bounds := Rect2(-half_wall, float(y), half_wall * 2.0, inset + jamb)
		var jamb_mesh := _opening_box(mount, frame_bounds, 0.0, h - WallSection.thickness(h), opening_materials["frame"])
		jamb_mesh.name = "JambA" if float(y) < 0.0 else "JambB"
		# Thin render-only finish on the actual jamb; collision is unchanged.
		var reveal_y: float = frame_bounds.end.y - 0.06 if float(y) < 0.0 else frame_bounds.position.y - 0.14
		var reveal := _opening_box(mount, Rect2(-half_wall + 0.2, reveal_y, half_wall * 2.0 - 0.4, 0.20), 0.02, h - WallSection.thickness(h), opening_materials["reveal"])
		reveal.name = "JambRevealA" if float(y) < 0.0 else "JambRevealB"
		reveal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var head := _opening_box(mount, frame_bounds, h - WallSection.thickness(h), h, opening_materials["trim"])
		head.name = "JambCapA" if float(y) < 0.0 else "JambCapB"
	if kind == "window":
		var sill := _opening_box(mount, Rect2(-half_wall, start, half_wall * 2.0, end - start), 0.0, h * 0.285, opening_materials["sill"])
		sill.name = "WindowSill"
		var sill_cap := _opening_box(mount, Rect2(-half_wall, start, half_wall * 2.0, end - start), h * 0.285, h * 0.30, opening_materials["trim"])
		sill_cap.name = "SillCap"
		for x in [-3.8, 2.2]:
			_opening_box(mount, Rect2(float(x), start, 1.6, end - start), h * 0.30, h * 0.32, opening_materials["metal"])
		var pane := _opening_box(mount, Rect2(-1.5, start, 3.0, end - start), h * 0.32, h * 0.91, opening_materials["glass"])
		pane.name = "SlidingPane"
		# Keep sash members inside the pane footprint and move with it.
		# Their local coordinates are measured from the pane mesh centre.
		var span: float = end - start
		var pane_center_y: float = h * (0.32 + 0.91) * 0.5
		var sash_width: float = minf(1.6, span * 0.1)
		for z in [-span * 0.5, span * 0.5 - sash_width]:
			var stile := _opening_box(pane, Rect2(-1.7, float(z), 3.4, sash_width), h * 0.32 - pane_center_y, h * 0.91 - pane_center_y, opening_materials["seal"])
			stile.name = "SashStileA" if float(z) < 0.0 else "SashStileB"
		var top_rail := _opening_box(pane, Rect2(-1.7, -span * 0.5, 3.4, span), h * 0.91 - pane_center_y, h * 0.93 - pane_center_y, opening_materials["metal"])
		top_rail.name = "SashTop"
		_opening_box(mount, Rect2(-3.5, (start + end) * 0.5 - 1.1, 7.0, 2.2), h * 0.30, h * 0.93, opening_materials["metal"])
	else:
		var hinge: Vector2 = geometry["hinge"]
		var pivot := Node3D.new()
		pivot.name = "LeafPivot"
		mount.add_child(pivot)
		pivot.position = Vector3(hinge.x / Scale.UNITS_PER_METER, 0.0, hinge.y / Scale.UNITS_PER_METER)
		var leaf: Rect2 = geometry["leaf"]
		leaf.position -= hinge
		var leaf_mesh := _opening_box(pivot, leaf, 0.0, h * float(geometry["leaf_height"]), opening_materials["leaf"])
		leaf_mesh.name = "DoorLeaf"
		# Both faces use the same hardware finish; all parts follow LeafPivot.
		for side in [-1.0, 1.0]:
			var face_x: float = leaf.end.x if float(side) > 0.0 else leaf.position.x
			var plate_x: float = face_x if float(side) > 0.0 else face_x - 0.65
			var plate := _opening_box(pivot, Rect2(plate_x, end - 10.0 - hinge.y, 0.65, 6.0), h * 0.44, h * 0.56, opening_materials["hardware"])
			plate.name = "HandlePlateA" if float(side) < 0.0 else "HandlePlateB"
			var grip_x: float = face_x + 0.65 if float(side) > 0.0 else face_x - 2.6
			var grip := _opening_box(pivot, Rect2(grip_x, end - 12.0 - hinge.y, 1.95, 7.5), h * 0.49, h * 0.51, opening_materials["metal"])
			grip.name = "HandleGripA" if float(side) < 0.0 else "HandleGripB"
		for y in [0.22, 0.73]:
			_opening_box(mount, Rect2(hinge.x - 1.1, hinge.y - 1.5, 2.2, 3.0), h * float(y), h * (float(y) + 0.035), opening_materials["metal"])
	if bool(geometry.get("locked", false)):
		_opening_box(mount, Rect2(-1.5, -1.5, 3.0, 3.0), h * 0.99, h * 1.02, opening_materials["lock"])
	update_opening_model(mount, kind, geometry)
	return mount

func _opening_box(parent: Node3D, bounds: Rect2, bottom: float, top: float, material: Material) -> MeshInstance3D:
	var center := bounds.get_center() / Scale.UNITS_PER_METER
	var size := bounds.size / Scale.UNITS_PER_METER
	return _wall_piece(parent, Vector3(center.x, (bottom + top) * 0.5, center.y), Vector3(size.x, top - bottom, size.y), material)

func update_opening_model(mount: Node3D, kind: String, geometry: Dictionary) -> void:
	if kind == "window":
		var pane := mount.get_node_or_null("SlidingPane") as MeshInstance3D
		if pane != null:
			var span: float = float(geometry["end"]) - float(geometry["start"])
			var fraction := clampf(float(geometry["fraction"]), 0.0, 1.0)
			pane.scale.z = 1.0 - fraction * 0.5
			pane.position.z = ((float(geometry["start"]) + float(geometry["end"])) * 0.5 + span * fraction * 0.25) / Scale.UNITS_PER_METER
	else:
		var pivot := mount.get_node_or_null("LeafPivot") as Node3D
		if pivot != null:
			pivot.rotation.y = -float(geometry["angle"])

func sync_opening(id: String, center: Vector2, rotation_2d: float, kind: String, geometry: Dictionary, wall_height: float) -> bool:
	if not is_instance_valid(world) or not is_instance_valid(viewport):
		return false
	if not opening_models.has(id):
		opening_models[id] = build_opening_model(world, id, center, rotation_2d, kind, geometry, wall_height)
	else:
		update_opening_model(opening_models[id], kind, geometry)
	if not legacy_render_suspended:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true

func _wall_piece(parent: Node3D, center: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	node.position = center
	parent.add_child(node)
	return node


# Ground is real mesh geometry in the same world as the light and props.
# Surface heights are visual-only; the ground-plane gameplay transform stays
# at y=0. A small separation prevents coplanar depth fighting.
# Optional downloaded photo maps use existing concrete as a safe local-editor fallback.
func _terrain_texture(kind: String, channel: String) -> Texture2D:
	var path := "res://assets/environment/realistic/terrain/" + kind + "_" + channel + ".jpg"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

# All three maps are selected from the same licensed scan. A local editor
# without downloaded files retains the existing diffuse-only material.
func _apply_surface_maps(material: StandardMaterial3D, kind: String, strength: float) -> void:
	var diffuse := _terrain_texture(kind, "diff")
	var normal := _terrain_texture(kind, "nor_gl")
	var rough := _terrain_texture(kind, "rough")
	if diffuse == null or normal == null or rough == null:
		return
	material.albedo_texture = mipmapped(diffuse)
	material.normal_enabled = true
	material.normal_texture = mipmapped(normal, true)
	material.normal_scale = strength
	material.roughness_texture = mipmapped(rough)
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

func build_ground_geometry(parent: Node3D, specs: Array) -> Node3D:
	var mount := Node3D.new()
	mount.name = "SharedGround"
	parent.add_child(mount)
	var textures := {"concrete": FLOOR_CONCRETE, "wood": FLOOR_WOOD, "tile": FLOOR_TILE, "carpet": FLOOR_CARPET, "asphalt": FLOOR_CONCRETE, "grass": FLOOR_CONCRETE}
	var ground_materials: Dictionary = {}
	for spec in specs:
		var bounds: Rect2 = spec["bounds"]
		if not bounds.has_area():
			continue
		var kind: String = spec["material"]
		var tint: Color = PreviewArt.ground_tint(kind, spec["tint"]) if preview_art and String(spec["id"]).begins_with("Room") else spec["tint"]
		var repeat_metres: float = float(spec["repeat"]) / Scale.UNITS_PER_METER
		var key := kind + str(tint) + str(repeat_metres)
		if not ground_materials.has(key):
			var material := _material(tint, 0.96 if kind != "tile" else 0.78)
			if textures.has(kind):
				material.albedo_texture = mipmapped(textures[kind])
				material.uv1_triplanar = true
				material.uv1_world_triplanar = true
				material.uv1_scale = Vector3.ONE / maxf(repeat_metres, 0.01)
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if kind in ["asphalt", "grass"]:
				_apply_surface_maps(material, kind, 0.35)
			elif kind == "wood":
				_apply_surface_maps(material, "interior_wood", 0.32)
			elif kind == "tile":
				_apply_surface_maps(material, "interior_tile", 0.40)
			elif kind == "carpet":
				_apply_surface_maps(material, "interior_carpet", 0.23)
			ground_materials[key] = material
		var center := bounds.get_center() / Scale.UNITS_PER_METER
		var plane := PlaneMesh.new()
		plane.size = bounds.size / Scale.UNITS_PER_METER
		var surface := MeshInstance3D.new()
		surface.name = String(spec["id"])
		surface.mesh = plane
		surface.material_override = ground_materials[key]
		surface.position = Vector3(center.x, float(spec["height"]), center.y)
		# Ground must receive shadow but never cast a shadow onto itself.
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mount.add_child(surface)
		var layer: int = int(spec.get("light_layer", LightingProfile.layer_at(bounds.get_center(), lighting_zones)))
		_apply_zone(surface, layer)
	ground_in_scene = mount.get_child_count() > 0
	return mount

func set_legacy_render_suspended(suspended: bool) -> void:
	if legacy_render_suspended == suspended:
		return
	legacy_render_suspended = suspended
	if not is_instance_valid(viewport):
		return
	if suspended:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		# Force a fresh camera projection even if no camera movement occurred.
		last_height = -1.0
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func update_view(origin: Vector2, screen_rect: Rect2, screen_pixels: Vector2, wall_height: float, height_ratio: float) -> bool:
	if legacy_render_suspended:
		return false
	if not is_instance_valid(camera) or screen_rect.size.x <= 0.0 or screen_rect.size.y <= 0.0:
		return false
	var height := wall_height / Scale.UNITS_PER_METER / maxf(height_ratio, 0.001)
	var render_scale := minf(SUPERSAMPLE, minf(MAX_TARGET.x / maxf(screen_pixels.x, 1.0), MAX_TARGET.y / maxf(screen_pixels.y, 1.0)))
	var target := Vector2i(maxi(64, roundi(screen_pixels.x * render_scale)), maxi(64, roundi(screen_pixels.y * render_scale)))
	var size := screen_rect.size
	# The texture and camera frustum must have exactly the same aspect.
	var aspect := float(target.x) / float(target.y)
	size.x = size.y * aspect
	var rect := Rect2(screen_rect.get_center() - size * 0.5, size)
	if ready_image and target == viewport.size and origin.distance_squared_to(last_origin) < 0.0001 and rect.is_equal_approx(composite_rect) and is_equal_approx(height, last_height):
		return false
	viewport.size = target
	composite_rect = rect
	last_origin = origin
	last_height = height
	var optical := origin / Scale.UNITS_PER_METER
	var center := rect.get_center() / Scale.UNITS_PER_METER
	camera.position = Vector3(optical.x, height, optical.y)
	camera.look_at(camera.position + Vector3.DOWN, Vector3(0, 0, -1))
	var depth := LightingProfile.camera_depth(height, tallest_scene_point)
	var offset := Vector2(center.x - optical.x, optical.y - center.y) * depth.x / height
	camera.set_frustum(rect.size.y / Scale.UNITS_PER_METER * depth.x / height, offset, depth.x, depth.y)
	if is_instance_valid(sun):
		sun.directional_shadow_max_distance = LightingProfile.shadow_distance(height)
	if not ready_image and not RenderingServer.frame_post_draw.is_connected(_on_rendered):
		RenderingServer.frame_post_draw.connect(_on_rendered, CONNECT_ONE_SHOT)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true

func _on_rendered() -> void:
	if is_instance_valid(viewport):
		ready_image = true
		projection_ready.emit()

func texture() -> Texture2D:
	return viewport.get_texture() if ready_image and is_instance_valid(viewport) else null


# Ambient is approximated by a low, albedo-multiplied material fill in
# Compatibility mode. This is not global illumination or emitted bounce.
# The zone-specific local lights are real 3D lights with explicit layer masks.
func _apply_zone(part: MeshInstance3D, layer: int) -> void:
	part.layers = layer
	if lighting_zones.is_empty():
		return
	var outside := layer == LightingProfile.OUTSIDE_LAYER
	var base := part.material_override as StandardMaterial3D
	if base != null:
		part.material_override = _zone_material(base, outside)
	elif part.material_override == null and part.mesh != null:
		# Imported artist assets normally store materials per surface.
		# Preserve their textures, normals and authored emissive materials.
		for i in range(part.mesh.get_surface_count()):
			var surface := part.get_active_material(i) as StandardMaterial3D
			if surface != null:
				part.set_surface_override_material(i, _zone_material(surface, outside))

func _zone_material(base: StandardMaterial3D, outside: bool) -> StandardMaterial3D:
	if base.emission_enabled:
		return base
	var ambient: Dictionary = LightingProfile.OUTDOOR if outside else LightingProfile.INDOOR
	var key := str(base.get_instance_id()) + ":" + str(outside)
	if not zone_materials.has(key):
		var mat := base.duplicate() as StandardMaterial3D
		mat.emission_enabled = true
		mat.emission = base.albedo_color * Color(ambient["color"])
		mat.emission_energy_multiplier = (PreviewArt.ROOM_EMISSION if preview_art and not outside else float(ambient["energy"])) * float(base.get_meta("generated_ambient_scale",1.0))
		if base.albedo_texture != null:
			mat.emission_texture = base.albedo_texture
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		zone_materials[key] = mat
	return zone_materials[key] as StandardMaterial3D

func build_zone_lights(parent: Node3D) -> Node3D:
	var mount := Node3D.new()
	mount.name = "RoomLights"
	parent.add_child(mount)
	for zone in lighting_zones:
		var light := OmniLight3D.new()
		light.name = String(zone["id"]) + "Light"
		var point: Vector2 = zone["position"] / Scale.UNITS_PER_METER
		light.position = Vector3(point.x, float(zone["height"]), point.y)
		light.light_color = zone["color"]
		light.light_energy = float(zone["energy"])
		light.omni_range = float(zone["range"])
		light.omni_attenuation = 1.2
		light.light_cull_mask = int(zone["layer"])
		# Shadow-casting local lights and true geometric room limits arrive
		# separately. This first pass avoids cross-room light on assigned props.
		light.shadow_enabled = false
		mount.add_child(light)
	return mount

func _material(color: Color, roughness: float = 0.86, wood: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if wood:
		_apply_maps(mat, WOOD, WOOD_NORMAL, WOOD_ROUGH, 0.85, 0.28)
	return mat

# The imported JPG maps do not necessarily contain mip levels. Build them
# once and share across floors; this avoids distant texture shimmer.
static func mipmapped(source: Texture2D, normal: bool = false) -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return source
	var key := source.resource_path + str(normal)
	if not filtered_maps.has(key):
		var image := source.get_image()
		if image == null or image.is_empty():
			return source
		if image.is_compressed():
			if image.decompress() != OK:
				return source
		if not image.has_mipmaps():
			image.generate_mipmaps(normal)
		filtered_maps[key] = ImageTexture.create_from_image(image)
	return filtered_maps[key]

func _apply_maps(mat: StandardMaterial3D, diffuse: Texture2D, normals: Texture2D, rough: Texture2D, repeats: float, strength: float) -> void:
	mat.albedo_texture = mipmapped(diffuse)
	mat.normal_enabled = true
	mat.normal_texture = mipmapped(normals, true)
	mat.normal_scale = strength
	mat.roughness_texture = mipmapped(rough)
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * repeats
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

func _fabric(color: Color, repeats: float) -> StandardMaterial3D:
	# Keep the dye color independent of the scanned fabric pattern. Fine
	# photographic cotton normals provide the weave without camouflage noise.
	var mat := _material(color, 0.96)
	mat.normal_enabled = true
	mat.normal_texture = mipmapped(TEXTILE_NORMAL, true)
	mat.normal_scale = 0.13
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * repeats
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func _build_materials() -> void:
	materials = {
		"wood": _material(Color("#aa8666"), 0.88, true),
		"darkwood": _material(Color("#795e49"), 0.90, true),
		"fabric": _fabric(Color("#52635e"), 3.0),
		"cushion": _fabric(Color("#697972"), 3.0),
		"seam": _material(Color("#434d48")),
		"linen": _fabric(Color("#b7b4a7"), 3.5),
		"blanket": _fabric(Color("#68736d"), 2.2),
		"metal": _material(Color("#777b77"), 0.48),
		"ceramic": _material(Color("#9a9a88"), 0.60),
		"cup": _material(Color("#41665e"), 0.56),
		"coffee": _material(Color("#342218"), 0.72),
		"book": _material(Color("#735c4e"), 0.82),
		"paper": _material(Color("#b9af98")),
		"counter": _material(Color("#777b70"), 0.66),
		"rubber": _material(Color("#313638"), 0.92),
		"plant": _material(Color("#596c42"), 0.94),
		"soil": _material(Color("#4b382a"), 1.0),
		"terracotta": _material(Color("#96654e"), 0.87),
		"fold": _fabric(Color("#8b9384"), 2.2),
		"screen": _material(Color("#20272b"), 0.40)
	}
	materials["metal"].metallic = 0.65

func _box(parent: Node3D, center: Vector3, size: Vector3, material: String, radius: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var key := str(size) + ":" + str(radius)
	if not mesh_cache.has(key):
		if radius > 0.0:
			mesh_cache[key] = _rounded_box(size, radius)
		else:
			var mesh := BoxMesh.new()
			mesh.size = size
			mesh_cache[key] = mesh
	node.mesh = mesh_cache[key]
	node.material_override = materials[material]
	parent.add_child(node)
	node.position = center
	return node

# Bevelled cushions and wood edges use actual low-poly geometry, not a texture.
func _rounded_box(size: Vector3, radius: float) -> ArrayMesh:
	var half := size * 0.5
	var r := minf(radius, minf(half.x, minf(half.y, half.z)) * 0.95)
	var inner := half - Vector3.ONE * r
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for axis in range(3):
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var us: Array[float] = [-half[u], -inner[u], 0.0, inner[u], half[u]]
		var vs: Array[float] = [-half[v], -inner[v], 0.0, inner[v], half[v]]
		for side in [-1.0, 1.0]:
			var normal: Vector3 = axes[axis] * float(side)
			for i in range(4):
				for j in range(4):
					var a := normal * half[axis] + axes[u] * us[i] + axes[v] * vs[j]
					var b := normal * half[axis] + axes[u] * us[i + 1] + axes[v] * vs[j]
					var c := normal * half[axis] + axes[u] * us[i + 1] + axes[v] * vs[j + 1]
					var d := normal * half[axis] + axes[u] * us[i] + axes[v] * vs[j + 1]
					# Godot uses clockwise front-face winding.
					var points: Array[Vector3] = []
					if float(side) > 0.0:
						points.assign([a, c, b, a, d, c])
					else:
						points.assign([a, b, c, a, c, d])
					for p in points:
						var q := Vector3(clampf(p.x, -inner.x, inner.x), clampf(p.y, -inner.y, inner.y), clampf(p.z, -inner.z, inner.z))
						var n := (p - q).normalized()
						st.set_normal(n)
						st.set_uv(Vector2(p[u] / size[u] + 0.5, p[v] / size[v] + 0.5))
						st.add_vertex(q + n * r)
	st.index()
	return st.commit()

func _cylinder(parent: Node3D, center: Vector3, radius: float, height: float, material: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = materials[material]
	parent.add_child(node)
	node.position = center
	return node

func _potted_plant(parent: Node3D, center: Vector3) -> void:
	_cylinder(parent, center + Vector3(0, 0.075, 0), 0.085, 0.15, "terracotta")
	_cylinder(parent, center + Vector3(0, 0.151, 0), 0.073, 0.012, "soil")
	for i in range(7):
		var angle := TAU * float(i) / 7.0
		var leaf := _box(parent, center + Vector3(cos(angle) * 0.052, 0.24 + 0.02 * float(i % 3), sin(angle) * 0.052), Vector3(0.065, 0.16, 0.025), "plant", 0.012)
		leaf.rotation = Vector3(0.0, -angle, -0.48)

func _legs(parent: Node3D, width: float, depth: float, height: float, material: String, thickness: float = 0.065) -> void:
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			_box(parent, Vector3(float(x) * (width * 0.5 - thickness), height * 0.5, float(z) * (depth * 0.5 - thickness)), Vector3(thickness, height, thickness), material, 0.008)

# Authored bedding surface, with restrained fabric drape and stitched edge.
# A single mesh replaces the flat blanket slab, bounded by the old footprint.
func _bedspread(parent: Node3D, width: float, depth: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 20
	var rows := 26
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	for j in range(rows + 1):
		var v := float(j) / float(rows)
		for i in range(cols + 1):
			var u := float(i) / float(cols)
			var side := absf(u - 0.5) * 2.0
			var drop := 0.068 * pow(side, 10.0) + 0.045 * pow(v, 14.0)
			var fold := 0.012 * sin(u * TAU * 3.0 + v * 1.8) * sin(v * PI) + 0.006 * sin(v * TAU * 2.0 + u * 2.4)
			points.append(Vector3((u - 0.5) * (width - 0.035), 0.62 + fold - drop, (-0.12 + v * 0.60) * depth))
			uv.append(Vector2(u, v))
	for j in range(rows):
		for i in range(cols):
			var a := j * (cols + 1) + i
			var b := a + 1
			var c := a + cols + 1
			var d := c + 1
			for index in [a, b, d, a, d, c]:
				st.set_uv(uv[index])
				st.add_vertex(points[index])
	st.index()
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "DrapedBedspread"
	node.mesh = st.commit()
	node.material_override = materials["blanket"]
	parent.add_child(node)
	return node

func _build_prop(parent: Node3D, kind: String, id: String, footprint: Vector2, include_hob: bool = true) -> void:
	var w := footprint.x
	var d := footprint.y
	match kind:
		"table":
			var h := 0.45 if id == "CoffeeTable" else 0.75
			_legs(parent, w, d, h - 0.06, "darkwood")
			_box(parent, Vector3(0, h - 0.11, 0), Vector3(w - 0.13, 0.10, d - 0.13), "darkwood", 0.012)
			_box(parent, Vector3(0, h - 0.03, 0), Vector3(w, 0.06, d), "wood", 0.018)
			_cylinder(parent, Vector3(w * 0.19, h + 0.012, -d * 0.16), 0.095, 0.024, "ceramic")
			_cylinder(parent, Vector3(w * 0.19, h + 0.055, -d * 0.16), 0.045, 0.09, "cup")
			_cylinder(parent, Vector3(w * 0.19, h + 0.101, -d * 0.16), 0.036, 0.003, "coffee")
			_box(parent, Vector3(w * 0.19 + 0.053, h + 0.057, -d * 0.16), Vector3(0.033, 0.045, 0.018), "cup", 0.008)
			var book := _box(parent, Vector3(-w * 0.18, h + 0.018, d * 0.12), Vector3(0.18, 0.036, 0.23), "book", 0.008)
			book.rotation.y = 0.19
			_box(book, Vector3(0, 0, 0), Vector3(0.16, 0.020, 0.229), "paper", 0.003)
			_box(book, Vector3(0, 0.019, -0.065), Vector3(0.125, 0.003, 0.030), "paper", 0.001)
			if id == "CoffeeTable":
				_box(parent, Vector3(w * 0.25, h + 0.014, d * 0.24), Vector3(0.16, 0.028, 0.055), "rubber", 0.008)
			else:
				_cylinder(parent, Vector3(-w * 0.27, h + 0.015, -d * 0.25), 0.11, 0.03, "ceramic")
		"sofa":
			# The length runs along Z, with back on the wall-facing X edge.
			_legs(parent, w, d, 0.10, "darkwood", 0.055)
			_box(parent, Vector3(0, 0.22, 0), Vector3(w, 0.27, d), "fabric", 0.055)
			_box(parent, Vector3(-w * 0.37, 0.54, 0), Vector3(w * 0.26, 0.62, d), "fabric", 0.07)
			for end in [-1.0, 1.0]:
				_box(parent, Vector3(w * 0.04, 0.42, float(end) * (d * 0.5 - 0.085)), Vector3(w * 0.82, 0.42, 0.17), "fabric", 0.055)
			var seat_length := (d - 0.36) / 3.0
			for index in range(3):
				var z := (float(index) - 1.0) * seat_length
				_box(parent, Vector3(w * 0.10, 0.41, z), Vector3(w * 0.68, 0.14, seat_length - 0.025), "cushion", 0.05)
				_box(parent, Vector3(-w * 0.22, 0.62, z), Vector3(w * 0.17, 0.34, seat_length - 0.025), "cushion", 0.05)
			var pillow := _box(parent, Vector3(w * 0.05, 0.56, -d * 0.30), Vector3(0.28, 0.13, 0.28), "blanket", 0.06)
			pillow.rotation.y = -0.22
			var second_pillow := _box(parent, Vector3(w * 0.03, 0.55, d * 0.28), Vector3(0.27, 0.13, 0.28), "linen", 0.055)
			second_pillow.rotation.y = 0.31
		"bed":
			_legs(parent, w, d, 0.13, "darkwood")
			_box(parent, Vector3(0, 0.25, 0), Vector3(w, 0.24, d), "wood", 0.025)
			_box(parent, Vector3(0, 0.43, 0), Vector3(w - 0.06, 0.23, d - 0.07), "linen", 0.07)
			_box(parent, Vector3(0, 0.48, -d * 0.5 + 0.055), Vector3(w, 0.70, 0.11), "darkwood", 0.025)
			for x in [-0.24, 0.24]:
				_box(parent, Vector3(w * float(x), 0.60, -d * 0.28), Vector3(w * 0.41, 0.12, 0.38), "linen", 0.055)
			_bedspread(parent, w, d)
			_box(parent, Vector3(0, 0.615, -d * 0.12), Vector3(w - 0.13, 0.038, 0.16), "fold", 0.018)
		"nightstand":
			_legs(parent, w, d, 0.58, "darkwood", 0.055)
			_box(parent, Vector3(0, 0.596, 0), Vector3(w, 0.038, d), "wood", 0.012)
		"cabinet":
			if id == "BedroomCabinet" and w < 1.2:
				_box(parent, Vector3(0, 0.94, 0), Vector3(w, 1.88, d), "darkwood", 0.015)
				for drawer in range(4):
					_box(parent, Vector3(0, 0.25 + 0.37 * float(drawer), d * 0.5 - 0.02), Vector3(w - 0.05, 0.33, 0.04), "wood", 0.006)
				return
			var front := -1.0 if id == "Cabinet" else 1.0
			_legs(parent, w, d, 0.09, "darkwood")
			_box(parent, Vector3(0, 0.41, 0), Vector3(w, 0.66, d - 0.04), "wood", 0.018)
			_box(parent, Vector3(0, 0.765, 0), Vector3(w, 0.05, d), "wood", 0.014)
			for index in range(3):
				var x := (float(index) - 1.0) * w / 3.0
				_box(parent, Vector3(x, 0.40, front * (d * 0.5 - 0.02)), Vector3(w / 3.0 - 0.025, 0.58, 0.035), "darkwood", 0.008)
				_box(parent, Vector3(x, 0.55, front * (d * 0.5 - 0.002)), Vector3(0.12, 0.035, 0.035), "metal", 0.007)
			if id == "BedroomCabinet":
				# Small stacked books and framed photo remain on the existing top.
				for i in range(3):
					var stack := _box(parent, Vector3(-w * 0.24, 0.806 + float(i) * 0.035, 0), Vector3(0.23, 0.032, 0.18), "book" if i != 1 else "paper", 0.006)
					stack.rotation.y = float(i - 1) * 0.13
				var frame := _box(parent, Vector3(w * 0.25, 0.88, -d * 0.18), Vector3(0.18, 0.17, 0.035), "darkwood", 0.008)
				frame.rotation.x = -0.20
				_box(frame, Vector3(0, 0, 0.019), Vector3(0.135, 0.125, 0.008), "paper", 0.002)
			else:
				# Television and plant fit the cabinet footprint, with true depth.
				_box(parent, Vector3(0, 0.815, 0), Vector3(0.46, 0.045, 0.22), "rubber", 0.009)
				_box(parent, Vector3(0, 0.88, 0), Vector3(0.09, 0.13, 0.075), "rubber", 0.005)
				var tv := _box(parent, Vector3(0, 1.12, 0), Vector3(minf(w * 0.61, 1.05), 0.44, 0.075), "rubber", 0.012)
				_box(tv, Vector3(0, 0, -0.040), Vector3(minf(w * 0.61, 1.05) - 0.035, 0.405, 0.006), "screen", 0.002)
				_potted_plant(parent, Vector3(w * 0.38, 0.79, 0))
		"counter":
			_box(parent, Vector3(0, 0.43, 0), Vector3(w, 0.86, d - 0.04), "darkwood", 0.015)
			_box(parent, Vector3(0, 0.885, 0), Vector3(w, 0.05, d), "counter", 0.015)
			for index in range(3):
				var x := (float(index) - 1.0) * w / 3.0
				_box(parent, Vector3(x, 0.40, d * 0.5 - 0.025), Vector3(w / 3.0 - 0.025, 0.69, 0.035), "wood", 0.008)
				_box(parent, Vector3(x, 0.68, d * 0.5 - 0.006), Vector3(0.14, 0.035, 0.025), "metal", 0.006)
			_box(parent, Vector3(-w * 0.22, 0.92, 0), Vector3(0.39, 0.035, 0.40), "metal", 0.016)
			_box(parent, Vector3(-w * 0.22, 0.94, 0), Vector3(0.30, 0.012, 0.30), "seam", 0.014)
			_cylinder(parent, Vector3(-w * 0.22, 1.00, -d * 0.30), 0.025, 0.18, "metal")
			if include_hob:
				_box(parent, Vector3(w * 0.25, 0.925, 0), Vector3(0.50, 0.03, 0.48), "rubber", 0.009)
				for x in [-0.12, 0.12]:
					for z in [-0.12, 0.12]:
						_cylinder(parent, Vector3(w * 0.25 + float(x), 0.95, float(z)), 0.085, 0.022, "metal")
						_cylinder(parent, Vector3(w * 0.25 + float(x), 0.966, float(z)), 0.05, 0.012, "rubber")
		"chair":
			_legs(parent, w, d, 0.42, "darkwood", 0.04)
			_box(parent, Vector3(0, 0.46, 0), Vector3(w, 0.09, d), "fabric", 0.045)
			_box(parent, Vector3(-w * 0.42, 0.69, 0), Vector3(0.08, 0.44, d), "fabric", 0.04)
		_:
			_box(parent, Vector3(0, 0.35, 0), Vector3(w, 0.70, d), "wood", 0.02)
