extends RefCounted
# Original action registry: shared definitions for planner, executor and HUD.
const CODES := "ABCDEFGH"
const MAX_ACTIONS := 8
const MAX_DURATION := 5.0
const MODES := ["look_direction", "fixed_direction", "look_at_point", "follow_movement", "wait_code", "wait_sync"]
const DEFINITIONS := {
	"look_direction": {"label": "LOOK DIRECTION", "marker": "LOOK", "value_kind": "direction", "timed": true, "color": Color(0.99, 0.83, 0.46)},
	"fixed_direction": {"label": "FIXED FACING", "marker": "FIXED", "value_kind": "direction", "color": Color(0.47, 0.90, 0.80)},
	"look_at_point": {"label": "SLICE THE PIE", "marker": "PIE", "value_kind": "point", "color": Color(0.83, 0.74, 1.0)},
	"follow_movement": {"label": "FOLLOW MOVE", "marker": "FOLLOW", "value_kind": "none", "color": Color(0.36, 0.86, 0.68)},
	"wait_code": {"label": "WAIT", "marker": "WAIT", "value_kind": "gate", "color": Color(0.65, 0.83, 1.0)},
	"wait_sync": {"label": "SYNC", "marker": "SYNC", "value_kind": "gate", "auto": true, "color": Color(0.65, 0.83, 1.0)},
	"group_sync": {"label": "GROUP JOIN • AUTO WAIT", "marker": "GROUP JOIN", "value_kind": "gate", "auto": true, "structural": true, "color": Color(0.65, 0.83, 1.0)}
}


static func definition(mode: String) -> Dictionary:
	var item: Dictionary = DEFINITIONS.get(mode, {})
	return item.duplicate(true)


static func is_gate(mode: String) -> bool:
	return DEFINITIONS.get(mode, {}).get("value_kind", "") == "gate"


static func is_structural(mode: String) -> bool:
	return bool(DEFINITIONS.get(mode, {}).get("structural", false))


static func is_automatic(mode: String) -> bool:
	return bool(DEFINITIONS.get(mode, {}).get("auto", false))


static func make_action(mode: String, value: Vector2, duration: float) -> Dictionary:
	if mode not in MODES or not value.is_finite() or not is_finite(duration):
		return {}
	var kind := str(DEFINITIONS[mode]["value_kind"])
	if kind == "gate":
		if value.x < 0.0 or value.x >= CODES.length() or value.x != floorf(value.x):
			return {}
		return {"mode": mode, "value": Vector2(value.x, 0), "duration": 0.0}
	if kind == "direction":
		if value.length_squared() < 0.000001:
			return {}
		value = value.normalized()
	return {"mode": mode, "value": value, "duration": clampf(duration, 0.0, MAX_DURATION)}


static func can_append(existing: Dictionary) -> bool:
	if existing.is_empty():
		return false
	var tail: Dictionary = existing
	var queued: Array = existing.get("queued", [])
	if not queued.is_empty():
		tail = queued.back()
	var mode := str(tail.get("mode", ""))
	return queued.size() < MAX_ACTIONS - 1 and (is_gate(mode) or (mode == "look_direction" and float(tail.get("duration", 0.0)) > 0.0))


static func contains_gate(action: Dictionary, code: int) -> bool:
	if is_gate(str(action.get("mode", ""))) and int(action.get("value", Vector2(-1, 0)).x) == code:
		return true
	for next in action.get("queued", []):
		if next is Dictionary and contains_gate(next, code):
			return true
	return false


static func label_for(mode: String) -> String:
	return str(DEFINITIONS.get(mode, {}).get("label", "UNKNOWN ACTION"))


static func describe(action: Dictionary, compact: bool = false, default_duration: float = 0.0) -> String:
	if action.is_empty():
		return "NO ACTION"
	var mode := str(action.get("mode", ""))
	var item: Dictionary = DEFINITIONS.get(mode, {})
	if mode == "look_direction":
		var seconds := float(action.get("duration", default_duration))
		return "LOOK • MOVE" if seconds <= 0.0 else "HOLD %.2fs" % seconds
	if is_gate(mode) and not is_structural(mode):
		var code: int = int(action.get("code", int(action.get("value", Vector2.ZERO).x)))
		return label_for(mode) + " " + CODES.substr(clampi(code, 0, CODES.length() - 1), 1)
	return str(item.get("marker" if compact else "label", "UNKNOWN ACTION"))


static func marker_color(mode: String) -> Color:
	return DEFINITIONS.get(mode, {}).get("color", Color(0.99, 0.83, 0.46))


static func marker_target(mode: String, origin: Vector2, value: Vector2) -> Vector2:
	match str(DEFINITIONS.get(mode, {}).get("value_kind", "")):
		"point":
			return value
		"direction":
			return origin + value.normalized() * 70.0
	return origin
