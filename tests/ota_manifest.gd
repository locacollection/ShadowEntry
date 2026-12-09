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
	# Isolated dummy value, never a real GitHub credential.
	var path := "user://shadow_entry_token_regression_%d.txt" % Time.get_ticks_usec()
	var dummy := "test-only-token"
	checks.append(updater._load_saved_token(path).is_empty())
	checks.append(updater._save_access_token("  " + dummy + "  ", path))
	var restarted = load("res://scripts/update/developer_updates.gd").new()
	checks.append(restarted._load_saved_token(path) == dummy)
	checks.append(restarted._save_access_token("replacement-test-token", path))
	checks.append(restarted._load_saved_token(path) == "replacement-test-token")
	checks.append(not restarted._save_access_token("", path))
	checks.append(restarted._load_saved_token(path) == "replacement-test-token")
	checks.append(restarted._forget_saved_token(path))
	checks.append(restarted._load_saved_token(path).is_empty())
	restarted.free()
	updater.free()
	var failures := checks.count(false)
	print("OTA manifest regression failures: %d" % failures)
	quit(1 if failures else 0)
