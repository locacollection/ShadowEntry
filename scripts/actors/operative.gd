extends CharacterBody2D
class_name TacticalOperative

signal route_progress(remaining: Array[Vector2], blocked: bool)
const ARRIVAL_EPSILON := 0.01
@export var turn_speed: float = 8.0
var travel_speed := 0.0

# Shared world scale; preserve the previous tuned gameplay speed in world units.
const WorldScale = preload("res://scripts/world/world_scale.gd")
const WORLD_PIXELS_PER_METER := WorldScale.UNITS_PER_METER
const REFERENCE_WALK_METERS_PER_SECOND := 145.92 / WORLD_PIXELS_PER_METER
const REFERENCE_FOV_DEGREES := 90.0
@export var move_speed: float = REFERENCE_WALK_METERS_PER_SECOND * WORLD_PIXELS_PER_METER
@export_range(10.0, 160.0, 1.0) var facing_fov_degrees: float = REFERENCE_FOV_DEGREES
@export var acceleration: float = 620.0
@export var deceleration: float = 760.0

var facing_direction: Vector2 = Vector2.RIGHT
var facing_locked := false
var selected := true
var floor_id: StringName = &"ground"
var group_selected := false
var group_speed_limit := -1.0
# The default map follows visual scale; legacy fixture retains old spacing.
const GROUP_BODY_SPACING := 34.0
var body_clearance_radius := 12.0
var group_body_spacing := GROUP_BODY_SPACING
var enforce_independent_spacing := false
var cooperative_passing := false
const YIELD_SPEED_FACTOR := 0.55
const MAX_PASS_STEP := 0.35 * WorldScale.UNITS_PER_METER
const PASS_TURN := PI / 7.0
var pass_body_yaw := 0.0
var pass_turn_target := 0.0
var pass_points: Array[Vector2] = []
var pass_resume_index := -1
var pass_no_progress := 0.0
const PASS_TIMEOUT := 2.0
const YIELD_RETRY_SECONDS := 0.20
var yield_retry := 0.0
var yield_peer: TacticalOperative
var yield_origin := Vector2.ZERO
var yield_target := Vector2.ZERO
var yield_direction := Vector2.ZERO
# 0: none, 1: step aside, 2: hold clear, 3: return, 4: passing partner.
var yield_phase := 0


func configure_world_clearance(use_scaled_body: bool) -> void:
	if not use_scaled_body:
		return
	body_clearance_radius = WorldScale.OPERATOR_BODY_RADIUS
	group_body_spacing = WorldScale.OPERATOR_GROUP_SPACING
	enforce_independent_spacing = true
	cooperative_passing = true
	var body_shape := get_node("CollisionShape2D") as CollisionShape2D
	var unique_shape := body_shape.shape.duplicate() as CircleShape2D
	unique_shape.radius = body_clearance_radius
	body_shape.shape = unique_shape

const GroupSpacing = preload("res://scripts/tactical/group_spacing.gd")
const CharacterVisual = preload("res://scripts/rendering/character_visual.gd")
const CharacterGait = preload("res://scripts/rendering/character_gait.gd")
const CompactPose = preload("res://scripts/rendering/compact_pose.gd")
var compact_pose := CompactPose.new()
const CharacterRig = preload("res://scripts/rendering/character_rig.gd")
var character_gait: CharacterGait = CharacterGait.new()
var character_rig: CharacterRig
var legacy_render_suspended := false
var detailed_characters := true
var spacing_blocker: StringName = &""
var spacing_stall_seconds := 0.0
var group_route_ids: Array[int] = []
var group_route_destination := Vector2.ZERO
var execution_paused := false
var slice_pie_enabled := false
var planned_route: Array[Vector2] = []
var active_route: Array[Vector2] = []
var route_index := 0
var route_executing := false
var slice_sweep_remaining := 0.0
var facing_mode := "follow_movement"
var facing_value := Vector2.RIGHT
var active_facing_commands: Dictionary = {}
var pending_waypoint_actions: Array[Dictionary] = []
const ActionSchema = preload("res://scripts/tactical/action_schema.gd")
const ActionStack = preload("res://scripts/tactical/action_stack.gd")
const GroupRouteLinks = preload("res://scripts/tactical/group_route_links.gd")
var waiting_code := -1
var waiting_auto := false
const DEFAULT_LOOK_HOLD := 0.0
# Provisional moving glance time after alignment, independent of stationary hold.
const MOVING_LOOK_DWELL := 0.75
var moving_look_remaining := 0.0
const MAX_LOOK_HOLD := 5.0
var look_hold_remaining := 0.0
var look_hold_total := 0.0
var look_arrived := false


# Render-only wall depth mask. Body and ground indicators remain independent
# canvases; neither can paint through the projected solid wall silhouette.
const OCCLUSION_RECT_LIMIT := 64
const WALL_OCCLUSION_CODE := """
shader_type canvas_item;
uniform int wall_count = 0;
uniform vec4 wall_rects[64];
uniform vec2 optical_origin = vec2(0.0);
uniform float wall_height_ratio = 0.0;
varying vec2 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

bool hit_wall(vec2 ray, vec4 box) {
	// Ray parameter 1 is the ground plane. The cutaway top is 1-h.
	// Intersect the visible ray interval with the actual wall prism footprint.
	float lo = 1.0 - wall_height_ratio;
	float hi = 1.0;
	if (abs(ray.x) < 0.00001) {
		if (optical_origin.x < box.x || optical_origin.x > box.z) {
			return false;
		}
	} else {
		float x0 = (box.x - optical_origin.x) / ray.x;
		float x1 = (box.z - optical_origin.x) / ray.x;
		lo = max(lo, min(x0, x1));
		hi = min(hi, max(x0, x1));
	}
	if (abs(ray.y) < 0.00001) {
		if (optical_origin.y < box.y || optical_origin.y > box.w) {
			return false;
		}
	} else {
		float y0 = (box.y - optical_origin.y) / ray.y;
		float y1 = (box.w - optical_origin.y) / ray.y;
		lo = max(lo, min(y0, y1));
		hi = min(hi, max(y0, y1));
	}
	return lo <= hi;
}

void fragment() {
	if (wall_count > 0 && wall_height_ratio > 0.0 && COLOR.a > 0.001) {
		vec2 ray = world_point - optical_origin;
		for (int i = 0; i < 64; i++) {
			if (i >= wall_count) {
				break;
			}
			if (hit_wall(ray, wall_rects[i])) {
				discard;
			}
		}
	}
}
"""
static var shared_wall_shader: Shader
var visual_floors: Dictionary = {}
var body_visual: Node2D
var wall_mask_material: ShaderMaterial
var last_occlusion_boxes := PackedVector4Array()
var last_occlusion_count := -1


func _ready() -> void:
	body_visual = Node2D.new()
	body_visual.name = "OperatorBodyVisual"
	add_child(body_visual)
	body_visual.draw.connect(draw_style_body)
	# Legacy regression fixtures may instantiate operators without a floor.
	if visual_floors.is_empty():
		return
	if shared_wall_shader == null:
		shared_wall_shader = Shader.new()
		shared_wall_shader.code = WALL_OCCLUSION_CODE
	wall_mask_material = ShaderMaterial.new()
	wall_mask_material.shader = shared_wall_shader
	material = wall_mask_material
	body_visual.material = wall_mask_material


func set_legacy_render_suspended(suspended: bool) -> void:
	if legacy_render_suspended == suspended:
		return
	legacy_render_suspended = suspended
	if is_instance_valid(character_rig):
		if suspended:
			character_rig.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		else:
			character_rig.last_pose.clear()
			character_rig.last_view = Vector3(INF, INF, INF)
			character_rig.update_pose(body_facing(), character_gait, is_visible_in_tree(), compact_pose.amount)
	queue_redraw()
	if is_instance_valid(body_visual):
		body_visual.queue_redraw()


func _process(_delta: float) -> void:
	if legacy_render_suspended or not is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_2d()
	if not is_instance_valid(camera):
		return
	var viewport_size := get_viewport_rect().size
	var optical_origin := TacticalFloor.perspective_camera_origin(camera, viewport_size)
	var ratio := TacticalFloor.perspective_height_ratio(camera.zoom.y, viewport_size.y)
	if is_instance_valid(character_rig) and not visual_floors.is_empty():
		character_rig.update_view(optical_origin, global_position, TacticalFloor.WALL_RENDER_HEIGHT, ratio)
		if is_instance_valid(body_visual):
			body_visual.queue_redraw()
	if not is_instance_valid(wall_mask_material):
		return
	var floor_node: TacticalFloor = visual_floors.get(floor_id) as TacticalFloor
	if not is_instance_valid(floor_node):
		wall_mask_material.set_shader_parameter("wall_count", 0)
		last_occlusion_count = -1
		return
	var factor := 1.0 / (1.0 - ratio)
	# Broad-phase against the projected silhouette. Include the facing fan
	# and focus labels; distant route editing remains on its own UI layer.
	var near_actor := Rect2(global_position - Vector2.ONE * 145.0, Vector2.ONE * 290.0)
	if is_instance_valid(character_rig):
		var body_bounds: Rect2 = character_rig.composite_bounds()
		body_bounds.position += global_position
		near_actor = near_actor.merge(body_bounds)
	var boxes := PackedVector4Array()
	for rect in floor_node.wall_occlusion_rects():
		var top := Rect2(TacticalFloor.project_wall_top(rect.position, optical_origin, factor), rect.size * factor)
		if not rect.merge(top).intersects(near_actor):
			continue
		boxes.append(Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
		if boxes.size() == OCCLUSION_RECT_LIMIT:
			break
	var count := boxes.size()
	boxes.resize(OCCLUSION_RECT_LIMIT)
	if boxes != last_occlusion_boxes or count != last_occlusion_count:
		wall_mask_material.set_shader_parameter("wall_rects", boxes)
		wall_mask_material.set_shader_parameter("wall_count", count)
		last_occlusion_boxes = boxes
		last_occlusion_count = count
	wall_mask_material.set_shader_parameter("optical_origin", optical_origin)
	wall_mask_material.set_shader_parameter("wall_height_ratio", ratio)
	# The detailed rig now tests actual 3D fragment height. Do not apply the
	# floor-plane mask a second time to its composited image.
	if is_instance_valid(body_visual):
		if detailed_characters and is_instance_valid(character_rig) and character_rig.perspective_active:
			_update_character_scene_depth(floor_node, boxes, count, optical_origin, ratio)
			body_visual.material = null
		else:
			body_visual.material = wall_mask_material


# Ground indicators retain their wall-only mask. Character fragments use
# individual solid furniture parts with their true lower and upper heights.
func _update_character_scene_depth(floor_node: TacticalFloor, wall_boxes: PackedVector4Array, wall_count: int, optical_origin: Vector2, ratio: float) -> void:
	var depth_boxes := PackedVector4Array()
	var depth_heights := PackedVector4Array()
	for i in range(wall_count):
		depth_boxes.append(wall_boxes[i])
		depth_heights.append(Vector4(0.0, TacticalFloor.WALL_RENDER_HEIGHT, 0.0, 0.0))
	var body_bounds: Rect2 = character_rig.composite_bounds()
	body_bounds.position += global_position
	var candidates: Array[Dictionary] = []
	for part in floor_node.furniture_depth_boxes():
		var base := Rect2(Vector2(part.position.x, part.position.z), Vector2(part.size.x, part.size.z))
		var bottom_ratio := ratio * part.position.y / TacticalFloor.WALL_RENDER_HEIGHT
		var top_ratio := ratio * part.end.y / TacticalFloor.WALL_RENDER_HEIGHT
		var bottom_scale := 1.0 / maxf(1.0 - bottom_ratio, 0.01)
		var top_scale := 1.0 / maxf(1.0 - top_ratio, 0.01)
		var bottom := Rect2(TacticalFloor.project_wall_top(base.position, optical_origin, bottom_scale), base.size * bottom_scale)
		var top := Rect2(TacticalFloor.project_wall_top(base.position, optical_origin, top_scale), base.size * top_scale)
		var silhouette := bottom.merge(top)
		if not silhouette.intersects(body_bounds):
			continue
		candidates.append({"box": Vector4(base.position.x, base.position.y, base.end.x, base.end.y), "height": Vector4(part.position.y, part.end.y, 0.0, 0.0), "distance": silhouette.get_center().distance_squared_to(body_bounds.get_center())})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	for candidate in candidates:
		if depth_boxes.size() >= CharacterRig.DEPTH_BOX_LIMIT:
			break
		depth_boxes.append(candidate["box"])
		depth_heights.append(candidate["height"])
	character_rig.update_scene_depth(depth_boxes, depth_heights, global_position)


func _clear_spacing_stall() -> void:
	spacing_blocker = &""
	spacing_stall_seconds = 0.0


func set_detailed_characters(enabled: bool) -> void:
	detailed_characters = enabled
	# Headless CI validates state and fallback without allocating GPU viewports.
	if enabled and DisplayServer.get_name() != "headless" and not is_instance_valid(character_rig):
		character_rig = CharacterRig.new()
		add_child(character_rig)
		character_rig.build()
	elif not enabled and is_instance_valid(character_rig):
		character_rig.queue_free()
		character_rig = null
	queue_redraw()
	if is_instance_valid(body_visual):
		body_visual.queue_redraw()


func _physics_process(delta: float) -> void:
	var previous_position := global_position
	_step_simulation(delta)
	if not execution_paused:
		pass_body_yaw = move_toward(pass_body_yaw, pass_turn_target if yield_phase != 0 else 0.0, delta * 3.5)
	character_gait.advance(global_position - previous_position, body_facing(), delta, execution_paused)
	if enforce_independent_spacing and is_visible_in_tree() and not execution_paused:
		compact_pose.advance(CompactPose.obstacle_distance(get_world_2d().direct_space_state, global_position), delta, false)
	if legacy_render_suspended:
		return
	if is_instance_valid(character_rig):
		character_rig.update_pose(body_facing(), character_gait, is_visible_in_tree(), compact_pose.amount)
	if is_visible_in_tree():
		queue_redraw()
		if is_instance_valid(body_visual):
			body_visual.queue_redraw()


func _step_simulation(delta: float) -> void:
	if execution_paused or waiting_code >= 0 or _is_stationary_look() or not route_executing:
		_clear_spacing_stall()
	if execution_paused:
		velocity = Vector2.ZERO
		return
	yield_retry = maxf(0.0, yield_retry - delta)
	if yield_phase != 0:
		_step_peer_yield(delta)
		return
	if waiting_code >= 0:
		velocity = Vector2.ZERO
		travel_speed = 0.0
		_update_facing(Vector2.ZERO, delta)
		queue_redraw()
		return
	if _is_stationary_look():
		velocity = Vector2.ZERO
		travel_speed = 0.0
		_turn_to(facing_value, delta)
		if facing_direction.dot(facing_value) >= 0.9999:
			if not look_arrived:
				look_arrived = true
				facing_direction = facing_value.normalized()
			else:
				look_hold_remaining = maxf(0.0, look_hold_remaining - delta)
			if look_hold_remaining <= 0.00001:
				_finish_stationary_action()
		queue_redraw()
		return
	if route_executing:
		_follow_route(delta)
	elif facing_mode == "look_direction":
		_update_facing(Vector2.ZERO, delta)
		_advance_moving_look(delta)
	elif facing_mode == "look_at_point" or facing_mode == "fixed_direction":
		_update_facing(Vector2.ZERO, delta)
	elif slice_sweep_remaining > 0.0 and not facing_locked:
		var step := minf(slice_sweep_remaining, (PI * 0.5 / 0.65) * delta)
		facing_direction = facing_direction.rotated(step).normalized()
		slice_sweep_remaining -= step
	queue_redraw()


func _remaining_distance() -> float:
	if route_index >= active_route.size():
		return 0.0
	var distance := global_position.distance_to(active_route[route_index])
	for i in range(route_index + 1, active_route.size()):
		distance += active_route[i - 1].distance_to(active_route[i])
	return distance


func effective_move_speed() -> float:
	return minf(move_speed, group_speed_limit) if group_speed_limit >= 0.0 else move_speed


func _collect_group_ids(action: Dictionary) -> void:
	if action.get("mode", "") == "group_sync":
		var code := int(action["value"].x)
		if not group_route_ids.has(code):
			group_route_ids.append(code)
	for queued in action.get("queued", []):
		if queued is Dictionary:
			_collect_group_ids(queued)


func _spacing_limit(direction: Vector2, distance: float) -> Dictionary:
	var limit := distance
	var blocker: TacticalOperative = null
	if group_route_ids.is_empty() and not enforce_independent_spacing:
		return {"distance": limit, "peer": blocker}
	for node in get_parent().get_children():
		if node == self or not node is TacticalOperative:
			continue
		var peer := node as TacticalOperative
		if peer.floor_id != floor_id:
			continue
		if not enforce_independent_spacing and not _has_spacing_link(peer):
			continue
		# Continuous body clearance along this actual movement segment.
		var entry := GroupSpacing.allowed_distance(peer.global_position - global_position, direction, limit, group_body_spacing)
		if entry < limit:
			limit = entry
			blocker = peer
	return {"distance": limit, "peer": blocker}


# A local sidestep is a presentation-independent physical movement. The
# authored route, route index and commands are never edited by this maneuver.
func body_facing() -> Vector2:
	# Presentation-only shoulder/body turn. Authored aim stays unchanged.
	return facing_direction.rotated(pass_body_yaw)


func _local_motion_clear(motion: Vector2) -> bool:
	return _local_motion_clear_from(global_position, motion)


func _local_motion_clear_from(start: Vector2, motion: Vector2, ignored_peer: TacticalOperative = null) -> bool:
	var length := motion.length()
	if length <= ARRIVAL_EPSILON:
		return true
	var probe := global_transform
	probe.origin = start
	if test_move(probe, motion):
		return false
	var direction := motion / length
	for node in get_parent().get_children():
		if node == self or node == ignored_peer or not node is TacticalOperative:
			continue
		var other := node as TacticalOperative
		if other.floor_id != floor_id:
			continue
		var gap := maxf(group_body_spacing, other.group_body_spacing)
		if GroupSpacing.allowed_distance(other.global_position - start, direction, length, gap) < length - ARRIVAL_EPSILON:
			return false
	return true


func _request_peer_yield(requester: TacticalOperative, direction: Vector2) -> bool:
	if not cooperative_passing or yield_phase != 0 or execution_paused or waiting_code >= 0 or _is_stationary_look() or requester.floor_id != floor_id or requester.yield_phase != 0:
		return false
	if _has_spacing_link(requester) or requester._has_spacing_link(self):
		return false
	if route_executing and route_index < active_route.size():
		var own_direction := (active_route[route_index] - global_position).normalized()
		if own_direction.dot(direction) > 0.5:
			return false
	if requester.route_index >= requester.active_route.size():
		return false
	var gap := maxf(group_body_spacing, requester.group_body_spacing)
	var normal := direction.orthogonal().normalized()
	var lateral := (global_position - requester.global_position).dot(normal)
	if lateral < 0.0:
		normal = -normal
	var start := requester.global_position
	# Inspect the actual authored polyline across plain intermediate points.
	# A command node is a hard boundary: it may be reached, never bypassed.
	var lookahead := requester._passing_lookahead(global_position, direction, gap)
	if lookahead.is_empty():
		return false
	var centerline: Array[Vector2] = lookahead["points"]
	var rejoin: Vector2 = centerline.back()
	for side_value in [normal, -normal]:
		var side: Vector2 = side_value
		var needed := gap + 2.0 - (global_position - start).dot(side)
		if needed <= ARRIVAL_EPSILON or needed > MAX_PASS_STEP * 2.0:
			continue
		# Split the clearance, with modest asymmetric alternatives for
		# wall-adjacent actors. Neither actor exceeds the small step cap.
		var min_share := maxf(0.0, needed - MAX_PASS_STEP)
		var max_share := minf(MAX_PASS_STEP, needed)
		for share in [needed * 0.5, min_share, max_share]:
			var giver_amount: float = share
			var motion := side * giver_amount
			var partner_motion := -side * (needed - giver_amount)
			var giver_end := global_position + motion
			if not _local_motion_clear(motion) or not requester._local_motion_clear(partner_motion):
				continue
			var points: Array[Vector2] = [start + partner_motion]
			var previous := points[0]
			var safe := true
			for point in centerline:
				var shifted := point + partner_motion
				if not requester._passing_segment_clear(previous, shifted, self, giver_end, gap):
					safe = false
					break
				points.append(shifted)
				previous = shifted
			if not safe or not requester._passing_segment_clear(previous, rejoin, self, giver_end, gap):
				continue
			points.append(rejoin)
			# Returning to the original spot must also be possible after the
			# requester rejoins. Do not accept a permanently occupied exit.
			if rejoin.distance_to(global_position) < gap + 1.0:
				continue
			yield_origin = global_position
			yield_target = giver_end
			yield_direction = direction
			yield_peer = requester
			yield_phase = 1
			pass_no_progress = 0.0
			pass_turn_target = PASS_TURN * signf(facing_direction.cross(side))
			requester.yield_peer = self
			requester.yield_origin = start
			requester.yield_phase = 4
			requester.pass_points.assign(points)
			requester.pass_resume_index = int(lookahead["index"])
			requester.pass_no_progress = 0.0
			requester.pass_turn_target = PASS_TURN * signf(requester.facing_direction.cross(-side))
			requester._clear_spacing_stall()
			_clear_spacing_stall()
			travel_speed = 0.0
			velocity = Vector2.ZERO
			return true
	return false


func _passing_segment_clear(from: Vector2, to: Vector2, peer: TacticalOperative, predicted_peer: Vector2, gap: float) -> bool:
	var motion := to - from
	var length := motion.length()
	if length <= ARRIVAL_EPSILON:
		return true
	return _local_motion_clear_from(from, motion, peer) and GroupSpacing.allowed_distance(predicted_peer - from, motion / length, length, gap) >= length - ARRIVAL_EPSILON


func _passing_lookahead(blocker: Vector2, direction: Vector2, gap: float) -> Dictionary:
	var points: Array[Vector2] = []
	var previous := global_position
	var walked := 0.0
	var limit := gap * 3.0
	for index in range(route_index, active_route.size()):
		var endpoint := active_route[index]
		var distance := previous.distance_to(endpoint)
		if distance > ARRIVAL_EPSILON:
			# Sample the real path, never a straight chord across a corner.
			var count := maxi(1, ceili(distance / 4.0))
			for sample in range(1, count + 1):
				var ratio := float(sample) / float(count)
				if walked + distance * ratio > limit:
					return {}
				var point := previous.lerp(endpoint, ratio)
				if (point - blocker).dot(direction) > 0.0 and point.distance_to(blocker) >= gap + 2.0:
					points.append(point)
					# Even at an exact node leave it for normal activation.
					return {"points": points, "index": index}
			points.append(endpoint)
			walked += distance
		if active_facing_commands.has(index):
			return {}
		previous = endpoint
	return {}


func _clear_peer_yield() -> void:
	yield_phase = 0
	yield_peer = null
	yield_retry = 0.0
	pass_points.clear()
	pass_resume_index = -1
	pass_no_progress = 0.0
	pass_turn_target = 0.0


func _step_peer_yield(delta: float) -> void:
	_clear_spacing_stall()
	velocity = Vector2.ZERO
	travel_speed = 0.0
	var requester_valid := is_instance_valid(yield_peer) and yield_peer.floor_id == floor_id
	if yield_phase == 4:
		if pass_points.is_empty():
			_clear_peer_yield()
			return
		if not requester_valid or yield_peer.yield_peer != self:
			_abort_passing()
			return
		# Crossing begins only after both lateral steps finish. For a
		# multi-node route, the first point is the initial side step.
		if yield_peer.yield_phase == 1 and global_position.distance_to(pass_points[0]) <= ARRIVAL_EPSILON:
			pass_no_progress += delta
			if pass_no_progress >= PASS_TIMEOUT:
				_abort_passing()
			return
		var before := global_position
		var arrived := _move_pass_step(pass_points[0], delta, YIELD_SPEED_FACTOR if pass_points.size() == 1 or yield_peer.yield_phase == 1 else 1.0)
		if arrived:
			# Do not start the crossing while the giver is still stepping.
			if yield_peer.yield_phase == 1:
				return
			pass_points.pop_front()
			pass_no_progress = 0.0
			if pass_points.is_empty():
				route_index = pass_resume_index
				_clear_peer_yield()
				route_progress.emit(_remaining_points(), false)
		elif global_position.distance_to(before) > ARRIVAL_EPSILON:
			pass_no_progress = 0.0
		else:
			pass_no_progress += delta
			if pass_no_progress >= PASS_TIMEOUT:
				_abort_passing()
		return
	var passed := not requester_valid
	if requester_valid:
		passed = yield_peer.yield_phase != 4 or yield_peer.yield_peer != self
	if yield_phase == 2:
		if not passed:
			return
		if not _local_motion_clear(yield_origin - global_position):
			pass_no_progress += delta
			if pass_no_progress >= PASS_TIMEOUT:
				_abort_passing()
			return
		pass_no_progress = 0.0
		yield_phase = 3
	var goal := yield_target if yield_phase == 1 else yield_origin
	var before := global_position
	if _move_pass_step(goal, delta, YIELD_SPEED_FACTOR):
		pass_no_progress = 0.0
		if yield_phase == 1:
			yield_phase = 2
		else:
			_clear_peer_yield()
	elif global_position.distance_to(before) > ARRIVAL_EPSILON:
		pass_no_progress = 0.0
	else:
		pass_no_progress += delta
		if pass_no_progress >= PASS_TIMEOUT:
			_abort_passing()


func _abort_passing() -> void:
	# Recover normal execution from the actual safe position, never teleport.
	# A blocked original segment will use the usual collision feedback.
	_clear_peer_yield()
	yield_retry = 0.8
	_clear_spacing_stall()
	if route_executing:
		route_progress.emit(_remaining_points(), false)


func _move_pass_step(goal: Vector2, delta: float, speed_factor: float) -> bool:
	var offset := goal - global_position
	var distance := offset.length()
	if distance <= ARRIVAL_EPSILON:
		return true
	var motion := offset.normalized() * minf(distance, move_speed * speed_factor * delta)
	if not _local_motion_clear(motion):
		return false
	var before := global_position
	move_and_collide(motion)
	velocity = (global_position - before) / maxf(delta, 0.00001)
	_update_facing(Vector2.ZERO, delta)
	return global_position.distance_to(goal) <= ARRIVAL_EPSILON


func _has_spacing_link(peer: TacticalOperative) -> bool:
	for code in group_route_ids:
		if peer.group_route_ids.has(code) and (peer.waiting_code == code or (not has_pending_gate(code) and not peer.has_pending_gate(code))):
			return true
	return false


func _try_spaced_arrival(peer: TacticalOperative) -> bool:
	if peer == null or not _has_spacing_link(peer):
		return false
	# Count a connected character waiting immediately behind the occupied
	# join as arrived, but retain the remaining geometric path for movement.
	if peer.waiting_code >= 8 and group_route_ids.has(peer.waiting_code):
		var walked := 0.0
		var previous := global_position
		for i in range(route_index, active_route.size()):
			walked += previous.distance_to(active_route[i])
			previous = active_route[i]
			if walked > group_body_spacing * 2.0:
				break
			var action: Dictionary = active_facing_commands.get(i, {})
			if action.get("mode", "") == "group_sync" and int(action["value"].x) == peer.waiting_code:
				_activate_waypoint(i)
				return true
			if not action.is_empty():
				break
	# A completed peer occupies the common endpoint. Stop behind it,
	# preserving any remaining personal endpoint command.
	if not peer.route_executing and peer.waiting_code < 0 and peer.group_route_destination.distance_to(group_route_destination) < 0.1 and _remaining_distance() <= group_body_spacing * float(get_parent().get_child_count()):
		for i in range(route_index, active_route.size() - 1):
			if active_facing_commands.has(i):
				return false
		var last := active_route.size() - 1
		_activate_waypoint(last)
		route_index = active_route.size()
		return true
	return false


func _follow_route(delta: float) -> void:
	if route_index >= active_route.size():
		_complete_route()
		return
	var remaining := _remaining_distance()
	var desired_speed := minf(effective_move_speed(), sqrt(2.0 * deceleration * remaining))
	travel_speed = move_toward(travel_speed, desired_speed, (acceleration if desired_speed > travel_speed else deceleration) * delta)
	var budget := travel_speed * delta
	var direction := Vector2.ZERO
	var position_before := global_position
	var stalled_on: TacticalOperative = null
	# Spend distance along each validated segment, not along an interpolated
	# velocity vector that could cut through a corner. Carry unused distance
	# through intermediate points in the same physics tick.
	while route_index < active_route.size():
		var offset := active_route[route_index] - global_position
		var distance := offset.length()
		if distance <= ARRIVAL_EPSILON:
			_activate_waypoint(route_index)
			route_index += 1
			if _is_stationary_look() or waiting_code >= 0:
				break
			continue
		if budget <= 0.00001:
			break
		direction = offset / distance
		var requested := minf(budget, distance)
		var spacing := _spacing_limit(direction, requested)
		var step: float = spacing["distance"]
		var spacing_blocked := spacing["peer"] != null
		var collision := move_and_collide(direction * step) if step > 0.00001 else null
		if collision != null:
			_clear_spacing_stall()
			route_executing = false
			travel_speed = 0.0
			velocity = Vector2.ZERO
			route_progress.emit(_remaining_points(), true)
			return
		budget -= step
		if spacing_blocked:
			# Yielding is normal group movement, not a wall collision.
			travel_speed = 0.0
			velocity = Vector2.ZERO
			var peer: TacticalOperative = spacing["peer"]
			# Independent actors yield even when their blocker is stationary.
			# A stationary peer is not a wall: keep route index and commands
			# intact, retry the same swept segment on the next physics tick.
			# Only linked group endpoints can use spaced-arrival semantics.
			if not _try_spaced_arrival(peer):
				if cooperative_passing and yield_retry <= 0.0 and not _has_spacing_link(peer):
					yield_retry = YIELD_RETRY_SECONDS
					peer._request_peer_yield(self, direction)
				stalled_on = peer
			break
		if step >= distance - ARRIVAL_EPSILON:
			_activate_waypoint(route_index)
			route_index += 1
			if _is_stationary_look() or waiting_code >= 0:
				break
		else:
			break
	# Only sustained zero-progress spacing blocks are relevant. A follower
	# advancing in short steps or entering an intentional wait is not stalled.
	if stalled_on != null and global_position.distance_to(position_before) <= ARRIVAL_EPSILON and waiting_code < 0 and not _is_stationary_look():
		if spacing_blocker != stalled_on.name:
			_clear_spacing_stall()
			spacing_blocker = stalled_on.name
		spacing_stall_seconds += delta
	else:
		_clear_spacing_stall()
	_update_facing(direction, delta)
	if _is_stationary_look() or waiting_code >= 0:
		travel_speed = 0.0
		velocity = Vector2.ZERO
		route_progress.emit(_remaining_points(), false)
		return
	_advance_moving_look(delta)
	if route_index >= active_route.size():
		_complete_route()
	else:
		velocity = direction * travel_speed
		route_progress.emit(_remaining_points(), false)


func _is_stationary_look() -> bool:
	return facing_mode == "look_direction" and look_hold_total > 0.0


func _advance_moving_look(delta: float) -> void:
	if facing_mode != "look_direction" or _is_stationary_look():
		return
	if facing_direction.dot(facing_value) < 0.9999:
		return
	if not look_arrived:
		look_arrived = true
		facing_direction = facing_value.normalized()
		return
	moving_look_remaining = maxf(0.0, moving_look_remaining - delta)
	if moving_look_remaining <= 0.00001:
		facing_mode = "follow_movement"
		look_arrived = false


func _turn_to(direction: Vector2, delta: float) -> void:
	if direction.length_squared() > 0.000001:
		facing_direction = Vector2.from_angle(rotate_toward(facing_direction.angle(), direction.angle(), turn_speed * delta))


func _update_facing(direction: Vector2, delta: float) -> void:
	match facing_mode:
		"fixed_direction", "look_direction":
			_turn_to(facing_value, delta)
		"look_at_point":
			_turn_to(facing_value - global_position, delta)
		_:
			if not facing_locked:
				_turn_to(direction, delta)


func _activate_waypoint(index: int) -> void:
	if not active_facing_commands.has(index):
		return
	var command: Dictionary = active_facing_commands[index]
	active_facing_commands.erase(index)
	pending_waypoint_actions = ActionStack.queue_of(command)
	_start_waypoint_action(command)


func _finish_stationary_action() -> void:
	if not pending_waypoint_actions.is_empty():
		var next: Dictionary = pending_waypoint_actions.pop_front()
		_start_waypoint_action(next)
	else:
		facing_mode = "follow_movement"
		look_arrived = false
		look_hold_total = 0.0
		look_hold_remaining = 0.0
	if waiting_code < 0 and not _is_stationary_look() and route_executing and route_index >= active_route.size():
		_complete_route()


func _start_waypoint_action(command: Dictionary) -> void:
	var mode := str(command["mode"])
	if ActionSchema.is_gate(mode):
		waiting_code = int(command["value"].x)
		waiting_auto = ActionSchema.is_automatic(mode)
		travel_speed = 0.0
		velocity = Vector2.ZERO
		# A wait is separate from aim state; do not erase persistent focus.
		if _is_stationary_look():
			facing_mode = "follow_movement"
			look_hold_total = 0.0
			look_hold_remaining = 0.0
		return
	facing_mode = mode
	facing_value = command["value"]
	facing_locked = false
	slice_pie_enabled = false
	slice_sweep_remaining = 0.0
	look_arrived = false
	look_hold_remaining = 0.0
	look_hold_total = 0.0
	moving_look_remaining = 0.0
	if facing_mode == "look_direction":
		look_hold_total = clampf(float(command.get("duration", DEFAULT_LOOK_HOLD)), 0.0, MAX_LOOK_HOLD)
		look_hold_remaining = look_hold_total
		if look_hold_total > 0.0:
			travel_speed = 0.0
		else:
			moving_look_remaining = MOVING_LOOK_DWELL


func has_pending_gate(code: int) -> bool:
	if waiting_code == code:
		return true
	for action in active_facing_commands.values():
		if ActionSchema.contains_gate(action, code):
			return true
	for action in pending_waypoint_actions:
		if ActionSchema.contains_gate(action, code):
			return true
	return false


func release_gate(code: int) -> bool:
	if execution_paused or waiting_code != code:
		return false
	waiting_code = -1
	waiting_auto = false
	if not pending_waypoint_actions.is_empty():
		var next: Dictionary = pending_waypoint_actions.pop_front()
		_start_waypoint_action(next)
	if waiting_code < 0 and not _is_stationary_look() and route_executing and route_index >= active_route.size():
		_complete_route()
	queue_redraw()
	return true


func get_look_hold_remaining() -> float:
	return look_hold_remaining


func remaining_facing_commands() -> Dictionary:
	var result := {}
	for key in active_facing_commands:
		var index: int = int(key)
		if index >= route_index:
			result[index - route_index + 1] = active_facing_commands[key].duplicate(true)
	return result


func _remaining_points() -> Array[Vector2]:
	var points: Array[Vector2] = [global_position]
	for i in range(route_index, active_route.size()):
		points.append(active_route[i])
	return points


func _complete_route() -> void:
	_clear_spacing_stall()
	route_executing = false
	travel_speed = 0.0
	velocity = Vector2.ZERO
	active_route.clear()
	active_facing_commands.clear()
	pending_waypoint_actions.clear()
	planned_route.clear()
	route_index = 0
	if slice_pie_enabled and not facing_locked:
		slice_sweep_remaining = PI * 0.5
	var empty: Array[Vector2] = []
	route_progress.emit(empty, false)


func set_planned_route(points: Array[Vector2]) -> void:
	planned_route = points.duplicate()
	queue_redraw()


func can_preserve_active_action(points: Array[Vector2], commands: Dictionary = {}, cancel_active: bool = false) -> bool:
	# An explicit current-position command replaces the consumed action.
	return not cancel_active and not commands.has(0) and (waiting_code >= 0 or _is_stationary_look()) and GroupRouteLinks.same_polyline(_remaining_points(), points)


func can_preserve_group_wait(points: Array[Vector2], commands: Dictionary = {}, cancel_active: bool = false) -> bool:
	return waiting_code >= 8 and can_preserve_active_action(points, commands, cancel_active)


func has_active_queue_gate(code: int) -> bool:
	if waiting_code == code:
		return true
	for action in pending_waypoint_actions:
		if ActionSchema.contains_gate(action, code):
			return true
	return false


func _cancel_finite_action() -> void:
	waiting_code = -1
	waiting_auto = false
	pending_waypoint_actions.clear()
	if _is_stationary_look():
		facing_mode = "follow_movement"
		look_hold_remaining = 0.0
		look_hold_total = 0.0
		look_arrived = false
		moving_look_remaining = 0.0


func assign_route(points: Array[Vector2], commands: Dictionary = {}, preserve_speed: bool = false, cancel_active: bool = false) -> void:
	_clear_peer_yield()
	_clear_spacing_stall()
	# A matching endpoint is not proof that a replanned route remains shared.
	# Preserve already-consumed joins only for an unchanged remaining path.
	var retained: Array[int] = []
	if not cancel_active and route_executing and GroupRouteLinks.same_polyline(_remaining_points(), points):
		for code in group_route_ids:
			if not has_pending_gate(code):
				retained.append(code)
	var keep_action := can_preserve_active_action(points, commands, cancel_active)
	if keep_action:
		if waiting_code >= 8 and not retained.has(waiting_code):
			retained.append(waiting_code)
	else:
		_cancel_finite_action()
	group_route_ids = retained
	if not points.is_empty():
		group_route_destination = points.back()
	for action in commands.values():
		if action is Dictionary:
			_collect_group_ids(action)
	active_route = points.duplicate()
	active_facing_commands = commands.duplicate(true)
	if not preserve_speed:
		travel_speed = 0.0
		velocity = Vector2.ZERO
	slice_sweep_remaining = 0.0
	route_index = 1
	route_executing = active_route.size() > 1 or keep_action
	if not keep_action:
		_activate_waypoint(0)
	# A finite command at the current position still needs a completion
	# event, even if the plan contains no movement segment.
	route_executing = route_executing or waiting_code >= 0 or _is_stationary_look()
	queue_redraw()


func set_execution_paused(paused: bool) -> void:
	_clear_spacing_stall()
	execution_paused = paused
	if paused:
		velocity = Vector2.ZERO
		travel_speed = 0.0


func set_facing_locked(enabled: bool) -> void:
	facing_locked = enabled
	queue_redraw()


func set_slice_pie_enabled(enabled: bool) -> void:
	slice_pie_enabled = enabled
	queue_redraw()


# Active focus belongs to the executor, never to the remaining waypoint list.
# Keep the desired world target and the actual interpolated facing distinct.
func get_active_focus_indicator() -> Dictionary:
	if facing_mode not in ["look_at_point", "fixed_direction", "look_direction"]:
		return {}
	var direction := facing_direction.normalized()
	var origin := global_position
	var target := facing_value if facing_mode == "look_at_point" else origin + facing_value.normalized() * 96.0
	return {"mode": facing_mode, "origin": origin, "target": target,
		"actual_direction": direction, "actual_tip": origin + direction * 76.0,
		"selected": selected, "hold_remaining": look_hold_remaining}


func _draw_active_focus(focus: Dictionary) -> void:
	var target_world: Vector2 = focus["target"]
	var target := to_local(target_world)
	var actual_tip_world: Vector2 = focus["actual_tip"]
	var actual_tip := to_local(actual_tip_world)
	var direction := actual_tip.normalized()
	var mode: String = focus["mode"]
	var color := Color(0.83, 0.74, 1.0, 1.0)
	var caption := "PIE • ACTIVE"
	if mode == "fixed_direction":
		color = Color(0.47, 0.90, 0.80, 1.0)
		caption = "FIXED • ACTIVE"
	elif mode == "look_direction":
		color = Color(0.99, 0.83, 0.46, 1.0)
		caption = "HOLD • ACTIVE" if _is_stationary_look() else "LOOK • ACTIVE"
	var ink := Color(0.08, 0.13, 0.12, 0.95)
	if not selected:
		color.a = 0.65
		ink.a = 0.70
	var target_distance := target.length()
	# Dashed line tracks the commanded world point; its start follows the actor.
	if target_distance > CharacterVisual.SELECTION_RADIUS + 1.0:
		var line_start := target.normalized() * CharacterVisual.SELECTION_RADIUS
		draw_dashed_line(line_start, target, ink, 4.5, 8.0, true)
		draw_dashed_line(line_start, target, color, 2.0, 8.0, true)
	if mode == "look_at_point":
		draw_circle(target, 8.5, ink, true, -1, true)
		draw_arc(target, 7.0, 0.0, TAU, 24, color, 2.0, true)
		draw_line(target - Vector2(11, 0), target + Vector2(11, 0), color, 1.5, true)
		draw_line(target - Vector2(0, 11), target + Vector2(0, 11), color, 1.5, true)
	# Solid short arrow shows actual current facing, including smooth rotation.
	var heading_color := Color(0.98, 0.96, 0.86, color.a)
	if direction.length_squared() > 0.000001:
		draw_line(direction * CharacterVisual.SELECTION_RADIUS, actual_tip, ink, 5.0, true)
		draw_line(direction * CharacterVisual.SELECTION_RADIUS, actual_tip, heading_color, 2.5, true)
		draw_colored_polygon(PackedVector2Array([actual_tip, actual_tip - direction.rotated(0.55) * 11.0, actual_tip - direction.rotated(-0.55) * 11.0]), heading_color)
	if selected:
		var font := ThemeDB.fallback_font
		var label_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var label_pos := Vector2(-label_width * 0.5 - 6.0, CharacterVisual.GROUP_RADIUS + 8.0)
		draw_rect(Rect2(label_pos, Vector2(label_width + 12.0, 21.0)), ink)
		draw_string(font, label_pos + Vector2(6, 15), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)


func _draw() -> void:
	if legacy_render_suspended:
		return
	var direction := facing_direction.normalized()
	var active_focus := get_active_focus_indicator()
	var angle := direction.angle()
	# A direction-only overlay, not an enemy visibility calculation.
	var cone_color := Color(0.90, 0.78, 0.42, 0.16)
	var outline := Color(0.92, 0.80, 0.49, 0.54)
	if selected:
		var fan := PackedVector2Array([Vector2.ZERO])
		var radius := 104.0
		var half_angle := deg_to_rad(facing_fov_degrees * 0.5)
		for i in range(25):
			fan.append(Vector2.from_angle(angle - half_angle + 2.0 * half_angle * float(i) / 24.0) * radius)
		draw_colored_polygon(fan, cone_color)
		draw_arc(Vector2.ZERO, radius, angle - half_angle, angle + half_angle, 24, outline, 1.0, true)
		draw_line(Vector2.ZERO, fan[1], outline, 1.0, true)
		draw_line(Vector2.ZERO, fan[fan.size() - 1], outline, 1.0, true)
		if active_focus.is_empty():
			draw_line(direction * CharacterVisual.SELECTION_RADIUS, direction * 96.0, Color(0.94, 0.84, 0.55, 0.45), 1.0, true)
		draw_arc(Vector2.ZERO, CharacterVisual.SELECTION_RADIUS, 0.0, TAU, 48, Color(0.36, 0.86, 0.68), 2.0, true)
	if group_selected:
		draw_arc(Vector2.ZERO, CharacterVisual.GROUP_RADIUS, 0.0, TAU, 40, Color(0.59, 0.76, 1.0, 0.85), 1.8, true)
	if not is_instance_valid(body_visual):
		draw_style_body()
	elif detailed_characters and is_instance_valid(character_rig) and character_rig.perspective_active:
		# Ground shadow belongs to the ground-masked indicator canvas.
		CharacterVisual.draw_shadow(self)
	if not active_focus.is_empty():
		_draw_active_focus(active_focus)
	if waiting_code >= 0:
		var label := "JOIN WAIT" if waiting_code >= 8 else (("SYNC " if waiting_auto else "WAIT ") + ActionSchema.CODES.substr(waiting_code, 1))
		draw_circle(Vector2(0, -55), 16.0, Color(0.08, 0.13, 0.12, 0.94))
		draw_string(ThemeDB.fallback_font, Vector2(-23, -52), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.65, 0.83, 1.0))
	if facing_mode == "look_direction" and look_arrived and look_hold_total > 0.0:
		draw_arc(Vector2.ZERO, CharacterVisual.GROUP_RADIUS + 1.0, -PI * 0.5, -PI * 0.5 + TAU * look_hold_remaining / look_hold_total, 32, Color(1.0, 0.80, 0.37), 3.0, true)
		draw_string(ThemeDB.fallback_font, Vector2(-16, -50), "%.1fs" % look_hold_remaining, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.87, 0.60))


func draw_style_body() -> void:
	if legacy_render_suspended:
		return
	var canvas: Node2D = body_visual if is_instance_valid(body_visual) else self
	if detailed_characters and is_instance_valid(character_rig):
		var texture := character_rig.texture()
		if texture != null:
			if not character_rig.perspective_active or not is_instance_valid(body_visual):
				CharacterVisual.draw_shadow(canvas)
			canvas.draw_texture_rect(texture, character_rig.composite_bounds(), false)
			return
	CharacterVisual.draw_body(canvas, body_facing(), body_facing(), character_gait, compact_pose.amount)
