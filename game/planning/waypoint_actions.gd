extends RefCounted
## Sequential, per-operator waypoint action execution in simulation time.
const MAX_ACTIONS:=16
const MAX_WAIT:=30.0
var node_id:=-1
var index:=0
var elapsed:=0.0
var waiting_signal:=false
var stance_requested:=false
var door_requested:=false
var door_detail:=""
var error:=""
var _actions: Array=[]

static func valid(action: Variant) -> bool:
	if not action is Dictionary:
		return false
	match action.get("type"):
		"wait":
			var seconds: Variant=action.get("seconds")
			return (seconds is float or seconds is int) and is_finite(float(seconds)) and float(seconds)>=0.1 and float(seconds)<=MAX_WAIT
		"fixed":
			var angle: Variant=action.get("angle")
			return (angle is float or angle is int) and is_finite(float(angle))
		"look":
			var point: Variant=action.get("point")
			return point is Vector2 and point.is_finite()
		"pie":
			var start: Variant=action.get("start")
			var end: Variant=action.get("end")
			var seconds: Variant=action.get("seconds")
			return (start is float or start is int) and (end is float or end is int) and (seconds is float or seconds is int) and is_finite(float(start)) and is_finite(float(end)) and is_finite(float(seconds)) and absf(angle_difference(float(start),float(end)))>=0.05 and float(seconds)>=0.2 and float(seconds)<=MAX_WAIT
		"stance":
			return action.get("value") in ["stand","crouch"]
		"door":
			var id: Variant=action.get("door_id")
			return id is String and not id.is_empty() and id.length()<=64 and action.get("target") in ["open","closed"]
		"check_in":
			var id: Variant=action.get("entity_id")
			return id is String and not id.is_empty() and id.length()<=64
		"release","go":
			return true
	return false

static func valid_list(actions: Array) -> bool:
	if actions.size()>MAX_ACTIONS:
		return false
	for action in actions:
		if not valid(action):
			return false
	return true

func label(action: Dictionary) -> String:
	match action.get("type"):
		"wait": return "Wait %.1fs"%float(action["seconds"])
		"fixed": return "Fixed facing"
		"look": return "Look at point"
		"pie": return "Slice the Pie %.1fs"%float(action["seconds"])
		"stance": return "Crouch" if action.get("value")=="crouch" else "Stand"
		"door": return ("Open " if action.get("target")=="open" else "Close ")+String(action.get("door_id",""))
		"check_in": return "Check in "+String(action.get("entity_id",""))
		"release": return "Release facing"
		"go": return "Wait for go code"
	return "Invalid action"

func progress() -> String:
	if not error.is_empty():
		return error
	if node_id<0 or index>=_actions.size():
		return ""
	var action: Dictionary=_actions[index]
	var detail:=label(action)
	if action["type"] in ["wait","pie"]:
		detail+=" (%.1fs left)"%maxf(0.0,float(action["seconds"])-elapsed)
	if action["type"]=="door" and not door_detail.is_empty():
		detail+=" | "+door_detail
	return "%d/%d %s"%[index+1,_actions.size(),detail]

func pending_check_in() -> bool:
	return node_id>=0 and index<_actions.size() and _actions[index].get("type")=="check_in"

func pending_door() -> bool:
	return node_id>=0 and index<_actions.size() and _actions[index].get("type")=="door"

func _reset() -> void:
	node_id=-1
	index=0
	elapsed=0.0
	waiting_signal=false
	stance_requested=false
	door_requested=false
	door_detail=""
	_actions=[]
	error=""

## Return true while a waypoint is pending. Never consume movement time here.
## Go is a one-tick pulse, accepted only by an already waiting gate.
func tick(follower,delta: float,playing: bool,go_pulse: bool=false,stance: Variant=null,doors: Variant=null,owner: int=-1,interaction: Callable=Callable()) -> bool:
	if follower.status!="awaiting_action":
		_reset()
		return false
	if node_id!=follower.pending_waypoint_id:
		_reset()
		node_id=follower.pending_waypoint_id
		_actions=follower.pending_actions.duplicate(true)
		if not valid_list(_actions):
			error="Invalid waypoint action list"
	if not playing or not error.is_empty() or not is_finite(delta) or delta<0.0 or delta>1.0:
		return true
	var budget:=delta
	var can_signal:=waiting_signal and go_pulse
	while index<_actions.size():
		var action: Dictionary=_actions[index]
		match action["type"]:
			"wait":
				var used:=minf(budget,maxf(0.0,float(action["seconds"])-elapsed))
				elapsed+=used
				budget-=used
				if elapsed+0.00001<float(action["seconds"]):
					return true
			"pie":
				var duration:=float(action["seconds"])
				var used:=minf(budget,maxf(0.0,duration-elapsed))
				elapsed+=used
				budget-=used
				follower.set_fixed_facing(lerp_angle(float(action["start"]),float(action["end"]),clampf(elapsed/duration,0.0,1.0)))
				if elapsed+0.00001<duration:
					return true
			"fixed":
				follower.set_fixed_facing(float(action["angle"]))
			"look":
				follower.set_look_target(action["point"])
			"release":
				follower.release_facing()
			"stance":
				if stance==null:
					error="Stance controller unavailable"
					return true
				var value: String=action["value"]
				if not stance_requested:
					if not stance.request(value):
						error="Invalid stance request"
						return true
					stance_requested=true
				if stance.requested!=value:
					error="Waypoint stance request interrupted"
					return true
				if stance.pending():
					return true
				if stance.current!=value:
					error="Waypoint stance did not settle"
					return true
				# A completed stance is observed on a later tick, after the
				# pose transition owned by the simulation has finished.
			"door":
				if doors==null or owner<0:
					error="Door controller unavailable"
					return true
				var id: String=action["door_id"]
				var target: String=action["target"]
				var result: String=""
				if door_requested:
					result=doors.progress(id,target,owner)
					if result=="blocked":
						doors.cancel(id,owner)
						door_requested=false
						elapsed=0.0
					if result=="moving" or result=="blocked":
						door_detail=result
						return true
				else:
					elapsed+=delta
					if not door_detail.is_empty() and elapsed<0.25:
						return true
					elapsed=0.0
					result=doors.request(id,target,follower.position_m,owner)
					if result=="started":
						door_requested=true
						door_detail="moving"
						return true
				if result!="done":
					door_detail=result
					if result in ["invalid","out_of_range"]:
						error="Door action "+result
					return true
				# The physical leaf reaches its final pose before the action
				# acknowledges the waypoint; movement starts on a later tick.
			"check_in":
				if not interaction.is_valid():
					error="Civilian interaction unavailable"
					return true
				var outcome: String=interaction.call(String(action["entity_id"]))
				if outcome!="done":
					error="Check-in: "+outcome+" | Cancel route to retry"
					return true
			"go":
				waiting_signal=true
				if not can_signal:
					return true
				can_signal=false
		index+=1
		elapsed=0.0
		waiting_signal=false
		stance_requested=false
		door_requested=false
		door_detail=""
	var done:=node_id
	_reset()
	if follower.acknowledge_waypoint(done):
		follower.resume()
	return true
