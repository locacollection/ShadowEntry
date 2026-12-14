extends RefCounted
## Per-plan prediction; never moves a live door or alters its collision layer.
## Replace only explicitly predicted door bodies with conservative leaf geometry.
const Clearance=preload("res://game/planning/route_clearance.gd")
const Doors=preload("res://game/maps/door_runtime.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Actions=preload("res://game/planning/waypoint_actions.gd")
const MARGIN:=0.015
var _clearance: Clearance
var _doors: Doors
var _radius: float

func _init(clearance: Clearance,doors: Doors,radius: float) -> void:
	_clearance=clearance
	_doors=doors
	_radius=radius

static func _distance(a: Vector2,b: Vector2,c: Vector2,d: Vector2) -> float:
	if a.distance_squared_to(b)<0.00000001:
		return a.distance_to(Geometry2D.get_closest_point_to_segment(a,c,d))
	if Geometry2D.segment_intersects_segment(a,b,c,d)!=null:
		return 0.0
	return minf(minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a,c,d)),b.distance_to(Geometry2D.get_closest_point_to_segment(b,c,d))),minf(c.distance_to(Geometry2D.get_closest_point_to_segment(c,a,b)),d.distance_to(Geometry2D.get_closest_point_to_segment(d,a,b))))

func _leaf_clear(a: Vector2,b: Vector2,door: Dictionary,fraction: float) -> bool:
	var definition: Dictionary=door["definition"]
	var hinge: Vector2=definition["hinge"]
	var angle: float=_doors._angle(door,fraction)
	var end:=hinge+Vector2(cos(angle),-sin(angle))*float(definition["width"])
	return _distance(a,b,hinge,end)>_radius+float(definition["thickness"])*0.5+MARGIN

func _segment(a: Vector2,b: Vector2,predicted: Dictionary) -> bool:
	var exclude: Array[RID]=[]
	for id in predicted:
		var door: Dictionary=_doors.doors[id]
		if (int(door["definition"]["channels"]) & Collision.MOVEMENT_LAYER)==0:
			continue
		if not _leaf_clear(a,b,door,float(predicted[id])):
			return false
		var body: AnimatableBody3D=door["body"]
		if not is_instance_valid(body):
			return false
		exclude.append(body.get_rid())
	return _clearance.segment_clear_excluding(a,b,exclude)

func validate(anchor: Vector2,nodes: Array[Dictionary]) -> bool:
	if not anchor.is_finite() or _clearance==null or not is_instance_valid(_doors) or not is_finite(_radius) or _radius<=0:
		return false
	var predicted: Dictionary={}
	var previous:=anchor
	for node in nodes:
		var point: Vector2=node["point"]
		if not point.is_finite() or not _segment(previous,point,predicted):
			return false
		for action in node["actions"]:
			if not action is Dictionary or action.get("type")!="door":
				continue
			if not Actions.valid(action):
				return false
			var id: String=action["door_id"]
			if not _doors.doors.has(id):
				return false
			var door: Dictionary=_doors.doors[id]
			var center: Vector2=door["definition"]["center"]
			if center.distance_to(point)>Doors.RANGE_M:
				return false
			var before:=float(predicted.get(id,door["fraction"]))
			var after:=1.0 if action["target"]=="open" else 0.0
			# Check the requesting operator against the planned swing.
			# Other operators and static swing obstructions are rechecked live.
			var count:=maxi(1,ceili(absf(after-before)*PI*0.5/Doors.SWEEP_STEP))
			for i in range(count+1):
				if not _leaf_clear(point,point,door,lerpf(before,after,float(i)/float(count))):
					return false
			predicted[id]=after
		previous=point
	return true
