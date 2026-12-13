extends CanvasLayer
# A0.9: isolated developer asset browser. Only the selected asset is instantiated.
const Catalog = preload("res://scripts/assets/asset_catalog.gd")
const LicensedCharacter = preload("res://scripts/assets/licensed_character.gd")
const SwatPreview = preload("res://scripts/assets/swat_candidate_preview.gd")
const CharacterRig = preload("res://scripts/rendering/character_rig.gd")
const PROBE_POSES := ["idle","walk","walk_b","strafe_l","strafe_r"]
const FURNITURE = {"sofa":Vector2(0.95,2.15),"table":Vector2(1.45,0.85),"chair":Vector2(0.5,0.5),"bed":Vector2(1.55,2.05),"cabinet":Vector2(1.0,0.45),"counter":Vector2(1.65,0.65)}
var entries: Array
var visible_entries: Array = []
var category: OptionButton
var search_field: LineEdit
var listing: ItemList
var details: Label
var viewport_container: SubViewportContainer
var preview_viewport: SubViewport
var probe_pose: OptionButton
var probe_button: Button
var probe_result: Label
var preview_serial := 0
var texture_preview: TextureRect
var stage: Node3D
var camera: Camera3D
var swat_fill: DirectionalLight3D
var travel_floor: MeshInstance3D
var travel_toggle: CheckButton
var current: Node3D
var audio: AudioStreamPlayer
var furniture_builder: Node
var selected: Dictionary = {}
var was_paused := false
var yaw := 35.0
var elevation := 55.0
var framing := 4.0
var zoom := 1.0
var target := Vector3(0,0.7,0)

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	was_paused = get_tree().paused
	get_tree().paused = true
	entries = Catalog.entries()
	if SwatPreview.available():
		entries.push_front({"id":"licensed.swat_operator.preview","type":"skeletal_model","category":"swat_candidate","event":"retargeted","author":"Mateusz Woliński / Quaternius / 100STYLE","license":"CC BY 4.0 / CC0","review":"LIBRARY ONLY - visual approval pending","path":SwatPreview.MODEL})
	entries.append({"id":"licensed.operator_bamen.native","type":"skeletal_model","category":"licensed_character","event":"native_material","author":"BAMEN / Quaternius / 100STYLE","license":"CC BY 4.0 / CC0","review":"GPU test: original materials","path":"res://scripts/assets/licensed_character.gd"})
	entries.append({"id":"licensed.operator_bamen.depth_shader","type":"skeletal_model","category":"licensed_character","event":"depth_shader","author":"BAMEN / Quaternius / 100STYLE","license":"CC BY 4.0 / CC0","review":"GPU test: gameplay shader, no occluders","path":"res://scripts/assets/licensed_character.gd"})
	for key in ["outdoor_shrub", "outdoor_tree", "outdoor_bench"]:
		entries.append({"id":"licensed." + key,"type":"licensed_model","category":"licensed_outdoor","event":key,"author":"Poly Haven","license":"CC0","review":"preview_pending","path":"res://scripts/assets/realistic_visuals.gd"})
	for key in ["bed", "electric_stove", "nightstand", "cutting_board", "television", "alarm_clock", "tea_set"]:
		entries.append({"id":"licensed." + key,"type":"licensed_model","category":"licensed_interior","event":key,"author":"Poly Haven","license":"CC0","review":"preview_pending","path":"res://scripts/assets/realistic_visuals.gd"})
	# Generated models are preview-only until geometry and orientation are approved.
	var generated = preload("res://scripts/assets/generated_visuals.gd")
	for key in ["BED","STOVE","DOOR","COUNTER"]:
		var path: String = generated.path_for(key)
		if ResourceLoader.exists(path):
			entries.append({"id":"generated." + key.to_lower(),"type":"generated_model","category":"generated_interior","event":key,"author":"Shadow Entry / Stable Fast 3D","license":"review pending","review":"REJECTED / LIBRARY ONLY","path":path})
	var backdrop := PanelContainer.new()
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#171d21")
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	backdrop.add_theme_stylebox_override("panel", style)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	backdrop.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var heading := Label.new()
	heading.text = "ASSET LIBRARY  /  %d assets" % entries.size()
	heading.add_theme_font_size_override("font_size", 24)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_button(header,"CLOSE",_close)
	var filters := HBoxContainer.new()
	layout.add_child(filters)
	category = OptionButton.new()
	category.custom_minimum_size = Vector2(190,44)
	category.add_item("All categories")
	var categories: Array[String] = []
	for entry in entries:
		var name_text := String(entry["category"])
		if not categories.has(name_text):
			categories.append(name_text)
	categories.sort()
	for name_text in categories:
		category.add_item(name_text)
	filters.add_child(category)
	search_field = LineEdit.new()
	search_field.placeholder_text = "Search asset ID, category, event or author"
	search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filters.add_child(search_field)
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(content)
	listing = ItemList.new()
	listing.custom_minimum_size.x = 310
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.add_theme_constant_override("v_separation", 12)
	content.add_child(listing)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(right)
	details = Label.new()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(details)
	var preview_area := Control.new()
	preview_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_area.custom_minimum_size.y = 180
	right.add_child(preview_area)
	viewport_container = SubViewportContainer.new()
	preview_area.add_child(viewport_container)
	viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	preview_viewport = viewport
	viewport.own_world_3d = true
	viewport.size = Vector2i(640,360)
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport_container.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	stage = Node3D.new()
	world.add_child(stage)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#303a40")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d9e0ea")
	env.ambient_light_energy = 0.65
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50,-40,0)
	sun.light_energy = 1.0
	world.add_child(sun)
	swat_fill = DirectionalLight3D.new()
	swat_fill.rotation_degrees = Vector3(-28, 145, 0)
	swat_fill.light_energy = 0.65
	swat_fill.light_color = Color("#e5edff")
	swat_fill.visible = false
	world.add_child(swat_fill)
	travel_floor = _make_travel_floor()
	world.add_child(travel_floor)
	travel_floor.hide()
	texture_preview = TextureRect.new()
	preview_area.add_child(texture_preview)
	texture_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_preview.hide()
	var actions := HBoxContainer.new()
	right.add_child(actions)
	_button(actions,"ROTATE",_rotate)
	_button(actions,"TOP / ANGLE",_toggle_angle)
	_button(actions,"ZOOM +",_change_zoom.bind(0.8))
	_button(actions,"ZOOM -",_change_zoom.bind(1.25))
	_button(actions,"REPLAY / PLAY",_replay)
	_button(actions,"CREDITS",_show_credits)
	var diagnostics := HBoxContainer.new()
	right.add_child(diagnostics)
	probe_pose = OptionButton.new()
	for mode in PROBE_POSES:
		probe_pose.add_item(mode)
	probe_pose.custom_minimum_size = Vector2(120,44)
	diagnostics.add_child(probe_pose)
	travel_toggle = CheckButton.new()
	travel_toggle.text = "TRAVEL"
	travel_toggle.button_pressed = true
	travel_toggle.custom_minimum_size.y = 44
	diagnostics.add_child(travel_toggle)
	travel_toggle.toggled.connect(_toggle_travel)
	travel_toggle.hide()
	probe_pose.item_selected.connect(_probe_select_pose)
	probe_button = Button.new()
	probe_button.text = "CHECK DRAW"
	probe_button.custom_minimum_size.y = 44
	diagnostics.add_child(probe_button)
	probe_button.pressed.connect(_check_draw)
	probe_result = Label.new()
	probe_result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	probe_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diagnostics.add_child(probe_result)
	probe_pose.hide()
	probe_button.hide()
	probe_result.hide()
	audio = AudioStreamPlayer.new()
	add_child(audio)
	category.item_selected.connect(func(_index: int): _filter())
	search_field.text_changed.connect(func(_value: String): _filter())
	listing.item_selected.connect(_select)
	_filter()

func _button(parent: Control, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 44
	button.pressed.connect(callback)
	parent.add_child(button)

func _filter() -> void:
	_clear_preview()
	selected = {}
	visible_entries.clear()
	listing.clear()
	var wanted := category.get_item_text(category.selected) if category.selected > 0 else ""
	var term := search_field.text.strip_edges().to_lower()
	for entry in entries:
		if not wanted.is_empty() and String(entry["category"]) != wanted:
			continue
		var haystack := ("%s %s %s %s" % [entry["id"],entry["category"],entry["event"],entry["author"]]).to_lower()
		if not term.is_empty() and not haystack.contains(term):
			continue
		visible_entries.append(entry)
		listing.add_item(String(entry["id"]))
	if not visible_entries.is_empty():
		listing.select(0)
		_select(0)
	else:
		details.text = "No matching assets."

func _pose_modes() -> Array:
	var modes := PROBE_POSES.duplicate()
	if is_instance_valid(current) and String(selected.get("category", "")) == "swat_candidate" and bool(current.get_meta("accad_comparison_ready", false)):
		modes.append_array(SwatPreview.ACCAD_MODES)
		modes.append_array(current.get_meta("accad_loop_modes", []))
		if current.get_meta("accad_loop_modes", []).size() == 2:
			modes.append("direction_sequence")
	return modes

func _refresh_pose_options() -> void:
	probe_pose.clear()
	for mode in _pose_modes():
		var label := String(mode)
		if mode == "accad_walk":
			label = "ACCAD forward"
		elif mode == "accad_walk_b":
			label = "ACCAD backward"
		elif mode == "accad_loop_walk":
			label = "ACCAD forward loop (test)"
		elif mode == "accad_loop_walk_b":
			label = "ACCAD backward loop (test)"
		elif mode == "direction_sequence":
			label = "4-way movement test"
		probe_pose.add_item(label)
	probe_pose.select(0)

func _clear_preview() -> void:
	preview_serial += 1
	travel_toggle.hide()
	travel_floor.hide()
	details.tooltip_text = ""
	swat_fill.visible = false
	camera.environment.ambient_light_energy = 0.65
	probe_pose.hide()
	probe_button.hide()
	probe_button.disabled = false
	probe_result.hide()
	probe_result.text = ""
	preview_viewport.transparent_bg = false
	audio.stop()
	audio.stream = null
	texture_preview.texture = null
	texture_preview.hide()
	viewport_container.show()
	if is_instance_valid(current):
		stage.remove_child(current)
		current.free()
	current = null
	if is_instance_valid(furniture_builder):
		furniture_builder.free()
	furniture_builder = null

func _select(index: int) -> void:
	if index < 0 or index >= visible_entries.size():
		return
	_clear_preview()
	selected = visible_entries[index]
	var asset_id := String(selected["event"])
	var group := String(selected["category"])
	details.text = "%s  |  %s\n%s  |  %s  |  %s" % [selected["id"],selected["type"],selected["author"],selected["license"],selected["review"]]
	var asset_type := String(selected["type"])
	if asset_type == "audio":
		audio.stream = load(selected["path"]) as AudioStream
		details.text += "\nTap PLAY to audition."
		return
	if asset_type == "texture":
		texture_preview.texture = load(selected["path"]) as Texture2D
		texture_preview.show()
		viewport_container.hide()
		return
	match group:
		"architecture": current = Catalog.build_architecture(asset_id)
		"interior": current = Catalog.build_interior(asset_id)
		"outdoor": current = Catalog.build_outdoor(asset_id)
		"licensed_interior", "licensed_outdoor":
			var mount := Node3D.new()
			stage.add_child(mount)
			var realistic = preload("res://scripts/assets/realistic_visuals.gd")
			var preview_sizes := {"outdoor_bench":Vector2(1.2,0.55),"bed":Vector2(1.6,2.1),"electric_stove":Vector2(0.62,0.65),"nightstand":Vector2(0.55,0.55),"cutting_board":Vector2(0.4,0.3),"television":Vector2(0.48,0.34),"alarm_clock":Vector2(0.16,0.12),"tea_set":Vector2(0.48,0.32)}
			var footprint: Vector2 = preview_sizes.get(asset_id,Vector2(2.0,2.0))
			var model: Node3D = realistic.attach(mount,asset_id,asset_id,footprint)
			stage.remove_child(mount)
			if model != null:
				current = mount
				details.text += "\nPowered by Poly Haven / CC0. Original materials."
				if not realistic.approved_for_scene(asset_id,asset_id):
					details.text += "\nLIBRARY ONLY: requires suitability and orientation review."
			else:
				mount.free()
		"generated_interior":
			var mount := Node3D.new()
			stage.add_child(mount)
			var generated = preload("res://scripts/assets/generated_visuals.gd")
			var model: Node3D = generated.attach(mount,asset_id,Vector2(1.6,2.1) if asset_id == "BED" else Vector2.ZERO)
			stage.remove_child(mount)
			if model != null:
				current = mount
				elevation = 88.0
				details.text += "\nRejected visual-quality trial. Reference only; not approved for gameplay."
			else:
				mount.free()
		"vehicle": current = Catalog.build_vehicle(asset_id)
		"swat_candidate":
			current = SwatPreview.attach(stage)
			if current != null:
				swat_fill.visible = true
				travel_toggle.show()
				travel_floor.visible = travel_toggle.button_pressed
				camera.environment.ambient_light_energy = 0.9
				stage.remove_child(current)
				_refresh_pose_options()
				probe_pose.show()
				probe_button.show()
				probe_result.show()
				details.text += "\n1.80 m | 43,699 triangles | " + ("Compact stance; calibrated travel preview." if bool(current.get_meta("compact_idle_ready", false)) else "Original idle; compact pose unavailable.")
				details.tooltip_text = SwatPreview.CREDIT + "\n" + SwatPreview.SOURCE + "\n" + SwatPreview.MOTION_SOURCE + "\n" + SwatPreview.LICENSE + "\n" + SwatPreview.ACCAD_CREDIT
				details.text += "\nACCAD options: recorded single cycles and experimental loops. Not approved for gameplay. Full attribution: tap CREDITS."
		"licensed_character":
			stage.add_child(Node3D.new())
			var mount := stage.get_child(stage.get_child_count() - 1) as Node3D
			var model: Node3D = LicensedCharacter.attach(mount)
			if model != null:
				current = mount
				if asset_id == "depth_shader":
					# Reuse the exact gameplay surface override, but without map depth.
					var shader_probe = CharacterRig.new()
					mount.add_child(shader_probe)
					shader_probe.imported_character = model
					shader_probe._apply_imported_materials()
				details.text += "\n" + LicensedCharacter.CREDIT + "\n" + LicensedCharacter.SOURCE
				_refresh_pose_options()
				probe_pose.show()
				probe_button.show()
				probe_result.show()
				probe_result.text = "Select pose, then check draw."
			else:
				mount.free()
			if current != null:
				stage.remove_child(current)
		"character": current = Catalog.build_character(asset_id)
		"animation": current = Catalog.build_character("civilian_casual")
		"effect": current = Catalog.build_effect(asset_id)
		"furniture":
			var factory = load(selected["path"])
			furniture_builder = factory.new()
			furniture_builder.call("_build_materials")
			current = Node3D.new()
			# Use the same imported art as the live map when present.
			stage.add_child(current)
			var realistic = preload("res://scripts/assets/realistic_visuals.gd")
			var licensed: Node3D = realistic.attach(current,asset_id,asset_id.capitalize(),FURNITURE.get(asset_id,Vector2.ONE))
			if licensed == null:
				furniture_builder.call("_build_prop",current,asset_id,asset_id.capitalize(),FURNITURE.get(asset_id,Vector2.ONE))
				details.text += "\nTemporary procedural placeholder."
			else:
				details.text += "\nSource: Poly Haven / CC0 (Powered by Poly Haven)"
			stage.remove_child(current)
	if current == null:
		details.text += "\nPreview unavailable."
		return
	stage.add_child(current)
	var bounds: AABB = current.get_meta("reference_bounds") if group == "swat_candidate" else _mesh_bounds(current)
	if bounds.size.length() > 0.01:
		target = bounds.get_center()
		framing = maxf(1.0,bounds.size.length() * 1.35)
	else:
		target = Vector3(0,1.1,0)
		framing = 5.0
	details.text += "\nApprox. mesh bounds: %.2f × %.2f × %.2f m" % [bounds.size.x,bounds.size.y,bounds.size.z] if group != "effect" else "\nEffect preview; outdoors enabled."
	zoom = 1.0
	_update_camera()
	if group == "swat_candidate":
		elevation = 22.0
		framing = maxf(framing, 2.8)
		_update_camera()
		_probe_select_pose(0)
	elif group == "licensed_character":
		_probe_select_pose(0)
	else:
		_replay()

func _mesh_bounds(node: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for part in node.find_children("*","MeshInstance3D",true,false):
		var mesh_part := part as MeshInstance3D
		if mesh_part.mesh == null:
			continue
		var box: AABB = mesh_part.global_transform * mesh_part.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds

func _replay() -> void:
	if audio.stream != null:
		audio.stop()
		audio.play()
	if current == null:
		return
	var group := String(selected.get("category",""))
	if group == "effect":
		var effects = load("res://scripts/assets/effect_library.gd")
		effects.set_emitting(current,true)
	elif group == "swat_candidate":
		SwatPreview.reset_travel(current)
		if _pose_modes()[probe_pose.selected] == "direction_sequence":
			if SwatPreview.start_direction_sequence(current):
				probe_result.text = SwatPreview.direction_sequence_label(current)
			else:
				probe_result.text = "Four-direction test unavailable."
			_update_camera()
			return
		SwatPreview.play(current, _pose_modes()[probe_pose.selected])
		_update_camera()
		var velocity := SwatPreview.travel_velocity(current, _pose_modes()[probe_pose.selected])
		probe_result.text = "Travel %.2f m/s | replay to restart" % velocity.length() if travel_toggle.button_pressed and not velocity.is_zero_approx() else "Playing in place."
	elif group == "licensed_character":
		var player: AnimationPlayer = LicensedCharacter.animation_player(current)
		if player != null:
			var clip: StringName = LicensedCharacter.clip_for(player,_pose_modes()[probe_pose.selected])
			player.speed_scale = 1.0
			player.stop()
			player.play(clip)
			probe_result.text = "Playing selected clip."
	elif group in ["character","animation"]:
		var player := current.get_node_or_null("PreviewAnimations") as AnimationPlayer
		if player != null:
			var clip := String(selected["event"]) if group == "animation" else "idle"
			if player.has_animation(clip):
				player.stop()
				player.play(clip)

# A fixed sampled pose makes the two material variants comparable.
func _probe_select_pose(index: int, force_freeze: bool = false) -> void:
	if not is_instance_valid(current) or String(selected.get("category","")) not in ["licensed_character", "swat_candidate"]:
		return
	if index < 0 or index >= _pose_modes().size():
		return
	if String(selected.get("category","")) == "swat_candidate":
		if _pose_modes()[index] == "direction_sequence":
			SwatPreview.reset_travel(current)
			SwatPreview.sample(current, "idle", 0.0)
			_update_camera()
			probe_result.text = "Tap REPLAY for the four-direction test."
			return
		if SwatPreview.direction_sequence_active(current):
			SwatPreview.reset_travel(current)
			SwatPreview.sample(current, "idle", 0.0)
		if not force_freeze and float(current.get_meta("travel_distance", 0.0)) < 1.5999 and SwatPreview.transition(current, _pose_modes()[index]):
			probe_result.text = "Playing blended clip: " + _pose_modes()[index]
			return
		SwatPreview.reset_travel(current)
		SwatPreview.sample(current, _pose_modes()[index], 0.35)
		_update_camera()
		probe_result.text = "Frozen retargeted pose: " + _pose_modes()[index]
		return
	var player := LicensedCharacter.animation_player(current)
	if player != null:
		player.speed_scale = 0.0
		LicensedCharacter.sample(current,_pose_modes()[index],0.35)
		probe_result.text = "Frozen pose: " + _pose_modes()[index]

# Explicit GPU readback, never on the gameplay frame loop.
# Transparent background makes nonzero alpha a direct visibility signal.
func _check_draw() -> void:
	if not is_instance_valid(current) or String(selected.get("category","")) not in ["licensed_character", "swat_candidate"]:
		return
	var serial := preview_serial
	_probe_select_pose(probe_pose.selected, true)
	probe_button.disabled = true
	travel_floor.hide()
	preview_viewport.transparent_bg = true
	probe_result.text = "Checking rendered pixels..."
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or serial != preview_serial:
		return
	var image := preview_viewport.get_texture().get_image()
	travel_floor.visible = String(selected.get("category", "")) == "swat_candidate" and travel_toggle.button_pressed
	preview_viewport.transparent_bg = false
	probe_button.disabled = false
	if image == null or image.is_empty():
		probe_result.text = "GPU readback unavailable."
		return
	var w := image.get_width()
	var h := image.get_height()
	if image.get_pixel(0,0).a > 0.1 or image.get_pixel(w-1,0).a > 0.1 or image.get_pixel(0,h-1).a > 0.1 or image.get_pixel(w-1,h-1).a > 0.1:
		probe_result.text = "Inconclusive: background or frame edges are opaque. Zoom out and retry."
		return
	var hits := 0
	var samples := 0
	for y in range(0,h,2):
		for x in range(0,w,2):
			samples += 1
			if image.get_pixel(x,y).a > 0.1:
				hits += 1
	var percent := 100.0 * float(hits) / float(maxi(samples,1))
	if hits == 0:
		probe_result.text = "NOT VISIBLE: no model pixels."
	else:
		probe_result.text = "VISIBLE: %.2f%% of sampled frame." % percent

# One lightweight, fixed-world grid: 25cm spacing. No floor collision or
# extra gameplay object. It is hidden during the model-only GPU draw test.
func _make_travel_floor() -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#75858b")
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, material)
	for i in range(-12, 13):
		var x := float(i) * 0.25
		mesh.surface_add_vertex(Vector3(x, -0.006, -3.0))
		mesh.surface_add_vertex(Vector3(x, -0.006, 3.0))
		mesh.surface_add_vertex(Vector3(-3.0, -0.006, x))
		mesh.surface_add_vertex(Vector3(3.0, -0.006, x))
	mesh.surface_end()
	var result := MeshInstance3D.new()
	result.mesh = mesh
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result

func _toggle_travel(enabled: bool) -> void:
	if not is_instance_valid(current) or String(selected.get("category", "")) != "swat_candidate":
		return
	SwatPreview.reset_travel(current)
	travel_floor.visible = enabled
	_replay()

func _process(delta: float) -> void:
	if not is_instance_valid(current) or String(selected.get("category", "")) != "swat_candidate":
		return
	if SwatPreview.direction_sequence_active(current):
		var before := current.position
		var complete := SwatPreview.advance_direction_sequence(current, delta, travel_toggle.button_pressed)
		if current.position != before:
			_update_camera()
		probe_result.text = "4-way test complete. Tap REPLAY." if complete else SwatPreview.direction_sequence_label(current)
		return
	if not travel_toggle.button_pressed:
		return
	var previous := current.position
	var finished := SwatPreview.advance_travel(current, delta)
	if current.position != previous:
		_update_camera()
	if finished:
		probe_result.text = "Travel finished (%.2f m). Settling to idle. Tap REPLAY." % float(current.get_meta("travel_distance", 0.0))

func _show_credits() -> void:
	if selected.is_empty():
		return
	var dialog := AcceptDialog.new()
	dialog.title = "Asset attribution"
	dialog.dialog_text = String(selected.get("author", "")) + " | " + String(selected.get("license", ""))
	if String(selected.get("category", "")) == "swat_candidate":
		dialog.dialog_text = SwatPreview.CREDIT + "\n\n" + SwatPreview.SOURCE + "\n" + SwatPreview.MOTION_SOURCE + "\n" + SwatPreview.LICENSE
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(700, 280))

func _rotate() -> void:
	yaw = fposmod(yaw + 45.0,360.0)
	_update_camera()

func _toggle_angle() -> void:
	elevation = 88.0 if elevation < 80.0 else (22.0 if String(selected.get("category", "")) == "swat_candidate" else 55.0)
	_update_camera()

func _change_zoom(factor: float) -> void:
	zoom = clampf(zoom * factor,0.35,3.0)
	_update_camera()

func _update_camera() -> void:
	var y := deg_to_rad(yaw)
	var e := deg_to_rad(elevation)
	var direction := Vector3(sin(y)*cos(e),sin(e),cos(y)*cos(e))
	var focus := target
	if is_instance_valid(current) and String(selected.get("category", "")) == "swat_candidate":
		focus += current.position
	camera.position = focus + direction * maxf(12.0,framing*3.0)
	camera.look_at(focus,Vector3.UP)
	camera.size = framing * zoom

func _close() -> void:
	get_tree().paused = was_paused
	queue_free()
