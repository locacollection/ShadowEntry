extends RefCounted
# Pure game-space circle clearance and wait-for cycle detection.
# Distances are in game world units, not real-world movement guidance.

static func allowed_distance(offset: Vector2, direction: Vector2, requested: float, radius: float) -> float:
	var along := offset.dot(direction)
	# Moving away (or tangentially out of an existing overlap) is allowed.
	if along <= 0.00001:
		return requested
	var lateral_sq := maxf(0.0, offset.length_squared() - along * along)
	var radius_sq := radius * radius
	if lateral_sq >= radius_sq:
		return requested
	return minf(requested, maxf(0.0, along - sqrt(radius_sq - lateral_sq)))


static func find_cycle(blockers: Dictionary) -> Array[StringName]:
	# Each stalled member has one immediate blocker. A chain ending at a
	# moving member or deliberate wait is not a deadlock.
	for start in blockers:
		var chain: Array[StringName] = []
		var current := StringName(start)
		while blockers.has(current):
			var previous := chain.find(current)
			if previous >= 0:
				return chain.slice(previous)
			chain.append(current)
			current = StringName(blockers[current])
	return []
