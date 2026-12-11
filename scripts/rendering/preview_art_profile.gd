extends RefCounted
# Original preview-only art direction, calibrated for Compatibility.
# No Forward+ features, physics modifications or changes to Classic.
const AMBIENT := 0.43
const SUN_ENERGY := 0.43
const SHADOW_OPACITY := 0.64
const SHADOW_BLUR := 2.0
const FILL_ENERGY := 0.11
const ROOM_EMISSION := 0.065
const WALL_TOP := Color("#404747")
const WALL_MARK := Color("#747772")
const WALL_RIM := Color("#a79e8e")
const SKIRT := Color("#b1a99b")
const ROOM_TINTS := [Color("#e2ded4"), Color("#d2d4d1"), Color("#ded8cb"), Color("#d9d6cf")]

static func zones(source: Array) -> Array:
	var result: Array = source.duplicate(true)
	for zone in result:
		zone["energy"] = 0.34 if String(zone["id"]) == "Bedroom" else 0.40
		zone["height"] = 2.55
		zone["color"] = Color("#efe8dc") if String(zone["id"]) != "Kitchen" else Color("#e5edf3")
	return result

static func wall_tint(layer: int) -> Color:
	for i in range(ROOM_TINTS.size()):
		if layer == 1 << (i + 2):
			return ROOM_TINTS[i]
	return Color("#d3d1c8")

static func ground_tint(kind: String, original: Color) -> Color:
	match kind:
		"wood": return Color("#dbd2c3")
		"tile": return Color("#e1e0da")
		"grass": return Color("#b2b6a1")
		"asphalt": return Color("#b9b9b5")
	return original
