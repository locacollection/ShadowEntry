extends SceneTree

func _initialize() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://library.json"))
	if not parsed is Dictionary:
		push_error("Audio library missing")
		quit(1)
		return
	var valid: bool = true
	var count: int = 0
	for bus_name in parsed["buses"]:
		if bus_name == "Master":
			continue
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, parsed["buses"][bus_name]["parent"])
	for event in parsed["events"]:
		var data: Dictionary = parsed["events"][event]
		if AudioServer.get_bus_index(data["bus"]) < 0:
			valid = false
		for variant in data["variants"]:
			var stream = load("res://" + variant["file"])
			if not stream is AudioStreamOggVorbis:
				valid = false
				continue
			if absf(stream.get_length() - float(variant["duration_s"])) > 0.1:
				valid = false
			if data["spatial"]:
				var player := AudioStreamPlayer3D.new()
				player.bus = data["bus"]
				player.stream = stream
				player.free()
			else:
				var player := AudioStreamPlayer.new()
				player.bus = data["bus"]
				player.stream = stream
				player.free()
			count += 1
	print(JSON.stringify({"clips": count, "valid": valid, "audible_playback_tested": false}))
	quit(0 if valid and count == 12 else 1)
