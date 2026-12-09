extends SceneTree

func _initialize() -> void:
	var updater = load("res://scripts/update/developer_updates.gd").new()
	var valid := {"abi": 1, "engine": "4.7.2", "run": 11, "commit": "a".repeat(40), "sha256": "b".repeat(64)}
	var checks: Array[bool] = [
		updater._valid_meta(valid, 10),
		not updater._valid_meta(valid, 11),
		not updater._valid_meta({"abi": 2, "engine": "4.7.2", "run": 12}, 10),
		not updater._valid_meta({"abi": 1, "engine": "4.7.2", "run": 12, "commit": "../", "sha256": "b".repeat(64)}, 10),
		not updater._valid_pack(valid, 10)
	]
	updater.free()
	var failures := checks.count(false)
	print("OTA manifest regression failures: %d" % failures)
	quit(1 if failures else 0)
