extends RefCounted
# Swept body clearance: no grid snapping, use the actor's wall collision mask.
var shape := CircleShape2D.new()
var mask: int

func _init(radius: float = 12.0, collision_mask: int = 1) -> void:
	shape.radius = radius + 2.0
	mask = collision_mask

func reachable_endpoint(space: PhysicsDirectSpaceState2D, start: Vector2, target: Vector2) -> Vector2:
	var motion := target - start
	if motion.length_squared() < 0.0001:
		return start
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape
	q.collision_mask = mask
	q.transform = Transform2D(0.0, start)
	if not space.intersect_shape(q, 1).is_empty():
		return start
	q.motion = motion
	var fractions := space.cast_motion(q)
	if fractions.size() != 2:
		return start
	if fractions[0] >= 1.0:
		return target
	# A small additional gap prevents trapping the next drag at the contact.
	var distance := maxf(0.0, motion.length() * fractions[0] - 1.0)
	return start + motion.normalized() * distance
