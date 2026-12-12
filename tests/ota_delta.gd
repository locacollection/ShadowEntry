extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Expected Python-generated delta fixture directory")
		quit(1)
		return
	var root_path := args[0].path_join("")
	var base := root_path.path_join("base.pck")
	var target := root_path.path_join("target.pck")
	var patch := root_path.path_join("delta.bin")
	var output := root_path.path_join("reconstructed.pck")
	var invalid := root_path.path_join("invalid.bin")
	var api = load("res://scripts/update/ota_delta.gd")
	var target_hash := FileAccess.get_sha256(target)
	for path in [output, output + ".delta.tmp", invalid]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var checks: Array[bool] = []
	checks.append(api.reconstruct(base, patch, output, target_hash))
	checks.append(FileAccess.file_exists(output) and FileAccess.get_sha256(output) == target_hash)
	checks.append(not api.reconstruct(base, patch, output, target_hash))
	DirAccess.remove_absolute(output)
	checks.append(not api.reconstruct(target, patch, output, target_hash))
	checks.append(not api.reconstruct(base, patch, output, "0".repeat(64)))
	var bytes := FileAccess.get_file_as_bytes(patch)
	var file := FileAccess.open(invalid, FileAccess.WRITE)
	file.store_buffer(bytes.slice(0, bytes.size() - 1))
	file.close()
	checks.append(not api.reconstruct(base, invalid, output, target_hash))
	file = FileAccess.open(invalid, FileAccess.WRITE)
	bytes[80] = 99
	file.store_buffer(bytes)
	file.close()
	checks.append(not api.reconstruct(base, invalid, output, target_hash))
	checks.append(not FileAccess.file_exists(output) and not FileAccess.file_exists(output + ".delta.tmp"))
	checks.append(FileAccess.get_sha256(target) == target_hash)
	var failures := checks.count(false)
	print("Cross-language OTA delta regression failures: %d" % failures)
	quit(1 if failures else 0)
