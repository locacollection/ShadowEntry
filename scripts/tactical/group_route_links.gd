extends RefCounted
const ActionStack = preload("res://scripts/tactical/action_stack.gd")
# Pending join topology. Geometry remains operator-owned for this migration.
# A matching private ID is necessary but not sufficient for a valid join.
const EPSILON := 0.1

static func _canonical_suffix(points: Array, start: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for i in range(start, points.size()):
		var p: Vector2 = points[i]
		if not result.is_empty() and result.back().distance_to(p) <= EPSILON:
			continue
		while result.size() >= 2:
			var a: Vector2 = result[result.size() - 2]
			var b: Vector2 = result.back()
			if a.distance_to(p) <= EPSILON or Geometry2D.get_closest_point_to_segment(b, a, p).distance_to(b) > EPSILON:
				break
			result.pop_back()
		result.append(p)
	return result


static func same_polyline(left_points: Array, right_points: Array) -> bool:
	var left := _canonical_suffix(left_points, 0)
	var right := _canonical_suffix(right_points, 0)
	if left.size() != right.size() or left.is_empty():
		return false
	for i in range(left.size()):
		if left[i].distance_to(right[i]) > EPSILON:
			return false
	return true


static func _same_geometry(a: Dictionary, b: Dictionary) -> bool:
	if a["floor_id"] != b["floor_id"]:
		return false
	var left: Array = a["suffix"]
	var right: Array = b["suffix"]
	if left.size() != right.size() or left.is_empty():
		return false
	for i in range(left.size()):
		if left[i].distance_to(right[i]) > EPSILON:
			return false
	return true


static func _remove_group_command(commands: Dictionary, index: int) -> void:
	var remaining := ActionStack.detach_group(commands[index])
	if remaining.is_empty():
		commands.erase(index)
	else:
		commands[index] = remaining


# Input is a snapshot: no mutation of plans until the caller commits all edits.
# Virtual entries represent already-consumed waits with verified geometry.
# They participate in validation but never remove a real command at index -1.
static func reconcile(plans: Dictionary, protected_ids: Array[int] = [], waiting_entries: Dictionary = {}) -> Dictionary:
	var by_code: Dictionary = {}
	var updates: Dictionary = {}
	var valid: Dictionary = {}
	for member_id in plans:
		var plan: Dictionary = plans[member_id]
		var points: Array = plan["points"]
		var commands: Dictionary = plan["commands"]
		for key in commands:
			var action: Dictionary = commands[key]
			if action.get("mode", "") != "group_sync":
				continue
			var code := int(action["value"].x)
			var index := int(key)
			if not by_code.has(code):
				by_code[code] = []
			var suffix: Array[Vector2] = []
			if index >= 0 and index < points.size():
				suffix = _canonical_suffix(points, index)
			by_code[code].append({"member": member_id, "index": index, "floor_id": plan["floor_id"], "suffix": suffix})
	for code in waiting_entries:
		if not by_code.has(code):
			by_code[code] = []
		by_code[code].append_array(waiting_entries[code])
	for code in by_code:
		var entries: Array = by_code[code]
		if protected_ids.has(int(code)):
			continue
		var best: Array = []
		for candidate in entries:
			if candidate["suffix"].is_empty():
				continue
			var matching: Array = []
			var seen: Dictionary = {}
			for other in entries:
				if not seen.has(other["member"]) and _same_geometry(candidate, other):
					matching.append(other)
					seen[other["member"]] = true
			if matching.size() > best.size():
				best = matching
		if best.size() >= 2:
			valid[code] = best
		for entry in entries:
			if best.size() >= 2 and best.has(entry):
				continue
			if int(entry["index"]) < 0:
				continue
			var member_id: StringName = entry["member"]
			if not updates.has(member_id):
				updates[member_id] = plans[member_id]["commands"].duplicate(true)
			_remove_group_command(updates[member_id], int(entry["index"]))
	return {"updates": updates, "links": valid}
