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


static func obstacle_distance(space: PhysicsDirectSpaceState2D, center: Vector2) -> float:
	var nearest := SAMPLE_RADIUS
	for i in range(8):
		var direction := Vector2.from_angle(float(i) * TAU / 8.0)
		var query := PhysicsRayQueryParameters2D.create(center, center + direction * SAMPLE_RADIUS, 1)
		var result := space.intersect_ray(query)
		if not result.is_empty():
			var point: Vector2 = result["position"]
			nearest = minf(nearest, center.distance_to(point))
	return nearest
