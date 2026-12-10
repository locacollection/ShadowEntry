extends RefCounted
# Mission-local shared geometry registry. Operator plans keep editable samples
# and personal command indices; shared suffixes resolve through stable IDs.
const EPSILON := 0.1
var segments: Dictionary = {}


func synchronize(valid_links: Dictionary, protected_ids: Array[int] = []) -> void:
	for id in segments.keys():
		if not valid_links.has(id) and not protected_ids.has(int(id)):
			segments.erase(id)
	for id in valid_links:
		var entries: Array = valid_links[id]
		var representative: Dictionary = entries[0]
		var geometry: Array[Vector2] = []
		geometry.assign(representative["suffix"])
		var refs: Dictionary = {}
		for entry in entries:
			refs[entry["member"]] = int(entry["index"])
		# Preserve the canonical geometry when only sampling or actions changed.
		if segments.has(id):
			var previous: Dictionary = segments[id]
			var old: Array = previous["geometry"]
			if old.size() == geometry.size():
				var equivalent := true
				for i in range(old.size()):
					if old[i].distance_to(geometry[i]) > EPSILON:
						equivalent = false
						break
				if equivalent and previous["floor_id"] == representative["floor_id"]:
					geometry.assign(old)
		segments[id] = {"id": int(id), "floor_id": representative["floor_id"], "geometry": geometry, "members": refs}


func snapshot() -> Dictionary:
	return segments.duplicate(true)


func restore(saved: Dictionary) -> void:
	segments = saved.duplicate(true)


func get_segment(id: int) -> Dictionary:
	return segments.get(id, {}).duplicate(true)


# Compile only the matching, explicitly referenced suffix. Keep the same
# number/order of operator-local samples so waypoint commands remain indexed.
# Projection must follow the shared polyline in forward order, even if it loops.
func compile_route(member_id: StringName, points: Array[Vector2], commands: Dictionary, floor_id: StringName) -> Array[Vector2]:
	var result: Array[Vector2] = points.duplicate()
	var start := result.size()
	var shared: Dictionary = {}
	for key in commands:
		var index := int(key)
		var action: Dictionary = commands[key]
		if action.get("mode", "") != "group_sync" or index < 0 or index >= start:
			continue
		var id := int(action["value"].x)
		var record: Dictionary = segments.get(id, {})
		if record.is_empty() or record["floor_id"] != floor_id or not record["members"].has(member_id):
			continue
		start = index
		shared = record
	if shared.is_empty():
		return result
	var geometry: Array = shared["geometry"]
	if geometry.is_empty() or result[start].distance_to(geometry[0]) > EPSILON or result.back().distance_to(geometry.back()) > EPSILON:
		return result
	if geometry.size() == 1:
		return result
	var edge := 0
	var last_fraction := 0.0
	for i in range(start, result.size()):
		var sample: Vector2 = result[i]
		var matched := false
		for j in range(edge, geometry.size() - 1):
			var a: Vector2 = geometry[j]
			var b: Vector2 = geometry[j + 1]
			var delta := b - a
			if delta.length_squared() < 0.000001:
				continue
			var fraction := clampf((sample - a).dot(delta) / delta.length_squared(), 0.0, 1.0)
			if j == edge and fraction + 0.0001 < last_fraction:
				continue
			var projected := a + delta * fraction
			if projected.distance_to(sample) <= EPSILON:
				result[i] = projected
				edge = j
				last_fraction = fraction
				matched = true
				break
		if not matched:
			# Never return a partially projected or invented route.
			return points.duplicate()
	return result
