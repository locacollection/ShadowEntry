extends RefCounted
## Plan geometry is independent of the actor and touch UI. IDs survive edits.
const MAX_NODES := 4096
const MIN_SPACING := 0.005
var _anchor: Vector2
var _clear: Callable
var _sequence_clear: Callable
var _nodes: Array[Dictionary] = []
var _next_id := 1

func _init(anchor: Vector2, clearance: Callable, sequence_clear: Callable=Callable()) -> void:
	_anchor=anchor
	_clear=clearance
	_sequence_clear=sequence_clear

func snapshot() -> Array[Dictionary]:
	return _nodes.duplicate(true)

func anchor() -> Vector2:
	return _anchor

func _index(id: int) -> int:
	for i in range(_nodes.size()):
		if int(_nodes[i]["id"])==id:
			return i
	return -1

func _valid_segment(a: Vector2,b: Vector2) -> bool:
	return a.is_finite() and b.is_finite() and a.distance_to(b)>=MIN_SPACING and _clear.is_valid() and bool(_clear.call(a,b))

# A conditional plan must validate the entire ordered action sequence before
# any edit commits; ordinary plans retain their local segment checks.
func _valid_sequence(start: Vector2,nodes: Array[Dictionary]) -> bool:
	var previous:=start
	for node in nodes:
		var point: Vector2=node["point"]
		if not point.is_finite() or previous.distance_to(point)<MIN_SPACING:
			return false
		previous=point
	return bool(_sequence_clear.call(start,nodes)) if _sequence_clear.is_valid() else false

func append(point: Vector2) -> int:
	return _insert(_nodes.size(),point)

func insert_before(id: int,point: Vector2) -> int:
	var i := _index(id)
	return -1 if i<0 else _insert(i,point)

func _insert(i: int,point: Vector2) -> int:
	if _nodes.size()>=MAX_NODES:
		return -1
	if _sequence_clear.is_valid():
		var candidate:=snapshot()
		candidate.insert(i,{"id":_next_id,"point":point,"actions":[]})
		if not _valid_sequence(_anchor,candidate):
			return -1
		_nodes=candidate
		_next_id+=1
		return _next_id-1
	var previous: Vector2 = _anchor if i==0 else _nodes[i-1]["point"]
	if not _valid_segment(previous,point):
		return -1
	if i<_nodes.size() and not _valid_segment(point,_nodes[i]["point"]):
		return -1
	var id := _next_id
	_next_id+=1
	_nodes.insert(i,{"id":id,"point":point,"actions":[]})
	return id

func move_node(id: int,point: Vector2) -> bool:
	var i := _index(id)
	if i<0:
		return false
	if _sequence_clear.is_valid():
		var candidate:=snapshot()
		candidate[i]["point"]=point
		if not _valid_sequence(_anchor,candidate):
			return false
		_nodes=candidate
		return true
	var previous: Vector2 = _anchor if i==0 else _nodes[i-1]["point"]
	if not _valid_segment(previous,point):
		return false
	if i+1<_nodes.size() and not _valid_segment(point,_nodes[i+1]["point"]):
		return false
	_nodes[i]["point"]=point
	return true

## Removing an action-bearing waypoint must be explicitly confirmed by the caller.
func remove_node(id: int,allow_action_removal: bool=false) -> bool:
	var i := _index(id)
	if i<0 or (not allow_action_removal and not _nodes[i]["actions"].is_empty()):
		return false
	if _sequence_clear.is_valid():
		var candidate:=snapshot()
		candidate.remove_at(i)
		if not _valid_sequence(_anchor,candidate):
			return false
		_nodes=candidate
		return true
	var previous: Vector2 = _anchor if i==0 else _nodes[i-1]["point"]
	if i+1<_nodes.size() and not _valid_segment(previous,_nodes[i+1]["point"]):
		return false
	_nodes.remove_at(i)
	return true

## Opaque action data for the future contextual action system; no action executed here.
func set_actions(id: int,actions: Array[Dictionary]) -> bool:
	var i := _index(id)
	if i<0:
		return false
	if _sequence_clear.is_valid():
		var candidate:=snapshot()
		candidate[i]["actions"]=actions.duplicate(true)
		if not _valid_sequence(_anchor,candidate):
			return false
		_nodes=candidate
		return true
	_nodes[i]["actions"]=actions.duplicate(true)
	return true

## Replace a route only after every proposed segment validates. No partial changes.
func replace_points(points: PackedVector2Array,allow_action_removal: bool=false) -> bool:
	if not allow_action_removal:
		for node in _nodes:
			if not node["actions"].is_empty():
				return false
	if points.is_empty() or points.size()>MAX_NODES:
		return false
	var previous := _anchor
	for point in points:
		if not _sequence_clear.is_valid() and not _valid_segment(previous,point):
			return false
		previous=point
	var replacement: Array[Dictionary] = []
	for point in points:
		replacement.append({"id":_next_id+replacement.size(),"point":point,"actions":[]})
	if _sequence_clear.is_valid() and not _valid_sequence(_anchor,replacement):
		return false
	_next_id+=replacement.size()
	_nodes=replacement
	return true

## Rebase an interrupted route at the current position without recycling IDs.
## Only an unchanged suffix of the current plan can be carried forward.
func rebase_remaining(start: Vector2, remaining: Array[Dictionary]) -> bool:
	if not start.is_finite() or remaining.size()>_nodes.size():
		return false
	var offset:=_nodes.size()-remaining.size()
	var previous:=start
	for i in range(remaining.size()):
		var node:=remaining[i]
		if node!=_nodes[offset+i] or (not _sequence_clear.is_valid() and not _valid_segment(previous,node["point"])):
			return false
		previous=node["point"]
	if _sequence_clear.is_valid() and not _valid_sequence(start,remaining):
		return false
	_anchor=start
	_nodes=remaining.duplicate(true)
	return true
