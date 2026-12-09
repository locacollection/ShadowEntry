extends RefCounted
# Data-only command definitions shared by planner, executor and HUD.
const CODES := "ABCDEFGH"
const MODES := ["look_direction", "fixed_direction", "look_at_point", "follow_movement", "wait_code", "wait_sync"]

static func is_gate(mode: String) -> bool:
	return mode == "wait_code" or mode == "wait_sync" or mode == "group_sync"

static func make_action(mode: String, value: Vector2, duration: float) -> Dictionary:
	if mode not in MODES or not value.is_finite() or not is_finite(duration):
		return {}
	if is_gate(mode):
		if value.x < 0.0 or value.x >= 8.0 or value.x != floorf(value.x):
			return {}
		return {"mode": mode, "value": Vector2(value.x, 0), "duration": 0.0}
	if mode in ["look_direction", "fixed_direction"]:
		if value.length_squared() < 0.000001:
			return {}
		value = value.normalized()
	return {"mode": mode, "value": value, "duration": clampf(duration, 0.0, 5.0)}

static func can_append(existing: Dictionary) -> bool:
	if existing.is_empty():
		return false
	var tail: Dictionary = existing
	var queued: Array = existing.get("queued", [])
	if not queued.is_empty():
		tail = queued.back()
	var mode := str(tail.get("mode", ""))
	return queued.size() < 7 and (is_gate(mode) or (mode == "look_direction" and float(tail.get("duration", 0.0)) > 0.0))

static func contains_gate(action: Dictionary, code: int) -> bool:
	if is_gate(str(action.get("mode", ""))) and int(action.get("value", Vector2(-1, 0)).x) == code:
		return true
	for next in action.get("queued", []):
		if next is Dictionary and contains_gate(next, code):
			return true
	return false
