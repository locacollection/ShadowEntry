extends SceneTree
const Preview = preload("res://scripts/assets/swat_candidate_preview.gd")
const Browser = preload("res://scripts/assets/asset_browser.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	check(Preview.available(), "Exportable SWAT preview resources must exist")
	var browser := Browser.new()
	root.add_child(browser)
	check(not browser.entries.is_empty() and String(browser.entries[0]["id"]) == "licensed.swat_operator.preview", "SWAT preview first in library")
	check(browser.selected.get("category", "") == "swat_candidate", "New asset selected")
	var mount: Node3D = browser.current
	check(is_instance_valid(mount), "Actual Asset Library must attach the candidate")
	if is_instance_valid(mount):
		var bounds: AABB = mount.get_meta("reference_bounds")
		check(absf(bounds.size.y - 1.8) <= 0.015 and absf(bounds.position.y) <= 0.015, "Baked rest scale and ground")
		check(bool(mount.get_meta("compact_idle_ready", false)), "Candidate-specific compact idle must pass geometry checks")
		if bool(mount.get_meta("compact_idle_ready", false)):
			var metrics: Dictionary = mount.get_meta("compact_idle_metrics")
			check(float(metrics["width"]) >= 0.20 and float(metrics["width"]) <= 0.34, "Compact idle ankle separation")
			check(float(metrics["stagger"]) <= 0.17, "Compact idle fore-aft separation")
			var posed: AABB = metrics["bounds"]
			check(absf(posed.position.y) <= 0.09, "Compact idle grounded mesh")
		var player := Preview.player_of(mount)
		check(player != null and player.get_animation_list().size() == 5, "Five clips available on actual preview")
		for i in range(Preview.MODES.size()):
			browser.probe_pose.select(i)
			browser._probe_select_pose(i)
			check(player.current_animation == Preview.MODES[i], "Correct frozen clip")
			browser._replay()
			check(player.speed_scale == 1.0, "Playback enabled")
		browser._clear_preview()
		check(not is_instance_valid(browser.current), "Preview released on selection change")
	paused = false
	browser.free()
	print("SWAT_LIBRARY_TEST failures=", failures)
	quit(0 if failures == 0 else 1)
