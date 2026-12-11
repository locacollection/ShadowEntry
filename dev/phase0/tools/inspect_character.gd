extends SceneTree

func _initialize() -> void:
	var packed = load("res://character-fixture.glb")
	if not packed is PackedScene:
		push_error("Character scene import missing")
		quit(1)
		return
	var character = packed.instantiate()
	var skeletons = character.find_children("*", "Skeleton3D", true, false)
	var players = character.find_children("*", "AnimationPlayer", true, false)
	var names: Array[String] = []
	for player in players:
		for clip in player.get_animation_list():
			names.append(str(clip))
	var valid = skeletons.size() == 1
	if valid:
		valid = skeletons[0].get_bone_count() >= 14
	for expected in ["idle", "walk_forward", "walk_backward", "strafe_left", "strafe_right"]:
		if not names.has(expected):
			valid = false
	print(JSON.stringify({"skeleton_count": skeletons.size(), "animations": names, "valid": valid}))
	character.free()
	quit(0 if valid else 1)
