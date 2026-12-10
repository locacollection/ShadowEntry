extends RefCounted
# A mission-local plan is owned by one stable operator ID. The selected HUD
# is just an editor; switching selection does not change any actor's executor.
var operator_id: StringName
var floor_id: StringName = &"ground"
var points: Array[Vector2] = []
var commands: Dictionary = {}
var dirty := true
# Explicit reset is different from a stationary plan with an active action.
var cancel_active_on_resume := false
var inactive_line: Line2D
var inactive_overlay: Node2D


func capture(route: Array[Vector2], actions: Dictionary, needs_assignment: bool) -> void:
	points = route.duplicate()
	commands = actions.duplicate(true)
	dirty = needs_assignment
