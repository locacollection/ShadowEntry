extends RefCounted
# Mission-local selection and saved groups, keyed by stable actor IDs.
const MAX_MEMBERS := 4
const SLOT_COUNT := 3
var members: Array[StringName] = []
var slots: Dictionary = {}
var linked_speed := false

func toggle(member_id: StringName) -> bool:
	if members.has(member_id):
		members.erase(member_id)
	elif members.size() < MAX_MEMBERS:
		members.append(member_id)
	else:
		return false
	if members.size() < 2:
		linked_speed = false
	return true

func save_slot(slot: int) -> bool:
	if slot < 0 or slot >= SLOT_COUNT or members.size() < 2:
		return false
	slots[slot] = members.duplicate()
	return true

func recall_slot(slot: int, available: Array[StringName]) -> bool:
	if not slots.has(slot):
		return false
	var restored: Array[StringName] = []
	for member_id in slots[slot]:
		if available.has(member_id) and not restored.has(member_id):
			restored.append(member_id)
	if restored.size() < 2:
		return false
	members = restored
	linked_speed = false
	return true

func clear_selection() -> void:
	members.clear()
	linked_speed = false
