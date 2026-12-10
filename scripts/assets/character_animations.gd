extends RefCounted
# Reusable in-place animation previews for the asset-library joint hierarchy.
# This is visual playback only; no root motion, pathing, or actor behaviour.
const CLIPS := {
	"idle": {"duration": 2.8, "loop": true},
	"walk": {"duration": 0.95, "loop": true},
	"jog": {"duration": 0.66, "loop": true},
	"look_around": {"duration": 3.2, "loop": true},
	"wave": {"duration": 1.6, "loop": false},
	"sit": {"duration": 1.1, "loop": false}
}
static func ids() -> Array:
	return CLIPS.keys()

static func specification(id: String) -> Dictionary:
	return CLIPS.get(id, {}).duplicate(true)

static func _track(animation: Animation, path: String, keys: Array) -> void:
	var track := animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(track, NodePath(path))
	animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
	for pair in keys:
		animation.track_insert_key(track, pair[0], pair[1])

static func _rotation(animation: Animation, path: String, values: Array) -> void:
	var keys: Array = []
	for i in range(values.size()):
		keys.append([animation.length * float(i) / float(values.size() - 1), values[i]])
	_track(animation, path + ":rotation", keys)

static func build_clip(id: String) -> Animation:
	var spec := specification(id)
	if spec.is_empty():
		return null
	var clip := Animation.new()
	clip.resource_name = id
	clip.length = float(spec["duration"])
	clip.loop_mode = Animation.LOOP_LINEAR if spec["loop"] else Animation.LOOP_NONE
	var zero := Vector3.ZERO
	var torso := "Body/TorsoPivot"
	var left := torso + "/ShoulderL"
	var right := torso + "/ShoulderR"
	# Complete tracks reset joints when the browser switches clips.
	var rotations := {
		torso: [zero, zero],
		left: [zero, zero],
		right: [zero, zero],
		left + "/Elbow": [zero, zero],
		right + "/Elbow": [zero, zero],
		"Body/HipL": [zero, zero],
		"Body/HipR": [zero, zero],
		"Body/HipL/Knee": [zero, zero],
		"Body/HipR/Knee": [zero, zero]
	}
	var torso_positions := [Vector3(0, 0.92, 0), Vector3(0, 0.92, 0)]
	match id:
		"idle":
			torso_positions = [Vector3(0, 0.92, 0), Vector3(0, 0.928, 0), Vector3(0, 0.92, 0)]
		"walk", "jog":
			var stride := 0.46 if id == "walk" else 0.78
			var swing := 0.35 if id == "walk" else 0.58
			for side in [-1, 1]:
				var suffix := "L" if side < 0 else "R"
				var sign_value := float(side)
				rotations["Body/Hip" + suffix] = [Vector3(0,0,stride*sign_value), zero, Vector3(0,0,-stride*sign_value), zero, Vector3(0,0,stride*sign_value)]
				rotations["Body/Hip" + suffix + "/Knee"] = [zero, Vector3(0,0,-0.45 if side < 0 else 0.0), zero, Vector3(0,0,-0.45 if side > 0 else 0.0), zero]
				rotations[torso + "/Shoulder" + suffix] = [Vector3(0,0,-swing*sign_value), zero, Vector3(0,0,swing*sign_value), zero, Vector3(0,0,-swing*sign_value)]
			var bob := 0.018 if id == "walk" else 0.035
			torso_positions = [Vector3(0,0.92,0), Vector3(0,0.92+bob,0), Vector3(0,0.92,0), Vector3(0,0.92+bob,0), Vector3(0,0.92,0)]
		"look_around":
			rotations[torso] = [zero, Vector3(0,0.28,0), zero, Vector3(0,-0.28,0), zero]
		"wave":
			rotations[right] = [zero, Vector3(1.65,0,0.2), Vector3(1.65,0,-0.15), Vector3(1.65,0,0.2), zero]
			rotations[right + "/Elbow"] = [zero, Vector3(0,0,0.65), Vector3(0,0,0.35), Vector3(0,0,0.65), zero]
		"sit":
			rotations["Body/HipL"] = [zero, Vector3(0,0,PI*0.5)]
			rotations["Body/HipR"] = [zero, Vector3(0,0,PI*0.5)]
			rotations["Body/HipL/Knee"] = [zero, Vector3(0,0,-PI*0.5)]
			rotations["Body/HipR/Knee"] = [zero, Vector3(0,0,-PI*0.5)]
	# Lower the pelvis and both hip pivots for the seated pose, keeping
	# the legs and torso attached. These are local model-space tracks.
	for suffix in ["L", "R"]:
		var z := -0.105 if suffix == "L" else 0.105
		var hip_y := 0.465 if id == "sit" else 0.89
		_track(clip, "Body/Hip" + suffix + ":position", [[0.0, Vector3(0,0.89,z)], [clip.length, Vector3(0,hip_y,z)]])
	if id == "sit":
		torso_positions = [Vector3(0,0.92,0), Vector3(0,0.495,0)]
	for path in rotations:
		_rotation(clip, path, rotations[path])
	var positions: Array = []
	for i in range(torso_positions.size()):
		positions.append([clip.length * float(i) / float(torso_positions.size()-1), torso_positions[i]])
	_track(clip, torso + ":position", positions)
	return clip

static func attach_to(model: Node3D) -> AnimationPlayer:
	if model == null or not model.has_node("Body/TorsoPivot"):
		return null
	var existing := model.get_node_or_null("PreviewAnimations") as AnimationPlayer
	if existing != null:
		return existing
	var player := AnimationPlayer.new()
	player.name = "PreviewAnimations"
	player.root_node = NodePath("..")
	var library := AnimationLibrary.new()
	for id in CLIPS:
		library.add_animation(id, build_clip(id))
	player.add_animation_library(&"", library)
	model.add_child(player)
	return player
