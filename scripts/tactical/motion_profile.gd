extends RefCounted
# Original game movement profile. All geometry remains authored by the player.
const ActionSchema = preload("res://scripts/tactical/action_schema.gd")
const LOOKAHEAD := 120.0
const CORNER_START := 0.5235987756
const CORNER_END := 2.0943951024
const MIN_CORNER_FACTOR := 0.40
const EPS := 0.01

static func requires_stop(action: Dictionary) -> bool:
	var mode := str(action.get("mode", ""))
	return ActionSchema.is_gate(mode) or (mode == "look_direction" and float(action.get("duration", 0.0)) > 0.0)

static func approach_limit(position: Vector2, route: Array[Vector2], index: int, commands: Dictionary, maximum: float, braking: float) -> float:
	# Speed envelope, not a steering or routing system. Look ahead across
	# short samples, and constrain speed at bends and intentional stops.
	var limit := maximum
	var distance := 0.0
	var previous := position
	for i in range(index, route.size()):
		var point := route[i]
		var segment := point - previous
		var length := segment.length()
		distance += length
		if distance > LOOKAHEAD:
			break
		var action: Dictionary = commands.get(i, {})
		if requires_stop(action):
			limit = minf(limit, sqrt(2.0 * braking * distance))
			break
		if length > EPS and i + 1 < route.size():
			var outgoing := Vector2.ZERO
			for j in range(i + 1, route.size()):
				outgoing = route[j] - point
				if outgoing.length() > EPS:
					break
			if outgoing.length() > EPS:
				var bend := absf(segment.angle_to(outgoing))
				var factor := lerpf(1.0, MIN_CORNER_FACTOR, smoothstep(CORNER_START, CORNER_END, bend))
				var corner_speed := maximum * factor
				limit = minf(limit, sqrt(corner_speed * corner_speed + 2.0 * braking * distance))
		previous = point
	return limit
