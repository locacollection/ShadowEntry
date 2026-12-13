extends Control
## Fresh app shell. No debug map or unapproved assets are exposed.
const MissionCatalog = preload("res://app/mission_catalog.gd")
const MapDocument = preload("res://game/maps/map_document.gd")
@onready var status: Label = %Status
@onready var mission_list: ItemList = %Missions
@onready var open_button: Button = %OpenMission
var catalog: Array = []

func _ready() -> void:
	open_button.disabled = true
	open_button.pressed.connect(_open_selected)
	mission_list.item_selected.connect(func(_index: int): open_button.disabled = false)
	var result := MissionCatalog.load_catalog()
	if not bool(result["ok"]):
		status.text = String(result["error"])
		return
	catalog = result["missions"]
	for mission in catalog:
		mission_list.add_item(String(mission["title"]))
	status.text = "No approved missions installed." if catalog.is_empty() else "Select a mission."

func _open_selected() -> void:
	var selected := mission_list.get_selected_items()
	if selected.size() != 1 or selected[0] >= catalog.size():
		return
	var mission: Dictionary = catalog[selected[0]]
	var result := MapDocument.load_document(String(mission["map"]))
	if not bool(result["ok"]) or String(result["document"].get("id", "")) != String(mission["id"]):
		status.text = "Mission data failed validation."
		return
	open_button.disabled = true
	var error := get_tree().change_scene_to_file(String(mission["scene"]))
	if error != OK:
		status.text = "Unable to open mission."
		open_button.disabled = false
