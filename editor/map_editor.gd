extends Control
## Developer-only map authoring scene. Not linked from production mission navigation.
const Canvas = preload("res://editor/map_canvas.gd")
var canvas: Canvas
var status: Label
var inspector: TextEdit
var tools: OptionButton
var details: Label

func _ready() -> void:
	var outer := VBoxContainer.new()
	add_child(outer)
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 6)
	var header := Label.new()
	header.text = "SHADOW ENTRY | MAP AUTHORING"
	header.add_theme_font_size_override("font_size", 24)
	outer.add_child(header)
	var actions := HBoxContainer.new()
	outer.add_child(actions)
	canvas = Canvas.new()
	canvas.custom_minimum_size = Vector2(420, 280)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_button(actions, "New", _new)
	_button(actions, "Undo", _undo)
	_button(actions, "Redo", _redo)
	_button(actions, "Save draft", _save)
	_button(actions, "Load draft", _load)
	_button(actions, "Validate", _validate)
	var settings := HBoxContainer.new()
	outer.add_child(settings)
	tools = OptionButton.new()
	for mode in ["Select", "Room", "Wall", "Doorway", "Window", "Prop", "Spawn"]:
		tools.add_item(mode)
	settings.add_child(tools)
	tools.item_selected.connect(func(index: int): canvas.cancel_gesture(); canvas.tool = tools.get_item_text(index); _message("Tool: " + canvas.tool))
	var snap := CheckButton.new()
	snap.text = "0.1 m snap"
	snap.button_pressed = true
	settings.add_child(snap)
	snap.toggled.connect(func(value: bool): canvas.snap_enabled = value)
	_spin(settings, "Wall m", 0.02, 2.0, 0.20, func(value: float): canvas.thickness = value)
	_spin(settings, "Height m", 0.2, 10.0, 2.60, func(value: float): canvas.wall_height = value)
	_spin(settings, "Opening m", 0.05, 5.0, 0.90, func(value: float): canvas.opening_width = value)
	var asset := LineEdit.new()
	asset.placeholder_text = "Prop asset ID"
	asset.custom_minimum_size.x = 135
	settings.add_child(asset)
	asset.text_changed.connect(func(value: String): canvas.asset_id = value.strip_edges())
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(content)
	content.add_child(canvas)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 280
	content.add_child(right)
	details = Label.new()
	details.text = "Select an entity to edit its fields."
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(details)
	inspector = TextEdit.new()
	inspector.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspector.placeholder_text = "Selected entity JSON"
	inspector.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	right.add_child(inspector)
	var edit_actions := HBoxContainer.new()
	right.add_child(edit_actions)
	_button(edit_actions, "Apply fields", _apply)
	_button(edit_actions, "Delete", _delete)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(status)
	canvas.changed.connect(_message)
	canvas.selected_item.connect(_selection)
	_message("Draw room, wall or prop by dragging. Tap wall for an opening; tap room for a spawn. Authoring only.")

func _button(parent: Control, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 44
	parent.add_child(button)
	button.pressed.connect(action)

func _spin(parent: Control, caption: String, low: float, high: float, initial: float, action: Callable) -> void:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = low
	spin.max_value = high
	spin.step = 0.05
	spin.value = initial
	spin.custom_minimum_size.x = 90
	parent.add_child(spin)
	spin.value_changed.connect(action)

func _message(message: String) -> void:
	status.text = message
	canvas.queue_redraw()

func _selection(item: Dictionary) -> void:
	details.text = "Selected: " + String(item["id"]) if not item.is_empty() else "Select an entity to edit its fields."
	inspector.text = JSON.stringify(item, "\t") if not item.is_empty() else ""

func _new() -> void:
	var confirm := ConfirmationDialog.new()
	confirm.dialog_text = "Discard the current unsaved draft and start a new map?"
	add_child(confirm)
	confirm.confirmed.connect(func(): canvas.model.new_map(); canvas.clear_selection(); _message("New map."); confirm.queue_free())
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered()

func _undo() -> void:
	canvas.cancel_gesture()
	var ok: bool = canvas.model.undo()
	canvas.clear_selection()
	_message("Undo." if ok else "No edit to undo.")

func _redo() -> void:
	canvas.cancel_gesture()
	var ok: bool = canvas.model.redo()
	canvas.clear_selection()
	_message("Redo." if ok else "No edit to redo.")

func _save() -> void:
	_message("Saved private draft." if canvas.model.save() else canvas.model.error)

func _load() -> void:
	canvas.cancel_gesture()
	var ok: bool = canvas.model.load_saved()
	if ok:
		canvas.clear_selection()
	_message("Loaded private draft." if ok else canvas.model.error)

func _validate() -> void:
	var errors: Array[String] = canvas.model.validation_errors()
	_message("Map geometry valid. Art and mission approval still required." if errors.is_empty() else "\n".join(errors))

func _apply() -> void:
	var json := JSON.new()
	if canvas.selected_id.is_empty() or json.parse(inspector.text) != OK or not json.data is Dictionary:
		_message("Select an entity and enter valid JSON fields.")
		return
	var ok: bool = canvas.model.replace_item(canvas.selected_id, json.data)
	if ok:
		canvas.clear_selection()
	_message("Fields updated." if ok else canvas.model.error)

func _delete() -> void:
	if canvas.selected_id.is_empty():
		_message("Select an entity first.")
		return
	var ok: bool = canvas.model.remove_item(canvas.selected_id)
	if ok:
		canvas.clear_selection()
	_message("Entity deleted." if ok else canvas.model.error)
