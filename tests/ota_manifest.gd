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
	# Graphics pack regression: 142,762,515-byte artifact was rejected by the old 100 MiB limit.
	checks.append(updater._artifact_size_allowed(142762515))
	checks.append(updater._artifact_size_allowed(256 * 1024 * 1024))
	checks.append(not updater._artifact_size_allowed(256 * 1024 * 1024 + 1))
	checks.append(not updater._artifact_size_allowed(0))
	checks.append(not updater._artifact_size_allowed(-1))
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
	# Restart gating: never interrupt a transfer or pending startup trial.
	checks.append(updater._restart_allowed())
	updater.busy = true
	checks.append(not updater._restart_allowed())
	updater.busy = false
	updater.trial = valid.duplicate()
	checks.append(not updater._restart_allowed())
	updater.trial.clear()
	updater.restart_requested = true
	checks.append(not updater._restart_allowed())
	updater.restart_requested = false
	checks.append(updater._restart_allowed())
	# Unsupported desktop/headless runtime must not exit the test process.
	updater._force_restart()
	checks.append(not updater.restart_requested and updater._restart_allowed())
	restarted.free()
	updater.free()
	var failures := checks.count(false)
	print("OTA manifest regression failures: %d" % failures)
	quit(1 if failures else 0)
