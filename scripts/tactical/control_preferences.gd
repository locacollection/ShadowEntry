extends RefCounted
const FILE_PATH := "user://control_preferences.cfg"
var magnifier_enabled := true
var left_handed := false
var touch_tolerance := 1.0
var quick_zoom := 2.0


func load_saved() -> void:
	var file := ConfigFile.new()
	if file.load(FILE_PATH) != OK:
		return
	magnifier_enabled = bool(file.get_value("controls", "magnifier", true))
	left_handed = bool(file.get_value("controls", "left_handed", false))
	touch_tolerance = clampf(float(file.get_value("controls", "touch_tolerance", 1.0)), 0.8, 1.25)
	quick_zoom = clampf(float(file.get_value("controls", "quick_zoom", 2.0)), 1.6, 2.5)


func save() -> Error:
	var file := ConfigFile.new()
	file.set_value("controls", "magnifier", magnifier_enabled)
	file.set_value("controls", "left_handed", left_handed)
	file.set_value("controls", "touch_tolerance", touch_tolerance)
	file.set_value("controls", "quick_zoom", quick_zoom)
	return file.save(FILE_PATH)
