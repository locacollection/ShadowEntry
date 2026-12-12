extends RefCounted
# Original presentation-only adaptation; never changes collision or input.
const SAMPLE_RADIUS := 42.0
const COMPACT_AT := 24.0
const RATE := 9.0
var amount := 0.0


static func target_for_distance(distance: float) -> float:
	return 1.0 - smoothstep(COMPACT_AT, SAMPLE_RADIUS, distance)


func advance(distance: float, delta: float, paused: bool) -> void:
	if not paused:
		amount = move_toward(amount, target_for_distance(distance), maxf(delta, 0.0) * RATE)


# A circular overlap probe catches thin props and diagonal corners between
# the old eight rays. Only the static world mask is sampled; peers are ignored.
static func obstacle_distance(space: PhysicsDirectSpaceState2D, center: Vector2) -> float:
	var probe := CircleShape2D.new()
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.collision_mask = 1
	query.transform = Transform2D(0.0, center)
	probe.radius = SAMPLE_RADIUS
	if space.intersect_shape(query, 1).is_empty():
		return SAMPLE_RADIUS
	probe.radius = COMPACT_AT
	if not space.intersect_shape(query, 1).is_empty():
		return COMPACT_AT
	# We only need accuracy within the visual blending interval. Five
	# bounded refinements give resolution below one world unit.
	var low := COMPACT_AT
	var high := SAMPLE_RADIUS
	for i in range(5):
		var middle := (low + high) * 0.5
		probe.radius = middle
		if space.intersect_shape(query, 1).is_empty():
			low = middle
		else:
			high = middle
	return high
