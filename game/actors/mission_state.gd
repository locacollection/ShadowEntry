extends RefCounted
## Ordered objective state machine. Simulation time only; no wall clock,
## rendering dependencies, real-world activity or implicit objective progress.
const Document=preload("res://game/maps/mission_objectives_document.gd")
var status: String="planning"
var elapsed_s: float=0.0
var completed: int=0
var _definition: Dictionary={}

func configure(map: Dictionary,document: Variant,population: Variant=null) -> bool:
	if not _definition.is_empty():
		return false
	var resolved:=Document.resolve(map,document,population)
	if resolved.is_empty():
		return false
	_definition=resolved
	return true

func mission_id() -> String:
	return String(_definition.get("id",""))

func terminal() -> bool:
	return status in ["succeeded","failed"]

func start() -> bool:
	if _definition.is_empty() or terminal():
		return false
	status="active"
	return true

func pause() -> void:
	if status=="active":
		status="paused"

func current_goal() -> Dictionary:
	if _definition.is_empty() or completed>=_definition["objectives"].size():
		return {}
	return _definition["objectives"][completed].duplicate(true)

func total() -> int:
	return _definition["objectives"].size() if not _definition.is_empty() else 0

func failure_reason() -> String:
	return "time_limit" if status=="failed" else ""

func remaining_s() -> float:
	return maxf(0.0,float(_definition.get("time_limit",0.0))-elapsed_s)

func tick(delta: float,positions: Dictionary,door_states: Dictionary,entity_states: Dictionary={}) -> void:
	if status!="active" or not is_finite(delta) or delta<=0.0 or delta>1.0:
		return
	elapsed_s=minf(float(_definition["time_limit"]),elapsed_s+delta)
	# Deadline wins at the exact limit; no objective can complete afterward.
	if remaining_s()<=0.0:
		status="failed"
		return
	var goal:=current_goal()
	var achieved:=false
	match goal.get("type"):
		"reach":
			var point: Variant=positions.get(goal["actor_id"])
			if point is Vector2 and point.is_finite():
				achieved=point.distance_to(goal["point"])<=float(goal["radius"])
		"door_state":
			achieved=door_states.get(goal["door_id"])==goal["state"]
		"civilian_check_in":
			var state: Variant=entity_states.get(goal["entity_id"])
			achieved=state is Dictionary and state.get("checked_in") is bool and state["checked_in"]
		"civilian_arrival":
			var arrival_state: Variant=entity_states.get(goal["entity_id"])
			achieved=arrival_state is Dictionary and arrival_state.get("behavior")=="once" and arrival_state.get("arrived") is bool and arrival_state["arrived"]
	if achieved:
		completed+=1
		if completed==total():
			status="succeeded"

func snapshot() -> Dictionary:
	return {"status":status,"elapsed_s":elapsed_s,"completed":completed,"total":total(),"goal":current_goal()}
