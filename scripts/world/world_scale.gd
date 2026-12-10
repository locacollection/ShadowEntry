extends RefCounted
# Shared design scale for map, props and projected 3D artwork.
# Keep gameplay clearance separately tunable until the navigation migration.
const UNITS_PER_METER := 80.0
const BUILDING_METERS := Vector2(11.5, 7.75)
const DOOR_METERS := Vector2(0.20, 0.80)
const CABINET_METERS := Vector2(1.40, 0.50)
const SOFA_METERS := Vector2(0.80, 1.60)
const WALL_METERS := 0.35
const OPERATOR_ORTHO_METERS := 1.85
const OPERATOR_ART_METERS := 1.0
const OPERATOR_MARKER_METERS := 0.44
const ACTOR_HIT_METERS := 0.36

static func meters(value: float) -> float:
	return value * UNITS_PER_METER
