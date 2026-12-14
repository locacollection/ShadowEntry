extends RefCounted
## Neutral non-combat simulation, independent of render visibility.
## Author bounded movement waypoints or one stationary point; pause and obstacles never teleport.
const MAX_POINTS:=32
const TURN_SPEED:=3.0
const WAIT_SECONDS:=0.6
var position_m:=Vector2.ZERO
var yaw:=0.0
var status:="idle"
var distance_m:=0.0
var arrivals:=0
var checked_in:=false
var arrived:=false
var _behavior: String="loop"
var _dwell_s:=WAIT_SECONDS
var _points:=PackedVector2Array()
var _index:=0
var _speed:=0.0
var _wait:=0.0
var _clear: Callable

func configure(points: PackedVector2Array,speed: float,clearance: Callable,dwell_s: float=WAIT_SECONDS,behavior: String="loop",stationary_yaw: float=0.0) -> bool:
	if not _points.is_empty() or points.is_empty() or points.size()>MAX_POINTS or not is_finite(speed) or speed<0.1 or speed>1.5 or not clearance.is_valid() or not is_finite(dwell_s) or dwell_s<0.1 or dwell_s>10.0 or behavior not in ["loop","once","stationary"]:
		return false
	if not is_finite(stationary_yaw) or absf(stationary_yaw)>PI or (behavior!="stationary" and stationary_yaw!=0.0):
		return false
	if behavior=="stationary":
		if points.size()!=1 or not points[0].is_finite() or not bool(clearance.call(points[0],points[0])):
			return false
	elif points.size()<2:
		return false
	for i in range(points.size() if behavior=="loop" else points.size()-1):
		var a:=points[i]
		var b:=points[(i+1)%points.size()]
		if not a.is_finite() or not b.is_finite() or a.distance_to(b)<0.1 or not bool(clearance.call(a,b)):
			return false
	_points=points.duplicate()
	_speed=speed
	_dwell_s=dwell_s
	_behavior=behavior
	_clear=clearance
	position_m=points[0]
	if behavior=="stationary":
		_index=0
		yaw=stationary_yaw
		status="stationary"
		return true
	_index=1
	var direction:=points[1]-points[0]
	yaw=atan2(direction.x,direction.y)
	_wait=_dwell_s
	status="waiting"
	return true

func tick(delta: float,playing: bool) -> float:
	if not playing or _points.is_empty() or not is_finite(delta) or delta<=0.0 or delta>1.0:
		return 0.0
	if checked_in:
		status="checked_in"
		return 0.0
	if arrived:
		status="arrived"
		return 0.0
	if _behavior=="stationary":
		return 0.0
	if _wait>0:
		_wait=maxf(0.0,_wait-delta)
		status="waiting"
		return 0.0
	var target:=_points[_index]
	var offset:=target-position_m
	var heading:=atan2(offset.x,offset.y)
	if absf(angle_difference(yaw,heading))>0.025:
		yaw=rotate_toward(yaw,heading,TURN_SPEED*delta)
		status="turning"
		return 0.0
	var step:=minf(offset.length(),_speed*delta)
	var next:=target if offset.length()<=step+0.000001 else position_m+offset.normalized()*step
	if not bool(_clear.call(position_m,next)):
		status="blocked"
		return 0.0
	position_m=next
	distance_m+=step
	status="walking"
	if position_m.is_equal_approx(target):
		arrivals+=1
		if _behavior=="once" and _index==_points.size()-1:
			arrived=true
			status="arrived"
			return step
		_index=(_index+1)%_points.size()
		_wait=_dwell_s
		status="waiting"
	return step

## A completed non-combat interaction stops this authored movement loop.
## Mission reload/reset creates a fresh instance.
func check_in() -> void:
	checked_in=true
	status="checked_in"

func snapshot() -> Dictionary:
	return {"position":position_m,"yaw":yaw,"status":status,"distance_m":distance_m,"arrivals":arrivals,"checked_in":checked_in,"arrived":arrived,"behavior":_behavior,"index":_index,"wait":_wait}
