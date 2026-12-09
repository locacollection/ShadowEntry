extends Node

@onready var ground_floor: Node2D = $World/GroundFloor
@onready var first_floor: Node2D = $World/FirstFloor
@onready var second_floor: Node2D = $World/SecondFloor
@onready var floor_selector: OptionButton = $UI/HUD/TopLeftPanel/Layout/FloorSelector
@onready var status_label: Label = $UI/HUD/TopLeftPanel/Layout/StatusLabel
@onready var pause_button: Button = $UI/HUD/TopLeftPanel/Layout/PauseButton
@onready var fixed_facing_button: Button = $UI/HUD/TopLeftPanel/Layout/FixedFacingButton
@onready var pointman: CharacterBody2D = $World/GroundFloor/Pointman

var selected_floor: int = 0


func _ready() -> void:
	get_tree().paused = false

	floor_selector.clear()
	floor_selector.add_item("Ground Floor")
	floor_selector.add_item("First Floor")
	floor_selector.add_item("Second Floor")
	floor_selector.select(0)

	floor_selector.item_selected.connect(_on_floor_selected)
	pause_button.pressed.connect(_on_pause_button_pressed)
	fixed_facing_button.pressed.connect(_on_fixed_facing_button_pressed)
	_update_fixed_facing_ui()

	_set_active_floor(0)
	_update_pause_ui()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_SPACE:
			_toggle_pause()


func _on_fixed_facing_button_pressed() -> void:
	if pointman == null:
		return
	var enabled: bool = not bool(pointman.get("fixed_facing_enabled"))
	pointman.call("set_fixed_facing", enabled)
	_update_fixed_facing_ui()


func _update_fixed_facing_ui() -> void:
	if pointman == null or fixed_facing_button == null:
		return
	var enabled: bool = bool(pointman.get("fixed_facing_enabled"))
	fixed_facing_button.text = "FIX FACING: ON" if enabled else "FIX FACING: OFF"


func _on_pause_button_pressed() -> void:
	_toggle_pause()


func _toggle_pause() -> void:
	get_tree().paused = not get_tree().paused
	_update_pause_ui()


func _on_floor_selected(index: int) -> void:
	_set_active_floor(index)


func _set_active_floor(index: int) -> void:
	selected_floor = clampi(index, 0, 2)
	ground_floor.visible = selected_floor == 0
	first_floor.visible = selected_floor == 1
	second_floor.visible = selected_floor == 2
	_update_status_label()


func _update_pause_ui() -> void:
	var is_paused: bool = get_tree().paused
	pause_button.text = "RESUME  [SPACE]" if is_paused else "PAUSE  [SPACE]"
	_update_status_label()


func _update_status_label() -> void:
	var floor_names: Array[String] = [
		"GROUND FLOOR",
		"FIRST FLOOR",
		"SECOND FLOOR"
	]
	var mode_text: String = "TACTICAL PAUSE" if get_tree().paused else "REAL-TIME MODE"
	status_label.text = mode_text + " | " + floor_names[selected_floor]
