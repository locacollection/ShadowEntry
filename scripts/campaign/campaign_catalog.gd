extends RefCounted
# Campaign metadata is separate from map geometry and execution.
const BuildingPlan = preload("res://scripts/world/building_plan.gd")
const FIRST_MISSION := "training_01"
const CAMPAIGN_ID := "shadow_entry_foundation"

static func missions() -> Array:
	return [
		{"id": FIRST_MISSION, "title": "Training Residence", "map_id": BuildingPlan.MAP_ID, "requires": [], "available": true, "objectives": []},
		{"id": "training_02", "title": "Urban Training Grounds", "map_id": "urban_training", "requires": [FIRST_MISSION], "available": false, "objectives": []},
		{"id": "chapter_01", "title": "First Response", "map_id": "residential_block", "requires": ["training_02"], "available": false, "objectives": []}
	]

static func mission_by_id(id: String) -> Dictionary:
	for mission in missions():
		if mission["id"] == id:
			return mission
	return {}

static func can_launch(id: String, completed: Array) -> bool:
	var mission := mission_by_id(id)
	if mission.is_empty() or not mission["available"]:
		return false
	for requirement in mission["requires"]:
		if not completed.has(requirement):
			return false
	return true

static func initial_context() -> Dictionary:
	return {"campaign_id": CAMPAIGN_ID, "mission": mission_by_id(FIRST_MISSION), "building": BuildingPlan.current_plan()}
