extends Control
# A small view of the SAME world; no duplicated simulation, physics or input.
const LENS_SIZE := Vector2(208, 164)
const VIEW_SIZE := Vector2i(200, 144)
const MAGNIFICATION := 2.0
var lens_view: SubViewport
var lens_camera: Camera2D
var focus_world := Vector2.ZERO
var texture_panel: TextureRect
var caption: Label


func configure(shared_world: World2D) -> void:
	name = "PrecisionMagnifier"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = LENS_SIZE
	lens_view = SubViewport.new()
	lens_view.name = "MagnifiedWorld"
	lens_view.size = VIEW_SIZE
	lens_view.disable_3d = true
	lens_view.gui_disable_input = true
	lens_view.world_2d = shared_world
	lens_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(lens_view)
	lens_camera = Camera2D.new()
	lens_camera.position_smoothing_enabled = false
	lens_view.add_child(lens_camera)
	lens_camera.make_current()
	texture_panel = TextureRect.new()
	texture_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_panel.position = Vector2(4, 4)
	texture_panel.size = Vector2(VIEW_SIZE)
	texture_panel.texture = lens_view.get_texture()
	add_child(texture_panel)
	var cross := Control.new()
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.position = Vector2(4, 4) + Vector2(VIEW_SIZE) * 0.5
	cross.draw.connect(func():
		cross.draw_line(Vector2(-12, 0), Vector2(12, 0), Color(0.08, 0.12, 0.10), 4.0, true)
		cross.draw_line(Vector2(0, -12), Vector2(0, 12), Color(0.08, 0.12, 0.10), 4.0, true)
		cross.draw_line(Vector2(-10, 0), Vector2(10, 0), Color(0.98, 0.87, 0.57), 1.5, true)
		cross.draw_line(Vector2(0, -10), Vector2(0, 10), Color(0.98, 0.87, 0.57), 1.5, true)
	)
	add_child(cross)
	caption = Label.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.position = Vector2(5, 147)
	caption.size = Vector2(198, 16)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 12)
	caption.text = "2x PRECISION"
	add_child(caption)
	hide_lens()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, LENS_SIZE), Color(0.055, 0.085, 0.075, 0.97))
	draw_rect(Rect2(Vector2.ZERO, LENS_SIZE), Color(0.65, 0.78, 0.69), false, 2.0, true)


func show_at(pointer: Vector2, target: Vector2, base_zoom: float, screen_size: Vector2, left_handed: bool, description: String) -> void:
	focus_world = target
	lens_camera.position = target
	lens_camera.zoom = Vector2.ONE * base_zoom * MAGNIFICATION
	lens_camera.force_update_scroll()
	# Prefer above the finger; use below when the upper edge has no room.
	var offset_x := 24.0 if left_handed else -24.0
	var candidate := pointer + Vector2(offset_x - LENS_SIZE.x * 0.5, -LENS_SIZE.y - 32.0)
	if candidate.y < 68.0:
		candidate.y = pointer.y + 32.0
	var limit := (screen_size - LENS_SIZE - Vector2(8, 8)).max(Vector2(8, 68))
	position = candidate.clamp(Vector2(8, 68), limit)
	caption.text = description
	show()
	if DisplayServer.get_name() != "headless":
		lens_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func hide_lens() -> void:
	hide()
	if is_instance_valid(lens_view):
		lens_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
