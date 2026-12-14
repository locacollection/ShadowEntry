extends RefCounted
## Deterministic planar route execution. No animation or UI dependencies.
const EPS := 0.00001
var position_m: Vector2
var facing_rad := 0.0
var fixed_facing := false
var look_target: Variant = null
var paused := true
var status := "idle"
var pending_waypoint_id := -1
var pending_actions: Array = []
var _clear: Callable
var _sequence_clear: Callable
var _route: Array[Dictionary] = []
var _cursor := 0
var _speed := 0.0

func _init(start: Vector2, clearance: Callable, sequence_clear: Callable=Callable()) -> void:
	position_m=start
	_clear=clearance
	_sequence_clear=sequence_clear

func load_route(plan, speed_mps: float) -> bool:
	if not paused or not is_finite(speed_mps) or speed_mps<=0.0 or speed_mps>10.0 or not _clear.is_valid() or pending_waypoint_id>=0:
		return false
	if not position_m.is_equal_approx(plan.anchor()):
		return false
	var candidate: Array[Dictionary] = plan.snapshot()
	if candidate.is_empty():
		return false
	if _sequence_clear.is_valid():
		if not bool(_sequence_clear.call(position_m,candidate)):
			return false
	else:
		var previous := position_m
		for node in candidate:
			var point: Vector2 = node["point"]
			if not bool(_clear.call(previous,point)):
				return false
			previous=point
	_route=candidate
	_cursor=0
	_speed=speed_mps
	status="ready"
	return true

func resume() -> bool:
	if status not in ["ready","moving"] or pending_waypoint_id>=0:
		return false
	paused=false
	return true

func pause() -> void:
	paused=true

func acknowledge_waypoint(id: int) -> bool:
	if status!="awaiting_action" or pending_waypoint_id!=id:
		return false
	pending_waypoint_id=-1
	pending_actions=[]
	status="completed" if _cursor>=_route.size() else "ready"
	return true

func set_fixed_facing(angle: float) -> bool:
	if not is_finite(angle):
		return false
	facing_rad=wrapf(angle,-PI,PI)
	fixed_facing=true
	look_target=null
	return true

func set_look_target(point: Vector2) -> bool:
	if not point.is_finite():
		return false
	look_target=point
	fixed_facing=false
	refresh_facing()
	return true

func release_facing() -> void:
	fixed_facing=false
	look_target=null

func refresh_facing() -> void:
	if look_target is Vector2:
		var displacement: Vector2=look_target-position_m
		if displacement.length_squared()>EPS*EPS:
			facing_rad=atan2(displacement.x,displacement.y)

func copy_facing(other) -> void:
	facing_rad=other.facing_rad
	fixed_facing=other.fixed_facing
	look_target=other.look_target

func tick(delta: float) -> float:
	if paused or not is_finite(delta) or delta<=0.0 or delta>1.0 or _cursor>=_route.size():
		return 0.0
	var budget := _speed*delta
	var travelled := 0.0
	status="moving"
	while budget>EPS and _cursor<_route.size():
		var node: Dictionary = _route[_cursor]
		var target: Vector2 = node["point"]
		var displacement := target-position_m
		var remaining := displacement.length()
		var step := minf(budget,remaining)
		var next := target if remaining<=budget else position_m+displacement.normalized()*step
		if not bool(_clear.call(position_m,next)):
			paused=true
			status="blocked"
			break
		if not fixed_facing and look_target==null and remaining>EPS:
			facing_rad=atan2(displacement.x,displacement.y)
		position_m=next
		refresh_facing()
		travelled+=step
		budget-=step
		if next.is_equal_approx(target):
			position_m=target
			_cursor+=1
			if not node["actions"].is_empty():
				pending_waypoint_id=int(node["id"])
				pending_actions=node["actions"].duplicate(true)
				paused=true
				status="awaiting_action"
				break
		else:
			break
	if _cursor>=_route.size() and pending_waypoint_id<0:
		paused=true
		status="completed"
	return travelled

## Paused route editing may inspect only the unexecuted suffix.
func remaining_nodes() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for i in range(_cursor,_route.size()):
		result.append(_route[i].duplicate(true))
	return result

## Query the next route tangent without advancing simulation.
func next_displacement() -> Vector2:
	if _cursor>=_route.size():
		return Vector2.ZERO
	var point: Vector2=_route[_cursor]["point"]
	return point-position_m

func set_speed_mps(speed: float) -> bool:
	if not is_finite(speed) or speed<=0.0 or speed>10.0:
		return false
	_speed=speed
	return true
