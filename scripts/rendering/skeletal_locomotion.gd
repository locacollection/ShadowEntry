extends RefCounted
# Presentation-only directional clip selection. The simulation still owns
# distance, heading and pause. Keep a small angular dead band at diagonals
# so tiny changes in travel or aim do not repeatedly restart a crossfade.
const SWITCH_MARGIN := 0.18
const DIRECTIONS := {
	"walk": Vector2.RIGHT,
	"walk_b": Vector2.LEFT,
	"strafe_l": Vector2.UP,
	"strafe_r": Vector2.DOWN,
}

static func select_mode(raw_mode: String, travel: Vector2, facing: Vector2, previous: String) -> String:
	if raw_mode == "idle":
		return "idle"
	if not DIRECTIONS.has(raw_mode) or not DIRECTIONS.has(previous):
		return raw_mode
	if travel.length_squared() < 0.0001 or facing.length_squared() < 0.0001:
		return raw_mode
	var relative := travel.normalized().rotated(-facing.angle())
	var current_axis: Vector2 = DIRECTIONS[previous]
	var desired_axis: Vector2 = DIRECTIONS[raw_mode]
	if relative.dot(desired_axis) - relative.dot(current_axis) < SWITCH_MARGIN:
		return previous
	return raw_mode

static func transition_seconds(previous: String, next_mode: String) -> float:
	if next_mode == "idle":
		return 0.24
	if previous == "idle":
		return 0.18
	if DIRECTIONS.has(previous) and DIRECTIONS.has(next_mode):
		var from_axis: Vector2 = DIRECTIONS[previous]
		var to_axis: Vector2 = DIRECTIONS[next_mode]
		if from_axis.dot(to_axis) < 0.0:
			return 0.24
	return 0.18

static func sample_fraction(mode: String, stride_phase: float, idle_phase: float) -> float:
	return fposmod((idle_phase if mode == "idle" else stride_phase) / TAU, 1.0)


# Approximate full-cycle distance from two foot excursions. For a
# symmetric walking loop each foot supports the body for about half
# the cycle. This is calibration, not a planted-foot constraint.
const DEFAULT_CYCLE_METERS := 0.625

static func estimate_cycle(left_span: float, right_span: float) -> float:
	if not is_finite(left_span) or not is_finite(right_span) or minf(left_span, right_span) < 0.08:
		return DEFAULT_CYCLE_METERS
	return clampf(left_span + right_span, 0.40, 1.80)

static func advance_fraction(previous: float, distance: float, cycle: float) -> float:
	if not is_finite(distance) or not is_finite(cycle) or cycle <= 0.0:
		return fposmod(previous, 1.0)
	return fposmod(previous + maxf(distance, 0.0) / cycle, 1.0)
