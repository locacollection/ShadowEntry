extends RefCounted
# Original layered 2D character art; no physics, input, or simulation state.
# Rasterized once by Godot's SVG importer. Both layers share a +X forward axis.
const LOWER: Texture2D = preload("res://assets/characters/response_lower.svg")
const UPPER: Texture2D = preload("res://assets/characters/response_upper.svg")
const ART_SIZE := 34.0
const ART_RECT := Rect2(-17.0, -17.0, ART_SIZE, ART_SIZE)


static func draw_body(canvas: CanvasItem) -> void:
	canvas.draw_texture_rect(LOWER, ART_RECT, false)
	canvas.draw_texture_rect(UPPER, ART_RECT, false)


static func facing_angle(direction: Vector2) -> float:
	return direction.angle() if direction.length_squared() > 0.000001 else 0.0
