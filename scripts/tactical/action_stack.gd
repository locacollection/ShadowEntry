extends RefCounted
const Schema = preload("res://scripts/tactical/action_schema.gd")

# Pure transformations. Return detached dictionaries; no route or executor mutation.
static func queue_of(action: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in action.get("queued", []):
		if item is Dictionary:
			result.append(item.duplicate(true))
	return result


static func group_join(code: int, existing: Dictionary = {}) -> Dictionary:
	var command := {"mode": "group_sync", "value": Vector2(code, 0), "duration": 0.0}
	if existing.is_empty():
		return command
	# Never create a nested structural wait at the same anchor.
	if Schema.is_structural(str(existing.get("mode", ""))):
		command["queued"] = queue_of(existing)
		return command
	var first := existing.duplicate(true)
	first.erase("queued")
	var queue: Array[Dictionary] = [first]
	queue.append_array(queue_of(existing))
	command["queued"] = queue
	return command


static func replace_personal(existing: Dictionary, action: Dictionary) -> Dictionary:
	if Schema.is_structural(str(existing.get("mode", ""))):
		return group_join(int(existing["value"].x), action)
	return action.duplicate(true)


static func append_action(existing: Dictionary, action: Dictionary) -> Dictionary:
	if action.is_empty() or not Schema.can_append(existing):
		return {}
	var result := existing.duplicate(true)
	var queue := queue_of(existing)
	queue.append(action.duplicate(true))
	result["queued"] = queue
	return result


static func can_remove_personal(existing: Dictionary) -> bool:
	return not existing.is_empty() and (not Schema.is_structural(str(existing.get("mode", ""))) or not queue_of(existing).is_empty())


static func remove_personal(existing: Dictionary) -> Dictionary:
	if Schema.is_structural(str(existing.get("mode", ""))):
		return group_join(int(existing["value"].x))
	return {}


static func detach_group(existing: Dictionary) -> Dictionary:
	if not Schema.is_structural(str(existing.get("mode", ""))):
		return existing.duplicate(true)
	var queue := queue_of(existing)
	if queue.is_empty():
		return {}
	var first: Dictionary = queue.pop_front()
	if not queue.is_empty():
		first["queued"] = queue
	return first
