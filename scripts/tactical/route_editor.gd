extends RefCounted
# Pure route composition; no input ownership or mutation of the original plan.
static func nearest_join(old: Array[Vector2], fork: Vector2, keep: int, target: Vector2, radius: float, min_forward: float = 16.0) -> Dictionary:
	var best := radius
	var result: Dictionary = {}
	var previous := fork
	var travelled := 0.0
	for i in range(keep, old.size()):
		var endpoint := old[i]
		var segment_length := previous.distance_to(endpoint)
		if segment_length < 0.001:
			continue
		var projected := Geometry2D.get_closest_point_to_segment(target, previous, endpoint)
		var along := previous.distance_to(projected)
		var distance := target.distance_to(projected)
		if travelled + along >= min_forward and distance <= best:
			best = distance
			var exact_node := projected.distance_to(endpoint) <= 0.1
			# If projection is the start of an existing downstream segment,
			# preserve the existing node (and its command), not just geometry.
			if i > keep and projected.distance_to(previous) <= 0.1:
				result = {"point": previous, "index": i - 1, "exact": true}
			else:
				result = {"point": endpoint if exact_node else projected, "index": i, "exact": exact_node}
		travelled += segment_length
		previous = endpoint
	return result


static func compose(old: Array[Vector2], actions: Dictionary, draft: Array[Vector2], keep: int, prefix_size: int, join: Dictionary) -> Dictionary:
	var points: Array[Vector2] = draft.duplicate()
	var commands: Dictionary = {}
	var red: Array[Vector2] = []
	var removed: Dictionary = {}
	if prefix_size <= 0 or prefix_size > draft.size():
		return {"points": points, "commands": commands, "red": red, "removed": removed}
	var cutoff := old.size() if join.is_empty() else int(join["index"])
	for key in actions:
		var idx := int(key)
		if idx < 0 or idx >= old.size():
			continue
		if idx < keep and idx < prefix_size:
			commands[idx] = actions[key].duplicate(true)
		elif idx < cutoff:
			removed[idx] = actions[key].duplicate(true)
	if keep < old.size():
		red.append(draft[prefix_size - 1])
		red.append_array(old.slice(keep, cutoff))
	if not join.is_empty():
		var point: Vector2 = join["point"]
		if points.back().distance_to(point) > 0.1:
			points.append(point)
		else:
			points[points.size() - 1] = point
		if not red.is_empty() and red.back().distance_to(point) > 0.1:
			red.append(point)
		var suffix_start := cutoff
		if join["exact"]:
			if actions.has(cutoff):
				commands[points.size() - 1] = actions[cutoff].duplicate(true)
			suffix_start += 1
		for idx in range(suffix_start, old.size()):
			var new_index := points.size()
			points.append(old[idx])
			if actions.has(idx):
				commands[new_index] = actions[idx].duplicate(true)
	return {"points": points, "commands": commands, "red": red, "removed": removed}
