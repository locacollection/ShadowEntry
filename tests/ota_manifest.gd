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
	# Release discovery accepts only the private development convention, uploaded
	# assets with a digest and a matching successful main workflow attempt.
	var sha := "a".repeat(40)
	var release := {"draft": false, "prerelease": true, "tag_name": "dev-v1-12-42-1-" + sha, "target_commitish": sha, "assets": [{"name": "ShadowEntry-OTA-v1.zip", "state": "uploaded", "id": 23, "size": 142762515, "digest": "sha256:" + "b".repeat(64)}]}
	var candidate: Dictionary = updater._release_candidate(release)
	checks.append(not candidate.is_empty() and candidate.get("run") == 12 and candidate.get("workflow_id") == 42 and candidate.get("id") == 23)
	var run := {"name": "Godot CI", "conclusion": "success", "head_branch": "main", "head_sha": sha, "run_number": 12, "id": 42, "run_attempt": 1}
	checks.append(updater._verified_release_run(candidate, run))
	for bad in [{"conclusion": "failure"}, {"head_branch": "test"}, {"head_sha": "c".repeat(40)}, {"run_attempt": 2}, {"id": 43}, {"run_number": 13}]:
		var modified := run.duplicate()
		modified.merge(bad, true)
		checks.append(not updater._verified_release_run(candidate, modified))
	for bad in [{"draft": true}, {"prerelease": false}, {"target_commitish": "main"}, {"tag_name": "dev-v1-invalid"}, {"assets": []}]:
		var modified := release.duplicate()
		modified.merge(bad, true)
		checks.append(updater._release_candidate(modified).is_empty())
	var bad_digest := release.duplicate(true)
	bad_digest["assets"][0]["digest"] = ""
	checks.append(updater._release_candidate(bad_digest).is_empty())
	# Delta assets are tied to a precise base run, base hash and target
	# digest. A release's full ZIP remains mandatory and authoritative.
	var delta_name := "ShadowEntry-delta-v1-a1-e4.7.2-10-" + "b".repeat(64) + "-" + "c".repeat(64) + ".bin"
	var delta_asset := {"name": delta_name, "state": "uploaded", "size": 100, "id": 24, "digest": "sha256:" + "d".repeat(64)}
	var delta: Dictionary = updater._parse_delta_asset(delta_asset, 12, 1000)
	checks.append(not delta.is_empty() and delta.get("base_run") == 10 and delta.get("base_sha256") == "b".repeat(64) and delta.get("sha256") == "c".repeat(64))
	for bad in [{"name": delta_name.replace("-a1-", "-a2-")}, {"name": delta_name.replace("e4.7.2", "e4.7.3")}, {"name": delta_name.replace("-10-", "-12-")}, {"name": delta_name.replace("b".repeat(64), "xyz")}, {"size": 1000}, {"size": 0}, {"id": 0}, {"digest": ""}, {"state": "new"}]:
		var modified := delta_asset.duplicate()
		modified.merge(bad, true)
		checks.append(updater._parse_delta_asset(modified, 12, 1000).is_empty())
	var release_with_delta := release.duplicate(true)
	release_with_delta["assets"].append(delta_asset)
	var delta_candidate: Dictionary = updater._release_candidate(release_with_delta)
	checks.append(delta_candidate.get("assets", []).size() == 2 and delta_candidate.get("id") == 23)
	checks.append(updater._choose_delta({"run": 12, "size": 1000, "assets": []}).is_empty())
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
