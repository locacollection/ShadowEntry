extends RefCounted
## Stance commands are simulation requests, not immediate pose changes.
const DURATION:=0.36
var current:="stand"
var requested:="stand"
var elapsed:=DURATION

func request(value: String) -> bool:
	if value not in ["stand","crouch"]:
		return false
	if requested!=value:
		requested=value
		elapsed=0.0 if current!=requested else DURATION
	return true

func pending() -> bool:
	return current!=requested

## True means this entire tick is reserved for the stance transition.
func tick(delta: float,playing: bool) -> bool:
	if not pending():
		return false
	if playing and is_finite(delta) and delta>0.0 and delta<=1.0:
		elapsed=minf(DURATION,elapsed+delta)
		if elapsed+0.000001>=DURATION:
			current=requested
	return true

## Forward-only crouch candidate: no mirrored or unsupported strafe fallback.
static func forward_compatible(displacement: Vector2,facing: float) -> bool:
	if not displacement.is_finite() or not is_finite(facing):
		return false
	if displacement.length_squared()<0.00000001:
		return true
	return displacement.normalized().rotated(facing).dot(Vector2.DOWN)>=cos(deg_to_rad(12.0))
