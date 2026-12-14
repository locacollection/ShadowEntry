extends RefCounted
## Continuous planar movement checks against the same collision world as the map.
const Collision = preload("res://game/maps/map_collision.gd")
const Document = preload("res://game/maps/map_document.gd")
const SOLE_MARGIN := 0.02
const EPS := 0.00001

var _space: PhysicsDirectSpaceState3D
var _rooms: Array[Rect2] = []
var _shape := CylinderShape3D.new()
var _height: float
var _radius: float
var _valid := false

func _init(space: PhysicsDirectSpaceState3D, map: Dictionary, radius: float, height: float) -> void:
	_space=space
	_height=height
	_radius=radius
	if space==null or not is_finite(radius) or not is_finite(height) or radius<=0.0 or height<=SOLE_MARGIN or not Document.validate(map).is_empty():
		return
	_shape.radius=radius
	_shape.height=height-SOLE_MARGIN
	for room in map["rooms"]:
		_rooms.append(Document.rect(room["rect_m"]))
	_valid=true

## Clip a continuous line to a floor rectangle in parameter space [0,1].
static func _interval(a: Vector2,b: Vector2,rect: Rect2) -> Vector2:
	var lo := 0.0
	var hi := 1.0
	var d := b-a
	for axis in range(2):
		if absf(d[axis])<EPS:
			if a[axis]<rect.position[axis]-EPS or a[axis]>rect.end[axis]+EPS:
				return Vector2(1,-1)
		else:
			var t0 := (rect.position[axis]-a[axis])/d[axis]
			var t1 := (rect.end[axis]-a[axis])/d[axis]
			lo=maxf(lo,minf(t0,t1))
			hi=minf(hi,maxf(t0,t1))
	return Vector2(lo,hi)

func _covered(a: Vector2,b: Vector2) -> bool:
	var intervals: Array[Vector2] = []
	for rect in _rooms:
		var span := _interval(a,b,rect)
		if span.x<=span.y+EPS:
			intervals.append(span)
	intervals.sort_custom(func(x: Vector2,y: Vector2): return x.x<y.x)
	var end := 0.0
	for span in intervals:
		if span.x>end+EPS:
			return false
		end=maxf(end,span.y)
		if end>=1.0-EPS:
			return true
	return false

func _floor_support(a: Vector2,b: Vector2) -> bool:
	if not _covered(a,b):
		return false
	# Eight perimeter samples continuously cover the travel interval; actual
	# obstacle clearance is checked using the full circular cylinder below.
	for i in range(8):
		var offset := Vector2.from_angle(TAU*float(i)/8.0)*_radius
		if not _covered(a+offset,b+offset):
			return false
	return true

func _query(p: Vector2) -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape=_shape
	q.transform=Transform3D(Basis.IDENTITY,Vector3(p.x,(_height+SOLE_MARGIN)*0.5,p.y))
	q.collision_mask=Collision.MOVEMENT_LAYER
	q.collide_with_areas=false
	return q

## Invoke from the physics tick. No grid, snapping, detours or actor resizing.
func segment_clear(a: Vector2,b: Vector2) -> bool:
	return segment_clear_excluding(a,b,[])

## Planning-only query. The caller must supply alternative collision for each
## specifically excluded door. Live follower always uses segment_clear().
func segment_clear_excluding(a: Vector2,b: Vector2,excluded: Array[RID]) -> bool:
	if not _valid or not a.is_finite() or not b.is_finite() or not _floor_support(a,b):
		return false
	var q := _query(a)
	q.exclude=excluded
	var end_query:=_query(b)
	end_query.exclude=excluded
	if not _space.intersect_shape(q,1).is_empty() or not _space.intersect_shape(end_query,1).is_empty():
		return false
	if a.distance_squared_to(b)<EPS*EPS:
		return true
	q.motion=Vector3(b.x-a.x,0,b.y-a.y)
	var fractions := _space.cast_motion(q)
	return fractions.size()==2 and fractions[0]>=1.0-EPS
