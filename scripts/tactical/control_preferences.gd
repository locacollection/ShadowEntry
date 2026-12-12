extends RefCounted
const FILE_PATH := "user://control_preferences.cfg"
var left_handed := false
var touch_tolerance := 1.0
var quick_zoom := 2.0
var detailed_characters := true
var primary_3d := true


func load_saved() -> void:
	var file := ConfigFile.new()
	if file.load(FILE_PATH) != OK:
		return
	left_handed = bool(file.get_value("controls", "left_handed", false))
	touch_tolerance = clampf(float(file.get_value("controls", "touch_tolerance", 1.0)), 0.8, 1.25)
	quick_zoom = clampf(float(file.get_value("controls", "quick_zoom", 2.0)), 1.6, 2.5)
	detailed_characters = bool(file.get_value("graphics", "detailed_characters", true))
	primary_3d = bool(file.get_value("graphics", "primary_3d", true))


func save() -> Error:
	var file := ConfigFile.new()
	file.set_value("controls", "left_handed", left_handed)
	file.set_value("controls", "touch_tolerance", touch_tolerance)
	file.set_value("controls", "quick_zoom", quick_zoom)
	file.set_value("graphics", "detailed_characters", detailed_characters)
	file.set_value("graphics", "primary_3d", primary_3d)
	return file.save(FILE_PATH)
