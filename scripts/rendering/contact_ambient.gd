extends RefCounted
# Static, bounded room-space contact approximation. Not SSAO or baked GI.
# One coverage texture; overlapping footprints take max opacity, never sum.
const WIDTH := 384
const HEIGHT := 256
const RANGE_METRES := 0.23
const MAX_ALPHA := 0.32

static func mask(bounds: Rect2, footprints: Array[Rect2], size: Vector2i, spread: float) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.10, 0.085, 0.07, 0.0))
	if not bounds.has_area() or spread <= 0.0:
		return image
	var step := bounds.size / Vector2(size)
	for rect in footprints:
		if not rect.has_area():
			continue
		var expanded := rect.grow(spread).intersection(bounds)
		if not expanded.has_area():
			continue
		var first := Vector2i(((expanded.position - bounds.position) / step).floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
		var last := Vector2i(((expanded.end - bounds.position) / step).ceil()).clamp(Vector2i.ZERO, size)
		for y in range(first.y, last.y):
			for x in range(first.x, last.x):
				var point := bounds.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * step
				var delta := (point - rect.get_center()).abs() - rect.size * 0.5
				var distance := Vector2(maxf(delta.x, 0.0), maxf(delta.y, 0.0)).length()
				var opacity := MAX_ALPHA * pow(1.0 - clampf(distance / spread, 0.0, 1.0), 2.0)
				if opacity > image.get_pixel(x, y).a:
					image.set_pixel(x, y, Color(0.10, 0.085, 0.07, opacity))
	return image
