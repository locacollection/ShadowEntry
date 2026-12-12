extends RefCounted
# Shared design scale for map, props and projected 3D artwork.
# Default maps use a common body clearance; legacy regression fixture keeps its historical dimensions.
const UNITS_PER_METER := 80.0
const BUILDING_METERS := Vector2(11.5, 7.75)
const DOOR_METERS := Vector2(0.20, 0.80)
const CABINET_METERS := Vector2(1.40, 0.50)
const SOFA_METERS := Vector2(0.80, 1.60)
const WALL_METERS := 0.35
# Rendered architectural section, not the full building ceiling height.
const WALL_CUTAWAY_METERS := 2.0
const OPERATOR_ORTHO_METERS := 1.85
const OPERATOR_ART_METERS := 1.0
const OPERATOR_MARKER_METERS := 0.44
const ACTOR_HIT_METERS := 0.44
const OPERATOR_BODY_METERS := 0.25
const OPERATOR_BODY_RADIUS := OPERATOR_BODY_METERS * UNITS_PER_METER
const OPERATOR_GROUP_SPACING := OPERATOR_BODY_RADIUS * 2.0 + 8.0
const INTEGRATED_DOOR_METERS := Vector2(0.20, 1.05)
const INTEGRATED_DOOR_SIZE := INTEGRATED_DOOR_METERS * UNITS_PER_METER

static func meters(value: float) -> float:
	return value * UNITS_PER_METER
