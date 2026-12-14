extends RefCounted
## In-memory attempt history, scoped to the current preview process.
## This is retry/replay management, not a recorded input playback system.
const Catalog=preload("res://game/maps/developer_mission_catalog.gd")
const Mission=preload("res://game/actors/mission_state.gd")
const MAX_HISTORY:=64
var selected_id: String=""
var attempt_id:=0
var _recorded:=false
var _history: Array[Dictionary]=[]
var _catalog: Catalog

func configure(catalog: Catalog) -> bool:
	if _catalog!=null or catalog==null or not catalog.contains(catalog.default_id):
		return false
	_catalog=catalog
	selected_id=catalog.default_id
	attempt_id=1
	return true

func record(mission: Mission,abandoned: bool=false) -> bool:
	if _catalog==null or mission==null or _recorded or attempt_id<=0 or mission.mission_id()!=selected_id:
		return false
	var status:=mission.status
	if abandoned:
		if status not in ["active","paused"]:
			return false
		status="abandoned"
	elif not mission.terminal():
		return false
	_history.append({"attempt":attempt_id,"mission_id":selected_id,"status":status,"elapsed_s":mission.elapsed_s,"completed":mission.completed,"total":mission.total(),"failure_reason":mission.failure_reason()})
	if _history.size()>MAX_HISTORY:
		_history.pop_front()
	_recorded=true
	return true

func begin(id: String,mission: Mission) -> bool:
	if _catalog==null or not _catalog.contains(id) or mission==null or mission.total()<=0 or mission.mission_id()!=selected_id:
		return false
	# Record at most once; a never-started planning attempt is not a result.
	if not _recorded:
		if mission.terminal():
			record(mission)
		elif mission.status in ["active","paused"]:
			record(mission,true)
	selected_id=id
	attempt_id+=1
	_recorded=false
	return true

func history() -> Array[Dictionary]:
	return _history.duplicate(true)

func best_seconds(id: String) -> float:
	var best:=-1.0
	for row in _history:
		if row["mission_id"]==id and row["status"]=="succeeded":
			var elapsed:=float(row["elapsed_s"])
			best=elapsed if best<0.0 else minf(best,elapsed)
	return best
