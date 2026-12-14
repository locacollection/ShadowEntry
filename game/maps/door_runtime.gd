extends Node3D
## Deterministic simulated door assembly. Door art is provisional architecture,
## not a finished asset. Render and physical query leaf share one transform.
const Document=preload("res://game/maps/door_document.gd")
const RANGE_M:=1.5
const SWEEP_STEP:=PI/90.0
var doors: Dictionary={}
var occupants: Callable
var _space: PhysicsDirectSpaceState3D

func configure(map: Dictionary,definition: Dictionary,material: Material,actor_positions: Callable) -> bool:
	if not doors.is_empty() or material==null or not actor_positions.is_valid():
		return false
	var resolved:=Document.resolve(map,definition)
	if not resolved["ok"]:
		return false
	occupants=actor_positions
	for id in resolved["doors"]:
		var row: Dictionary=resolved["doors"][id]
		var body:=AnimatableBody3D.new()
		body.name=id
		body.sync_to_physics=false
		var hinge: Vector2=row["hinge"]
		body.position=Vector3(hinge.x,0.025,hinge.y)
		body.collision_layer=int(row["channels"])
		body.collision_mask=0
		var size:=Vector3(float(row["width"]),float(row["height"]),float(row["thickness"]))
		var center:=Vector3(size.x*0.5,size.y*0.5,0)
		var shape:=BoxShape3D.new()
		shape.size=size
		var collider:=CollisionShape3D.new()
		collider.shape=shape
		collider.position=center
		body.add_child(collider)
		var leaf:=MeshInstance3D.new()
		var mesh:=BoxMesh.new()
		mesh.size=size
		leaf.mesh=mesh
		leaf.material_override=material
		leaf.position=center
		body.add_child(leaf)
		add_child(body)
		var direction: Vector2=row["direction"]
		var yaw: float=-atan2(direction.y,direction.x)
		var fraction:=1.0 if row["initial"]=="open" else 0.0
		doors[id]={"definition":row,"body":body,"shape":shape,"center":center,"yaw":yaw,"fraction":fraction,"target":fraction,"state":row["initial"],"owner":-1}
		_update(doors[id])
	return true

func _update(door: Dictionary) -> void:
	var body: AnimatableBody3D=door["body"]
	body.rotation.y=float(door["yaw"])+float(door["definition"]["swing"])*PI*0.5*float(door["fraction"])

func _angle(door: Dictionary,fraction: float) -> float:
	return float(door["yaw"])+float(door["definition"]["swing"])*PI*0.5*fraction

func _clear_at(door: Dictionary,fraction: float) -> bool:
	var row: Dictionary=door["definition"]
	var a: Vector2=row["hinge"]
	var angle:=_angle(door,fraction)
	var end:=a+Vector2(cos(angle),-sin(angle))*float(row["width"])
	var positions: Variant=occupants.call()
	if not positions is Array:
		return false
	for entry in positions:
		if not entry is Dictionary or not entry.get("point") is Vector2 or not entry["point"].is_finite() or not entry.get("radius") is float or not is_finite(entry["radius"]) or entry["radius"]<=0.0:
			return false
		var closest:=Geometry2D.get_closest_point_to_segment(entry["point"],a,end)
		if closest.distance_to(entry["point"])<float(entry["radius"])+float(row["thickness"])*0.5+0.015:
			return false
	# Check the actual leaf volume against the architectural world.
	if _space==null:
		_space=get_world_3d().direct_space_state
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=door["shape"]
	var basis:=Basis(Vector3.UP,angle)
	var body: AnimatableBody3D=door["body"]
	q.transform=Transform3D(basis,body.global_position+basis*Vector3(door["center"]))
	q.collision_mask=1
	q.exclude=[body.get_rid()]
	return _space.intersect_shape(q,1).is_empty()

func _sweep_clear(door: Dictionary,a: float,b: float) -> bool:
	var count:=maxi(1,ceili(absf(a-b)*PI*0.5/SWEEP_STEP))
	for i in range(count+1):
		if not _clear_at(door,lerpf(a,b,float(i)/float(count))):
			return false
	return true

func nearest(point: Vector2) -> String:
	var result: String=""
	var distance:=RANGE_M
	for id in doors:
		var center: Vector2=doors[id]["definition"]["center"]
		var d:=center.distance_to(point)
		if d<=distance:
			result=id
			distance=d
	return result

func state(id: String) -> String:
	return String(doors[id]["state"]) if doors.has(id) else "missing"

## A request must name the map door and originate at a reachable waypoint.
## Busy, blocked, unknown and distant requests never mutate door state.
func request(id: String,target: String,point: Vector2,owner: int) -> String:
	if not doors.has(id) or target not in ["open","closed"] or not point.is_finite() or owner<0:
		return "invalid"
	var door: Dictionary=doors[id]
	var center: Vector2=door["definition"]["center"]
	if center.distance_to(point)>RANGE_M:
		return "out_of_range"
	if door["owner"]>=0:
		return "busy"
	if door["state"]==target:
		return "done"
	var fraction:=1.0 if target=="open" else 0.0
	if not _sweep_clear(door,float(door["fraction"]),fraction):
		return "blocked"
	door["owner"]=owner
	door["target"]=fraction
	door["state"]="opening" if target=="open" else "closing"
	return "started"

func progress(id: String,target: String,owner: int) -> String:
	if not doors.has(id):
		return "invalid"
	var door: Dictionary=doors[id]
	if door["state"]==target and door["owner"]<0:
		return "done"
	if door["owner"]==owner and door["state"] in ["opening","closing"]:
		return "moving"
	if door["state"]=="blocked" and door["owner"]==owner:
		return "blocked"
	return "busy"

func cancel(id: String,owner: int) -> bool:
	if not doors.has(id) or doors[id]["owner"]!=owner or doors[id]["state"]!="blocked":
		return false
	doors[id]["owner"]=-1
	return true

## Explicit cancellation stops a partially moving leaf in place. No snap,
## no auto-completion and no ownership retained after cancellation.
func abort_owner(owner: int) -> void:
	for door in doors.values():
		if door["owner"]==owner:
			door["owner"]=-1
			door["state"]="blocked"
			door["target"]=door["fraction"]

## Call exactly once per simulation tick, before followers. Pause freezes leaf,
## collision and timer. A newly obstructed swing stops without pushing actors.
func tick(delta: float,playing: bool) -> void:
	if not playing or not is_finite(delta) or delta<=0.0 or delta>1.0:
		return
	for door in doors.values():
		if door["state"] not in ["opening","closing"]:
			continue
		var before:=float(door["fraction"])
		var next:=move_toward(before,float(door["target"]),delta/float(door["definition"]["seconds"]))
		if not _sweep_clear(door,before,next):
			door["state"]="blocked"
			continue
		door["fraction"]=next
		_update(door)
		if is_equal_approx(next,float(door["target"])):
			door["state"]="open" if next>0.5 else "closed"
			door["owner"]=-1
