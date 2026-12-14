extends RefCounted
## Orthographic map camera, independent of route editing. Explicit camera mode
## owns gestures, so a second finger cannot steal an active route gesture.
const MIN_SIZE:=4.0
const MAX_SIZE:=16.0
var _camera: Camera3D
var _bounds: Rect2
var _touches: Dictionary={}
var _initial_position: Vector3
var _initial_basis: Basis
var _initial_size: float

func _init(camera: Camera3D,bounds: Rect2) -> void:
	_camera=camera
	_bounds=bounds
	_initial_position=camera.position
	_initial_basis=camera.basis
	_initial_size=camera.size

func reset_gesture() -> void:
	_touches.clear()

func reset_view() -> void:
	reset_gesture()
	_camera.position=_initial_position
	_camera.basis=_initial_basis
	_camera.size=_initial_size

func world_point(screen: Vector2) -> Vector2:
	var origin:=_camera.project_ray_origin(screen)
	var direction:=_camera.project_ray_normal(screen)
	var p:=origin+direction*(-origin.y/direction.y)
	return Vector2(p.x,p.z)

func _translate(offset: Vector2) -> void:
	var center:=world_point(_camera.get_viewport().get_visible_rect().size*0.5)
	var target:=center+offset
	target.x=clampf(target.x,_bounds.position.x,_bounds.end.x)
	target.y=clampf(target.y,_bounds.position.y,_bounds.end.y)
	var shift:=target-center
	_camera.position+=Vector3(shift.x,0.0,shift.y)

func zoom_at(screen: Vector2,factor: float) -> void:
	if not screen.is_finite() or not is_finite(factor) or factor<=0.0:
		return
	var anchor:=world_point(screen)
	_camera.size=clampf(_camera.size*factor,MIN_SIZE,MAX_SIZE)
	_translate(anchor-world_point(screen))

func handle(event: Dictionary) -> void:
	var id:=int(event["id"])
	var kind: String=event["type"]
	var point: Vector2=event["point"]
	if kind in ["up","cancel"]:
		_touches.erase(id)
		return
	if not point.is_finite():
		return
	if kind=="down":
		if _touches.size()<2 and not _touches.has(id):
			_touches[id]=point
		return
	if kind!="drag" or not _touches.has(id):
		return
	var old: Vector2=_touches[id]
	if _touches.size()==1:
		_translate(world_point(old)-world_point(point))
	else:
		var other:=Vector2.ZERO
		for key in _touches:
			if key!=id:
				other=_touches[key]
				break
		var old_mid:=(old+other)*0.5
		var new_mid:=(point+other)*0.5
		var old_distance:=old.distance_to(other)
		var new_distance:=point.distance_to(other)
		var anchor:=world_point(old_mid)
		if old_distance>8.0 and new_distance>8.0:
			_camera.size=clampf(_camera.size*old_distance/new_distance,MIN_SIZE,MAX_SIZE)
		_translate(anchor-world_point(new_mid))
	_touches[id]=point
