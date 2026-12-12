extends RefCounted
# Swept body clearance: no grid snapping, use the actor's wall collision mask.
var shape := CircleShape2D.new()
var physical_shape := CircleShape2D.new()
const CONTACT_GAP := 1.0
const RECOVERY_GAP := 0.25
var mask: int

func _init(radius: float = 12.0, collision_mask: int = 1) -> void:
	physical_shape.radius = radius
	shape.radius = radius + 2.0
	mask = collision_mask

func reachable_endpoint(space: PhysicsDirectSpaceState2D, start: Vector2, target: Vector2) -> Vector2:
	var motion := target - start
	if motion.length_squared() < 0.0001:
		return start
	var q := _query_from_clear_start(space, start)
	if q == null:
		return start
	q.motion = motion
	var fractions := space.cast_motion(q)
	if fractions.size() != 2:
		return start
	if fractions[0] >= 1.0:
		return target
	# A small additional gap prevents trapping the next drag at the contact.
	var gap := CONTACT_GAP if q.shape == shape else RECOVERY_GAP
	var distance := maxf(0.0, motion.length() * fractions[0] - gap)
	return start + motion.normalized() * distance


# The normal planning cushion is not the physical body. A runtime collision
# may leave the actor inside that cushion while the true hull remains clear.
# Recover using the unchanged physical hull; never escape a true overlap.
func _query_from_clear_start(space: PhysicsDirectSpaceState2D, start: Vector2) -> PhysicsShapeQueryParameters2D:
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape
	q.collision_mask = mask
	q.transform = Transform2D(0.0, start)
	if space.intersect_shape(q, 1).is_empty():
		return q
	q.shape = physical_shape
	if not space.intersect_shape(q, 1).is_empty():
		return null
	return q


# Local collision sliding only. The pointer supplies the direction and travel;
# no path search, guessed detour, or unswept shortcut is permitted.
func trace_drag(space: PhysicsDirectSpaceState2D, start: Vector2, target: Vector2, pointer_delta: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var contact := reachable_endpoint(space, start, target)
	if contact.distance_to(start) >= 0.0001:
		result.append(contact)
	if contact.distance_to(target) <= 0.1 or pointer_delta.length_squared() < 0.0001:
		return result
	var motion := target - start
	if motion.length_squared() < 0.0001:
		return result
	var normal := _contact_normal(space, start, motion)
	if normal.length_squared() < 0.9:
		return result
	var tangent := normal.orthogonal().normalized()
	var requested := pointer_delta.dot(tangent)
	if absf(requested) < 0.1:
		return result
	var used := clampf((contact - start).dot(tangent), minf(requested, 0.0), maxf(requested, 0.0))
	var remainder := requested - used
	if absf(remainder) < 0.1:
		return result
	# A second swept segment along the local surface consumes only the
	# tangential component of the user's drag. Another wall clamps it.
	var slid := reachable_endpoint(space, contact, contact + tangent * remainder)
	if slid.distance_to(contact) >= 0.0001:
		result.append(slid)
	return result


func _contact_normal(space: PhysicsDirectSpaceState2D, start: Vector2, motion: Vector2) -> Vector2:
	var q := _query_from_clear_start(space, start)
	if q == null:
		return Vector2.ZERO
	q.motion = motion
	var fractions := space.cast_motion(q)
	if fractions.size() != 2 or fractions[0] >= 1.0:
		return Vector2.ZERO
	# Probe just inside the first contact, not at the far pointer target.
	# This obtains the actual collision normal even for rotated obstacles.
	var probe_distance := minf(motion.length(), fractions[1] * motion.length() + 0.5)
	q.motion = Vector2.ZERO
	q.transform = Transform2D(0.0, start + motion.normalized() * probe_distance)
	var info := space.get_rest_info(q)
	if info.is_empty():
		return Vector2.ZERO
	var normal: Vector2 = info.get("normal", Vector2.ZERO)
	return normal.normalized()
