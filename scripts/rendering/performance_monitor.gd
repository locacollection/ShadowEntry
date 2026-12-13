extends PanelContainer
## Opt-in presentation profiler. No changes to simulation or renderer settings.
const WINDOW := 120
const WARMUP_MS := 1000
const REFRESH_MS := 500
var host
var readout: Label
var intervals: Array[float] = []
var context := ""
var last_us := 0
var warm_until := 0
var next_refresh := 0

static func summarize(samples: Array[float]) -> Dictionary:
	if samples.is_empty():
		return {}
	var ordered: Array[float] = samples.duplicate()
	ordered.sort()
	var total := 0.0
	for sample in ordered:
		total += sample
	var mean := total / ordered.size()
	var p95: float = ordered[clampi(ceili(ordered.size() * 0.95) - 1, 0, ordered.size() - 1)]
	return {"fps": 1000.0 / maxf(mean, 0.001), "mean_ms": mean, "p95_ms": p95, "max_ms": ordered[-1], "count": ordered.size()}

static func memory_text(bytes: float) -> String:
	return "%.1f MiB" % (bytes / 1048576.0) if bytes > 0.0 else "N/A"

func setup(game) -> void:
	host = game
	name = "PerformanceMonitor"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	offset_left = 12
	offset_top = 104
	readout = Label.new()
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_font_size_override("font_size", 13)
	add_child(readout)
	set_enabled(false)

func set_enabled(enabled: bool) -> void:
	visible = enabled
	set_process(enabled)
	context = ""
	intervals.clear()
	last_us = 0
	if enabled:
		readout.text = "PERFORMANCE • warming up"

func current_mode() -> String:
	if not is_instance_valid(host):
		return "Unavailable"
	var preview = host.live_3d_preview
	if not is_instance_valid(preview) or not preview.renderer_active():
		return "Original"
	var actors_label := "CPU pose" if preview.snapshot_enabled else ("Skeletal raw" if preview.raw_pose_diagnostic else ("Skeletal" if preview.primary_gameplay else "Skeletal test"))
	if preview.opaque_diagnostic:
		actors_label += " / opaque"
	return ("Playable 3D" if preview.full_screen else "3D inset") + " / " + actors_label

func current_context() -> String:
	var mode := current_mode()
	if not is_instance_valid(host):
		return mode
	var floor_node = host.floor_registry.floors.get(host.viewed_floor)
	var variant: int = floor_node.environment_variant if is_instance_valid(floor_node) else -1
	return "%s | %s | env %d | %s | detailed %s" % [mode, String(host.viewed_floor), variant, "paused" if host.is_paused else "live", str(host.control_preferences.detailed_characters)]

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var now_ms := Time.get_ticks_msec()
	var key := current_context()
	if context != key or last_us == 0:
		context = key
		intervals.clear()
		last_us = now
		warm_until = now_ms + WARMUP_MS
		next_refresh = warm_until + REFRESH_MS
		readout.text = "%s\nWarming up..." % current_mode()
		return
	var frame_ms := float(now - last_us) / 1000.0
	last_us = now
	if now_ms < warm_until:
		return
	if frame_ms > 0.0:
		intervals.append(frame_ms)
		if intervals.size() > WINDOW:
			intervals.pop_front()
	if now_ms < next_refresh or intervals.is_empty():
		return
	next_refresh = now_ms + REFRESH_MS
	var stats := summarize(intervals)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var primitives := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var memory := Performance.get_monitor(Performance.MEMORY_STATIC)
	var video := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
	var physics := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var view_text := "Original"
	var preview = host.live_3d_preview
	if is_instance_valid(preview) and preview.renderer_active():
		var resolution: Vector2i = preview.target.size
		view_text = "%dx%d" % [resolution.x, resolution.y]
	readout.text = "%s • %s\nFPS %.1f | Avg %.1f ms\nP95 %.1f | Max %.1f ms (%d)\nDraws %d | Prims %d\nPhysics %.2f ms | RT %s\nEngine %s | Video %s" % [current_mode(), "PAUSED" if host.is_paused else "LIVE", stats["fps"], stats["mean_ms"], stats["p95_ms"], stats["max_ms"], stats["count"], int(draws), int(primitives), physics, view_text, memory_text(memory), memory_text(video)]
