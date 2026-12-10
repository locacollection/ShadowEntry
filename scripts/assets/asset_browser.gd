extends CanvasLayer
# A0.9: isolated developer asset browser. Only the selected asset is instantiated.
const Catalog = preload("res://scripts/assets/asset_catalog.gd")
const FURNITURE = {"sofa":Vector2(0.95,2.15),"table":Vector2(1.45,0.85),"chair":Vector2(0.5,0.5),"bed":Vector2(1.55,2.05),"cabinet":Vector2(1.0,0.45),"counter":Vector2(1.65,0.65)}
var entries: Array
var visible_entries: Array = []
var category: OptionButton
var search_field: LineEdit
var listing: ItemList
var details: Label
var viewport_container: SubViewportContainer
var texture_preview: TextureRect
var stage: Node3D
var camera: Camera3D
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
	entries.append({"id":"licensed.operator_bamen","type":"procedural_model","category":"licensed_character","event":"operator_bamen","author":"BAMEN / Quaternius / 100STYLE","license":"CC BY 4.0 / CC0","review":"preview_pending","path":"res://scripts/assets/licensed_character.gd"})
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

func _clear_preview() -> void:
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
		"vehicle": current = Catalog.build_vehicle(asset_id)
		"licensed_character":
			stage.add_child(Node3D.new())
			var mount := stage.get_child(stage.get_child_count() - 1) as Node3D
			var api = preload("res://scripts/assets/licensed_character.gd")
			var model: Node3D = api.attach(mount)
			stage.remove_child(mount)
			if model != null:
				current = mount
				details.text += "\n" + api.CREDIT + "\n" + api.SOURCE
			else:
				mount.free()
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
	var bounds := _mesh_bounds(current)
	if bounds.size.length() > 0.01:
		target = bounds.get_center()
		framing = maxf(1.0,bounds.size.length() * 1.35)
	else:
		target = Vector3(0,1.1,0)
		framing = 5.0
	details.text += "\nApprox. mesh bounds: %.2f × %.2f × %.2f m" % [bounds.size.x,bounds.size.y,bounds.size.z] if group != "effect" else "\nEffect preview; outdoors enabled."
	zoom = 1.0
	_update_camera()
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
	elif group == "licensed_character":
		var api = preload("res://scripts/assets/licensed_character.gd")
		var player: AnimationPlayer = api.animation_player(current)
		if player != null:
			var clip: StringName = api.clip_for(player,"walk")
			player.speed_scale = 1.0
			player.stop()
			player.play(clip)
	elif group in ["character","animation"]:
		var player := current.get_node_or_null("PreviewAnimations") as AnimationPlayer
		if player != null:
			var clip := String(selected["event"]) if group == "animation" else "idle"
			if player.has_animation(clip):
				player.stop()
				player.play(clip)

func _rotate() -> void:
	yaw = fposmod(yaw + 45.0,360.0)
	_update_camera()

func _toggle_angle() -> void:
	elevation = 88.0 if elevation < 80.0 else 55.0
	_update_camera()

func _change_zoom(factor: float) -> void:
	zoom = clampf(zoom * factor,0.35,3.0)
	_update_camera()

func _update_camera() -> void:
	var y := deg_to_rad(yaw)
	var e := deg_to_rad(elevation)
	var direction := Vector3(sin(y)*cos(e),sin(e),cos(y)*cos(e))
	camera.position = target + direction * maxf(12.0,framing*3.0)
	camera.look_at(target,Vector3.UP)
	camera.size = framing * zoom

func _close() -> void:
	get_tree().paused = was_paused
	queue_free()
