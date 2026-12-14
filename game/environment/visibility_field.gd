extends RefCounted
## Game-only visibility state, independent of movement and cover.
## Bounded floor samples are presentation data, not authoritative entity queries.
const Map=preload("res://game/maps/map_document.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const CELL_M:=0.25
const MAX_CELLS:=8192
const MAX_OBSERVERS:=8
const RANGE_M:=8.0
const HALF_FOV:=deg_to_rad(65.0)
const UNKNOWN:=0
const EXPLORED:=1
const VISIBLE:=2
var bounds: Rect2
var dimensions:=Vector2i.ZERO
var cells:=PackedByteArray()
var supported:=PackedByteArray()
var observers: Array[Dictionary]=[]
var _space: PhysicsDirectSpaceState3D
var samples:=0
var ray_count:=0
var revision:=0

func configure(space: PhysicsDirectSpaceState3D,map: Dictionary) -> bool:
	if space==null or not Map.validate(map).is_empty():
		return false
	var area:=Map.rect(map["bounds_m"])
	var size:=Vector2i(ceili(area.size.x/CELL_M),ceili(area.size.y/CELL_M))
	if size.x<=0 or size.y<=0 or size.x*size.y>MAX_CELLS:
		return false
	_space=space
	bounds=area
	dimensions=size
	cells.resize(size.x*size.y)
	cells.fill(UNKNOWN)
	supported.resize(cells.size())
	supported.fill(0)
	var rooms: Array[Rect2]=[]
	for room in map["rooms"]:
		rooms.append(Map.rect(room["rect_m"]))
	for i in range(cells.size()):
		var p:=cell_center(i)
		for room in rooms:
			if room.has_point(p):
				supported[i]=1
				break
	observers.clear()
	samples=0
	ray_count=0
	revision=0
	return true

func cell_center(index: int) -> Vector2:
	return bounds.position+Vector2(float(index%dimensions.x)+0.5,float(floori(float(index)/float(dimensions.x)))+0.5)*CELL_M

func cell_index(point: Vector2) -> int:
	if not point.is_finite() or not bounds.has_point(point):
		return -1
	var local: Vector2=(point-bounds.position)/CELL_M
	var x:=floori(local.x)
	var y:=floori(local.y)
	if x<0 or x>=dimensions.x or y<0 or y>=dimensions.y:
		return -1
	return y*dimensions.x+x

func state_at(point: Vector2) -> int:
	var i:=cell_index(point)
	return cells[i] if i>=0 and supported[i]==1 else UNKNOWN

static func valid_observer(row: Variant) -> bool:
	if not row is Dictionary or not row.get("point") is Vector2 or not row["point"].is_finite():
		return false
	return Map._number(row.get("yaw"),-TAU,TAU) and Map._number(row.get("height"),0.2,2.5)

func _sees(observer: Dictionary,target: Vector3,count_floor_ray: bool=true) -> bool:
	var origin: Vector2=observer["point"]
	var offset:=Vector2(target.x,target.z)-origin
	if offset.length_squared()>RANGE_M*RANGE_M:
		return false
	var yaw:=float(observer["yaw"])
	var facing:=Vector2(sin(yaw),cos(yaw))
	if offset.length_squared()>0.000001 and offset.normalized().dot(facing)<cos(HALF_FOV):
		return false
	var from:=Vector3(origin.x,float(observer["height"]),origin.y)
	if from.distance_squared_to(target)<0.000001:
		return true
	var q:=PhysicsRayQueryParameters3D.create(from,target,Collision.VISION_LAYER)
	q.collide_with_areas=false
	q.hit_from_inside=true
	if count_floor_ray:
		ray_count+=1
	return _space.intersect_ray(q).is_empty()

## Entity visibility is evaluated against the actual 3D world, not fog cells.
## Query only during physics processing, with explicit observer inputs.
func visible_target(target: Vector3) -> bool:
	if _space==null or not target.is_finite():
		return false
	for observer in observers:
		if _sees(observer,target):
			return true
	return false

## Fresh observer snapshots for entity presentation; no explored-cell shortcut
## and no modification of the sampled floor state or its ray counter.
func visible_samples(rows: Array[Dictionary],targets: PackedVector3Array) -> bool:
	if _space==null or rows.size()>MAX_OBSERVERS or targets.is_empty() or targets.size()>8:
		return false
	for row in rows:
		if not valid_observer(row):
			return false
	for point in targets:
		if not point.is_finite():
			return false
	for row in rows:
		for point in targets:
			if _sees(row,point,false):
				return true
	return false

func refresh(rows: Array[Dictionary]) -> bool:
	if _space==null or rows.size()>MAX_OBSERVERS:
		return false
	for row in rows:
		if not valid_observer(row):
			return false
	observers=rows.duplicate(true)
	ray_count=0
	for i in range(cells.size()):
		if supported[i]==0:
			continue
		var p:=cell_center(i)
		var seen:=visible_target(Vector3(p.x,0.08,p.y))
		cells[i]=VISIBLE if seen else (EXPLORED if cells[i]!=UNKNOWN else UNKNOWN)
	samples+=1
	revision+=1
	return true

func counts() -> Dictionary:
	var result: Dictionary={"unknown":0,"explored":0,"visible":0,"supported":0}
	for i in range(cells.size()):
		if supported[i]!=1:
			continue
		result["supported"]+=1
		match cells[i]:
			UNKNOWN: result["unknown"]+=1
			EXPLORED: result["explored"]+=1
			VISIBLE: result["visible"]+=1
	return result
