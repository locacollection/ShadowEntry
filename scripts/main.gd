extends Node2D

const COLS := 24
const ROWS := 14
const CELL := 36.0
const ORIGIN := Vector2(240, 112)
const SPEED := 150.0

var astar := AStarGrid2D.new()
var current_floor := 0
var selected := 0
var mode := "MOVE"
var pending_mode := ""
var pending_destination := Vector2.ZERO
var paused := false
var queue: Array[Dictionary] = []
var walls_by_floor: Array = []
var officers: Array[Dictionary] = []
var status_label: Label
var mode_label: Label
var queue_label: Label
var floor_button: Button
var pause_button: Button
var drawing_waypath := false
var drag_points: Array[Vector2] = []
var drag_officer := -1
var drag_start_index := -1
var drag_origin := Vector2.ZERO
var drag_has_moved := false
var drawn_route_blocked_by_wall := false
var selected_node_officer := -1
var selected_node_index := -1
var node_panel: Panel
var node_label: Label
var tactical_camera: Camera2D
var active_touches: Dictionary = {}
var gesture_last_midpoint := Vector2.ZERO
var gesture_last_distance := 0.0

func _ready() -> void:
    tactical_camera = Camera2D.new()
    tactical_camera.name = "TacticalCamera"
    tactical_camera.position = ORIGIN + Vector2(COLS, ROWS) * CELL * 0.5
    tactical_camera.zoom = Vector2.ONE
    add_child(tactical_camera)
    tactical_camera.make_current()
    _build_maps()
    _configure_navigation()
    _spawn_officers()
    _build_ui()
    queue_redraw()

func _build_maps() -> void:
    var lower: Array[Vector2i] = []
    for x in range(COLS):
        lower.append(Vector2i(x, 0))
        lower.append(Vector2i(x, ROWS - 1))
    for y in range(ROWS):
        lower.append(Vector2i(0, y))
        lower.append(Vector2i(COLS - 1, y))
    for y in range(1, 6):
        lower.append(Vector2i(8, y))
    for x in range(8, 15):
        lower.append(Vector2i(x, 5))
    for y in range(5, 11):
        lower.append(Vector2i(15, y))
    for x in range(3, 8):
        lower.append(Vector2i(x, 9))
    for gap in [Vector2i(8, 3), Vector2i(11, 5), Vector2i(15, 8), Vector2i(5, 9)]:
        lower.erase(gap)

    var upper: Array[Vector2i] = []
    for x in range(COLS):
        upper.append(Vector2i(x, 0))
        upper.append(Vector2i(x, ROWS - 1))
    for y in range(ROWS):
        upper.append(Vector2i(0, y))
        upper.append(Vector2i(COLS - 1, y))
    for x in range(4, 12):
        upper.append(Vector2i(x, 4))
    for y in range(4, 11):
        upper.append(Vector2i(11, y))
    for x in range(11, 20):
        upper.append(Vector2i(x, 10))
    for gap in [Vector2i(7, 4), Vector2i(11, 7), Vector2i(16, 10)]:
        upper.erase(gap)
    walls_by_floor = [lower, upper]

func _configure_navigation() -> void:
    astar.region = Rect2i(0, 0, COLS, ROWS)
    astar.cell_size = Vector2.ONE * CELL
    astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
    astar.update()
    _apply_floor_walls()

func _apply_floor_walls() -> void:
    astar.clear()
    astar.region = Rect2i(0, 0, COLS, ROWS)
    astar.cell_size = Vector2.ONE * CELL
    astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
    astar.update()
    for cell in walls_by_floor[current_floor]:
        astar.set_point_solid(cell, true)

func _spawn_officers() -> void:
    officers = [
        _make_officer("A", Vector2i(3, 3), Color(0.25, 0.62, 0.82)),
        _make_officer("B", Vector2i(4, 3), Color(0.32, 0.72, 0.53)),
        _make_officer("C", Vector2i(3, 4), Color(0.82, 0.62, 0.30))
    ]

func _make_officer(tag: String, cell: Vector2i, tint: Color) -> Dictionary:
    return {"tag": tag, "floor": 0, "pos": _cell_center(cell), "path": [], "path_index": 0, "facing": Vector2.RIGHT, "look_point": Vector2.ZERO, "look_mode": "MOVE", "tint": tint, "busy": false, "nodes": [], "crouched": false, "speed_multiplier": 1.0, "waiting_code": ""}

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(root)

    var header := _make_panel(root, Vector2(12, 10), Vector2(1256, 82), Color(0.055, 0.075, 0.085, 0.98))
    var title := Label.new()
    title.text = "SHADOW ENTRY"
    title.position = Vector2(18, 8)
    title.add_theme_font_size_override("font_size", 24)
    title.add_theme_color_override("font_color", Color(0.88, 0.92, 0.91))
    header.add_child(title)
    var subtitle := Label.new()
    subtitle.text = "TACTICAL OPERATIONS  /  TRAINING FACILITY"
    subtitle.position = Vector2(20, 42)
    subtitle.add_theme_font_size_override("font_size", 11)
    subtitle.add_theme_color_override("font_color", Color(0.48, 0.65, 0.66))
    header.add_child(subtitle)

    mode_label = Label.new()
    mode_label.position = Vector2(390, 17)
    mode_label.size = Vector2(390, 24)
    mode_label.add_theme_font_size_override("font_size", 15)
    mode_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.86))
    header.add_child(mode_label)

    queue_label = Label.new()
    queue_label.position = Vector2(390, 43)
    queue_label.size = Vector2(390, 22)
    queue_label.add_theme_font_size_override("font_size", 12)
    queue_label.add_theme_color_override("font_color", Color(0.55, 0.69, 0.68))
    header.add_child(queue_label)

    floor_button = _make_button(header, "FLOOR 1", Vector2(900, 15), Vector2(112, 48), _switch_floor)
    pause_button = _make_button(header, "PAUSE", Vector2(1020, 15), Vector2(104, 48), _toggle_pause)
    pause_button.name = "PauseButton"

    var roster := _make_panel(root, Vector2(12, 104), Vector2(210, 510), Color(0.065, 0.085, 0.09, 0.96))
    var roster_title := Label.new()
    roster_title.text = "SQUAD"
    roster_title.position = Vector2(14, 12)
    roster_title.add_theme_font_size_override("font_size", 16)
    roster_title.add_theme_color_override("font_color", Color(0.82, 0.88, 0.84))
    roster.add_child(roster_title)
    var roster_hint := Label.new()
    roster_hint.text = "SELECT OPERATOR"
    roster_hint.position = Vector2(14, 36)
    roster_hint.add_theme_font_size_override("font_size", 10)
    roster_hint.add_theme_color_override("font_color", Color(0.45, 0.61, 0.60))
    roster.add_child(roster_hint)
    var roster_list := VBoxContainer.new()
    roster_list.name = "RosterList"
    roster_list.position = Vector2(10, 68)
    roster_list.size = Vector2(190, 180)
    roster_list.add_theme_constant_override("separation", 8)
    roster.add_child(roster_list)
    for i in range(officers.size()):
        var officer_index := i
        var officer: Dictionary = officers[i]
        var roster_button := Button.new()
        roster_button.text = "  %s     %s" % [str(officer["tag"]), "ACTIVE" if officer["busy"] else "READY"]
        roster_button.custom_minimum_size = Vector2(184, 48)
        roster_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        roster_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
        roster_button.add_theme_font_size_override("font_size", 14)
        roster_button.add_theme_color_override("font_color", officer["tint"])
        roster_button.pressed.connect(func(): _select_officer(officer_index))
        roster_list.add_child(roster_button)

    var roster_note := Label.new()
    roster_note.text = "Tap an operator to select.\nDrag from the operator to draw a route."
    roster_note.position = Vector2(14, 270)
    roster_note.size = Vector2(180, 64)
    roster_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    roster_note.add_theme_font_size_override("font_size", 11)
    roster_note.add_theme_color_override("font_color", Color(0.55, 0.66, 0.65))
    roster.add_child(roster_note)

    var inspector := _make_panel(root, Vector2(1114, 104), Vector2(154, 510), Color(0.065, 0.085, 0.09, 0.96))
    var inspector_title := Label.new()
    inspector_title.text = "COMMAND"
    inspector_title.position = Vector2(12, 12)
    inspector_title.add_theme_font_size_override("font_size", 15)
    inspector_title.add_theme_color_override("font_color", Color(0.82, 0.88, 0.84))
    inspector.add_child(inspector_title)
    var selected_info := Label.new()
    selected_info.name = "SelectedInfo"
    selected_info.position = Vector2(12, 42)
    selected_info.size = Vector2(130, 58)
    selected_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    selected_info.add_theme_font_size_override("font_size", 11)
    selected_info.add_theme_color_override("font_color", Color(0.58, 0.72, 0.69))
    inspector.add_child(selected_info)
    _make_button(inspector, "MOVE", Vector2(10, 112), Vector2(132, 38), func(): _set_mode("MOVE"))
    _make_button(inspector, "SLICE PIE", Vector2(10, 156), Vector2(132, 38), func(): _set_mode("SLICE"))
    _make_button(inspector, "FIXED FACING", Vector2(10, 200), Vector2(132, 38), func(): _set_mode("FIXED"))
    _make_button(inspector, "FACE", Vector2(10, 244), Vector2(132, 38), func(): _set_mode("FACE"))
    _make_button(inspector, "HOLD", Vector2(10, 288), Vector2(132, 38), _hold_selected)
    _make_button(inspector, "STAIRS", Vector2(10, 332), Vector2(132, 38), _use_stairs)

    var footer := _make_panel(root, Vector2(12, 624), Vector2(1256, 84), Color(0.055, 0.075, 0.085, 0.98))
    var footer_hint := Label.new()
    footer_hint.text = "TACTICAL PLANNING"
    footer_hint.position = Vector2(16, 10)
    footer_hint.add_theme_font_size_override("font_size", 11)
    footer_hint.add_theme_color_override("font_color", Color(0.48, 0.65, 0.66))
    footer.add_child(footer_hint)
    var control_hint := Label.new()
    control_hint.text = "Drag operator/path to draw or edit  •  Tap path to add waypoint  •  Select waypoint for actions"
    control_hint.position = Vector2(16, 34)
    control_hint.size = Vector2(900, 28)
    control_hint.add_theme_font_size_override("font_size", 12)
    control_hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.79))
    footer.add_child(control_hint)
    status_label = Label.new()
    status_label.position = Vector2(930, 16)
    status_label.size = Vector2(300, 54)
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_font_size_override("font_size", 11)
    status_label.add_theme_color_override("font_color", Color(0.91, 0.79, 0.43))
    footer.add_child(status_label)

    _build_node_panel(root)
    _refresh_ui()

func _make_panel(parent: Control, panel_position: Vector2, panel_size: Vector2, panel_color: Color) -> Panel:
    var panel := Panel.new()
    panel.position = panel_position
    panel.size = panel_size
    var style := StyleBoxFlat.new()
    style.bg_color = panel_color
    style.border_color = Color(0.20, 0.31, 0.31, 0.95)
    style.set_border_width_all(1)
    style.set_corner_radius_all(7)
    style.content_margin_left = 4
    style.content_margin_right = 4
    style.content_margin_top = 4
    style.content_margin_bottom = 4
    panel.add_theme_stylebox_override("panel", style)
    parent.add_child(panel)
    return panel

func _make_button(parent: Control, caption: String, button_position: Vector2, button_size: Vector2, action: Callable) -> Button:
    var button := Button.new()
    button.text = caption
    button.position = button_position
    button.size = button_size
    button.custom_minimum_size = button_size
    button.add_theme_font_size_override("font_size", 12)
    var normal := StyleBoxFlat.new()
    normal.bg_color = Color(0.12, 0.18, 0.19)
    normal.border_color = Color(0.27, 0.39, 0.38)
    normal.set_border_width_all(1)
    normal.set_corner_radius_all(5)
    var hover := StyleBoxFlat.new()
    hover.bg_color = Color(0.18, 0.28, 0.28)
    hover.border_color = Color(0.43, 0.63, 0.58)
    hover.set_border_width_all(1)
    hover.set_corner_radius_all(5)
    button.add_theme_stylebox_override("normal", normal)
    button.add_theme_stylebox_override("hover", hover)
    button.add_theme_stylebox_override("pressed", hover)
    button.add_theme_color_override("font_color", Color(0.86, 0.91, 0.88))
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _build_node_panel(root: Control) -> void:
    node_panel = _make_panel(root, Vector2(1114, 104), Vector2(154, 510), Color(0.10, 0.13, 0.13, 0.99))
    node_panel.visible = false
    var panel_title := Label.new()
    panel_title.text = "WAYPOINT"
    panel_title.position = Vector2(12, 12)
    panel_title.add_theme_font_size_override("font_size", 15)
    panel_title.add_theme_color_override("font_color", Color(0.82, 0.88, 0.84))
    node_panel.add_child(panel_title)
    node_label = Label.new()
    node_label.position = Vector2(12, 42)
    node_label.size = Vector2(130, 44)
    node_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    node_label.add_theme_font_size_override("font_size", 11)
    node_label.add_theme_color_override("font_color", Color(0.83, 0.77, 0.48))
    node_panel.add_child(node_label)
    _make_button(node_panel, "WAIT", Vector2(10, 88), Vector2(132, 30), func(): _set_node_action("WAIT"))
    _make_button(node_panel, "CROUCH", Vector2(10, 122), Vector2(132, 30), func(): _set_node_action("CROUCH"))
    _make_button(node_panel, "SPRINT", Vector2(10, 156), Vector2(132, 30), func(): _set_node_action("SPRINT"))
    _make_button(node_panel, "SLICE PIE", Vector2(10, 190), Vector2(132, 30), func(): _set_node_action("SLICE"))
    _make_button(node_panel, "FIXED FACING", Vector2(10, 224), Vector2(132, 30), func(): _set_node_action("FIXED"))
    _make_button(node_panel, "SET GO A", Vector2(10, 258), Vector2(132, 30), func(): _set_node_action("GO_A"))
    _make_button(node_panel, "SET GO B", Vector2(10, 292), Vector2(132, 30), func(): _set_node_action("GO_B"))
    _make_button(node_panel, "FIRE GO A", Vector2(10, 326), Vector2(132, 30), func(): _trigger_go("GO_A"))
    _make_button(node_panel, "FIRE GO B", Vector2(10, 360), Vector2(132, 30), func(): _trigger_go("GO_B"))
    _make_button(node_panel, "RESUME", Vector2(10, 394), Vector2(132, 30), _resume_selected)
    _make_button(node_panel, "CLEAR ACTION", Vector2(10, 428), Vector2(132, 30), func(): _set_node_action("MOVE"))
    _make_button(node_panel, "DELETE NODE", Vector2(10, 462), Vector2(132, 30), _delete_selected_node)

func _resume_selected() -> void:
    if selected_node_officer < 0 or selected_node_officer >= officers.size():
        return
    var unit: Dictionary = officers[selected_node_officer]
    if str(unit.get("waiting_code", "")) == "WAIT":
        unit["waiting_code"] = ""
        unit["busy"] = int(unit["path_index"]) < unit["path"].size()
        officers[selected_node_officer] = unit
        status_label.text = "Officer %s resumed from waypoint." % unit["tag"]
        queue_redraw()
    else:
        status_label.text = "Selected officer is not waiting at a manual WAIT node."

func _trigger_go(code: String) -> void:
    var released := 0
    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if str(unit.get("waiting_code", "")) == code:
            unit["waiting_code"] = ""
            unit["busy"] = int(unit["path_index"]) < unit["path"].size()
            officers[i] = unit
            released += 1
    status_label.text = "%s released %d officer(s)." % [code, released] if released > 0 else "No officers are waiting for %s." % code
    _refresh_ui()
    queue_redraw()

func _delete_selected_node() -> void:
    if selected_node_officer < 0 or selected_node_officer >= officers.size():
        return
    var unit: Dictionary = officers[selected_node_officer]
    var nodes: Array = unit.get("nodes", [])
    if selected_node_index < 0 or selected_node_index >= nodes.size():
        return
    nodes.remove_at(selected_node_index)
    unit["nodes"] = nodes
    officers[selected_node_officer] = unit
    selected_node_officer = -1
    selected_node_index = -1
    status_label.text = "Waypoint deleted."
    _refresh_ui()
    queue_redraw()

func _set_node_action(action_name: String) -> void:
    if selected_node_officer < 0 or selected_node_officer >= officers.size():
        return
    var unit: Dictionary = officers[selected_node_officer]
    var nodes: Array = unit.get("nodes", [])
    if selected_node_index < 0 or selected_node_index >= nodes.size():
        return
    var node: Dictionary = nodes[selected_node_index]
    node["action"] = action_name
    node["triggered"] = false
    nodes[selected_node_index] = node
    unit["nodes"] = nodes
    officers[selected_node_officer] = unit
    status_label.text = "Officer %s node action set to %s." % [unit["tag"], action_name]
    _refresh_ui()
    queue_redraw()

func _set_mode(next_mode: String) -> void:
    mode = next_mode
    pending_mode = ""
    if mode == "SLICE":
        status_label.text = "Tap a point to set the focus. Then drag the officer or an existing route to plan a pie."
    elif mode == "FIXED":
        status_label.text = "Drag a route. The officer keeps facing the direction set by the final drag segment."
    elif mode == "FACE":
        status_label.text = "Tap anywhere on the map to set a simple facing direction."
    else:
        status_label.text = "Drag from an officer, or from an existing route segment to edit and reconnect it."
    _refresh_ui()

func _switch_floor() -> void:
    current_floor = 1 - current_floor
    _apply_floor_walls()
    _refresh_ui()
    queue_redraw()

func _toggle_pause() -> void:
    paused = not paused
    if not paused:
        _run_next_order()
    _refresh_ui()

func _hold_selected() -> void:
    _submit_order({"kind": "HOLD", "officer": selected})

func _use_stairs() -> void:
    var unit: Dictionary = officers[selected]
    var stair := _cell_center(Vector2i(20, 7))
    if int(unit["floor"]) == current_floor and unit["pos"].distance_to(stair) <= 60.0:
        unit["floor"] = 1 - int(unit["floor"])
        unit["path"] = []
        unit["busy"] = false
        officers[selected] = unit
        current_floor = int(unit["floor"])
        _apply_floor_walls()
        status_label.text = "Officer transferred to the connected floor."
        _refresh_ui()
        queue_redraw()
    else:
        status_label.text = "Move the selected officer near the yellow S stairwell first."

func _submit_order(order: Dictionary) -> void:
    if paused:
        queue.append(order)
        status_label.text = "Order queued. Resume to execute."
        _refresh_ui()
    else:
        _execute_order(order)

func _execute_order(order: Dictionary) -> void:
    var index := int(order.get("officer", selected))
    if index < 0 or index >= officers.size():
        return
    var unit: Dictionary = officers[index]
    var kind: String = order.get("kind", "MOVE")
    if kind == "HOLD":
        unit["path"] = []
        unit["busy"] = false
        officers[index] = unit
        status_label.text = "Officer %s holding position." % unit["tag"]
        queue_redraw()
        _run_next_order()
        return
    var target: Vector2 = order.get("target", unit["pos"] + Vector2.RIGHT * 50.0)
    var drawn_points: Array = order.get("waypoints", [])
    var route := _build_drawn_route(unit["pos"], drawn_points)
    if route.size() < 2:
        status_label.text = "No clear route found. Draw through walkable space."
        _run_next_order()
        return
    unit["path"] = route
    unit["path_index"] = 1
    unit["busy"] = true
    unit["look_mode"] = kind
    unit["look_point"] = target
    if kind == "FIXED":
        unit["facing"] = (target - unit["pos"]).normalized()
    officers[index] = unit
    status_label.text = "Officer %s executing %s." % [unit["tag"], kind]
    queue_redraw()

func _run_next_order() -> void:
    if paused or queue.is_empty() or _any_moving():
        return
    var next_order: Dictionary = queue.pop_front()
    _execute_order(next_order)
    _refresh_ui()

func _any_moving() -> bool:
    for unit in officers:
        if unit["busy"]:
            return true
    return false

func _process(delta: float) -> void:
    if paused:
        return
    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if int(unit["floor"]) != current_floor or not unit["busy"]:
            continue
        var path: Array = unit["path"]
        var path_index := int(unit["path_index"])
        if path_index >= path.size():
            unit["busy"] = false
            officers[i] = unit
            continue
        var node_blocked := false
        var nodes: Array = unit.get("nodes", [])
        for node_index in range(nodes.size()):
            var node: Dictionary = nodes[node_index]
            if int(node.get("route_index", -1)) == path_index and not bool(node.get("triggered", false)):
                var action_name: String = str(node.get("action", "MOVE"))
                node["triggered"] = true
                nodes[node_index] = node
                unit["nodes"] = nodes
                if action_name == "WAIT" or action_name == "GO_A" or action_name == "GO_B":
                    unit["waiting_code"] = action_name
                    unit["busy"] = false
                    node_blocked = true
                    status_label.text = "Officer %s waiting at waypoint (%s)." % [unit["tag"], action_name]
                elif action_name == "CROUCH":
                    unit["crouched"] = true
                    status_label.text = "Officer %s crouched at waypoint." % unit["tag"]
                elif action_name == "SPRINT":
                    unit["speed_multiplier"] = 1.7
                    status_label.text = "Officer %s sprinting from waypoint." % unit["tag"]
                elif action_name == "SLICE":
                    unit["look_mode"] = "SLICE"
                    status_label.text = "Officer %s begins Slice the Pie at waypoint." % unit["tag"]
                elif action_name == "FIXED":
                    unit["look_mode"] = "FIXED"
                    status_label.text = "Officer %s holds fixed facing from waypoint." % unit["tag"]
                break
        if node_blocked:
            officers[i] = unit
            queue_redraw()
            continue
        var target: Vector2 = path[path_index]
        var old_pos: Vector2 = unit["pos"]
        var new_pos: Vector2 = old_pos.move_toward(target, SPEED * float(unit.get("speed_multiplier", 1.0)) * delta)
        var direction := target - old_pos
        if unit["look_mode"] == "MOVE" and direction.length() > 0.01:
            unit["facing"] = direction.normalized()
        elif unit["look_mode"] == "SLICE":
            unit["facing"] = (unit["look_point"] - new_pos).normalized()
        unit["pos"] = new_pos
        if new_pos.distance_to(target) < 1.0:
            unit["path_index"] = path_index + 1
        if int(unit["path_index"]) >= path.size():
            unit["busy"] = false
            unit["path"] = []
            if unit["look_mode"] == "SLICE":
                unit["facing"] = (unit["look_point"] - new_pos).normalized()
        officers[i] = unit
        queue_redraw()
    if not _any_moving() and not queue.is_empty():
        _run_next_order()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        var touch_index: int = event.index
        if event.pressed:
            active_touches[touch_index] = event.position
            if active_touches.size() == 1:
                _begin_waypath_or_select(_screen_to_world(event.position))
            elif active_touches.size() == 2:
                drawing_waypath = false
                drag_points.clear()
                _begin_camera_gesture()
                queue_redraw()
        else:
            var was_camera_gesture := active_touches.size() >= 2
            active_touches.erase(touch_index)
            if not was_camera_gesture and active_touches.is_empty():
                _finish_waypath()
            elif active_touches.size() == 2:
                _begin_camera_gesture()
            elif active_touches.size() < 2:
                gesture_last_distance = 0.0
    elif event is InputEventScreenDrag:
        if active_touches.has(event.index):
            active_touches[event.index] = event.position
        if active_touches.size() >= 2:
            _update_camera_gesture()
        elif active_touches.size() == 1:
            _extend_waypath(_screen_to_world(event.position))
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            _begin_waypath_or_select(_screen_to_world(event.position))
        else:
            _finish_waypath()
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
        _extend_waypath(_screen_to_world(event.position))

func _screen_to_world(screen_position: Vector2) -> Vector2:
    return get_global_transform_with_canvas().affine_inverse() * screen_position

func _begin_camera_gesture() -> void:
    if active_touches.size() < 2:
        return
    var points: Array = active_touches.values()
    gesture_last_midpoint = (points[0] + points[1]) * 0.5
    gesture_last_distance = points[0].distance_to(points[1])

func _update_camera_gesture() -> void:
    if active_touches.size() < 2 or not is_instance_valid(tactical_camera):
        return
    var points: Array = active_touches.values()
    var midpoint: Vector2 = (points[0] + points[1]) * 0.5
    var distance: float = points[0].distance_to(points[1])
    if gesture_last_distance > 1.0:
        var zoom_factor := distance / gesture_last_distance
        var next_zoom := clampf(tactical_camera.zoom.x * zoom_factor, 0.65, 1.55)
        tactical_camera.zoom = Vector2.ONE * next_zoom
        var midpoint_delta := midpoint - gesture_last_midpoint
        tactical_camera.position -= midpoint_delta / next_zoom
    gesture_last_midpoint = midpoint
    gesture_last_distance = distance

func _begin_waypath_or_select(point: Vector2) -> void:
    var board := Rect2(ORIGIN, Vector2(COLS, ROWS) * CELL)
    if not board.has_point(point):
        return
    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if int(unit["floor"]) == current_floor and unit["pos"].distance_to(point) < 22.0:
            selected = i
            selected_node_officer = -1
            selected_node_index = -1
            node_panel.visible = false
            drag_officer = i
            drag_start_index = -1
            drag_origin = unit["pos"]
            drag_has_moved = false
            drawing_waypath = true
            drag_points = [drag_origin]
            _refresh_ui()
            queue_redraw()
            return

    # Tap a visible waypoint marker to open its contextual action controls.
    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if int(unit["floor"]) != current_floor:
            continue
        var nodes: Array = unit.get("nodes", [])
        for n in range(nodes.size()):
            var node: Dictionary = nodes[n]
            if point.distance_to(node["pos"]) <= 17.0:
                selected = i
                selected_node_officer = i
                selected_node_index = n
                drawing_waypath = false
                node_panel.visible = true
                _refresh_ui()
                status_label.text = "Officer %s waypoint selected. Choose an action below." % unit["tag"]
                queue_redraw()
                return

    # A path edit starts only with a real drag from an existing segment.
    var best_distance := 12.0
    var best_officer := -1
    var best_segment := -1
    var best_point := Vector2.ZERO
    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if int(unit["floor"]) != current_floor:
            continue
        var route: Array = unit["path"]
        if route.size() < 2:
            continue
        var first_segment := maxi(0, int(unit["path_index"]) - 1)
        for j in range(first_segment, route.size() - 1):
            var closest := _closest_point_on_segment(point, route[j], route[j + 1])
            var distance := point.distance_to(closest)
            if distance < best_distance:
                best_distance = distance
                best_officer = i
                best_segment = j
                best_point = closest
    if best_officer >= 0:
        selected = best_officer
        selected_node_officer = -1
        selected_node_index = -1
        node_panel.visible = false
        drag_officer = best_officer
        drag_start_index = best_segment
        drag_origin = best_point
        drag_has_moved = false
        drawing_waypath = true
        drag_points = [drag_origin]
        _refresh_ui()
        queue_redraw()
        return
    _handle_map_tap(point)

func _extend_waypath(point: Vector2) -> void:
    if not drawing_waypath:
        return
    if not drag_has_moved and point.distance_to(drag_origin) < 12.0:
        return
    drag_has_moved = true
    var board := Rect2(ORIGIN, Vector2(COLS, ROWS) * CELL)
    if board.has_point(point) and (drag_points.is_empty() or drag_points[-1].distance_to(point) >= CELL * 0.18):
        drag_points.append(point)
        queue_redraw()

func _finish_waypath() -> void:
    if not drawing_waypath:
        return
    drawing_waypath = false
    var points := drag_points.duplicate()
    drag_points.clear()
    var officer_index := drag_officer
    var edit_index := drag_start_index
    var start_pos := drag_origin
    drag_officer = -1
    drag_start_index = -1
    drag_has_moved = false
    if officer_index < 0 or officer_index >= officers.size():
        queue_redraw()
        return
    if points.size() < 2:
        if edit_index >= 0 and officer_index >= 0:
            var tap_unit: Dictionary = officers[officer_index]
            var tap_nodes: Array = tap_unit.get("nodes", [])
            tap_nodes.append({"pos": start_pos, "route_index": edit_index + 1, "action": "MOVE", "triggered": false})
            tap_unit["nodes"] = tap_nodes
            officers[officer_index] = tap_unit
            selected_node_officer = officer_index
            selected_node_index = tap_nodes.size() - 1
            node_panel.visible = true
            status_label.text = "Waypoint created on Officer %s's path. Choose an action below." % tap_unit["tag"]
            _refresh_ui()
            queue_redraw()
            return
        status_label.text = "Tap a route segment to add an action node, or drag it to edit that section."
        queue_redraw()
        return

    var unit: Dictionary = officers[officer_index]
    drawn_route_blocked_by_wall = false
    var drawn_route := _build_drawn_route(start_pos, points)
    if drawn_route.size() < 2:
        status_label.text = "Route blocked. Start in walkable space and draw through open areas."
        queue_redraw()
        return

    var final_route: Array[Vector2] = []
    if edit_index >= 0:
        var old_route: Array = unit["path"]
        # Keep the officer's current position and the untouched path before the edit point.
        final_route.append(unit["pos"])
        var first_unreached := int(unit["path_index"])
        for j in range(first_unreached, edit_index + 1):
            if j >= 0 and j < old_route.size():
                final_route.append(old_route[j])
        # Replace only the section being redrawn.
        for j in range(drawn_route.size()):
            if final_route.is_empty() or final_route[-1].distance_to(drawn_route[j]) > 1.0:
                final_route.append(drawn_route[j])

        # Reconnect to a later point on the old path to preserve its remaining orders.
        var reconnect_index := -1
        var reconnect_distance := CELL * 0.7
        for j in range(edit_index + 1, old_route.size()):
            var distance := final_route[-1].distance_to(old_route[j])
            if distance < reconnect_distance:
                reconnect_distance = distance
                reconnect_index = j
        if reconnect_index >= 0:
            for j in range(reconnect_index, old_route.size()):
                if final_route.is_empty() or final_route[-1].distance_to(old_route[j]) > 1.0:
                    final_route.append(old_route[j])
    else:
        final_route = drawn_route

    if not _route_is_clear(final_route):
        status_label.text = "Route blocked by a wall. Draw around the wall to continue."
        queue_redraw()
        return

    var target: Vector2 = unit["pos"] + unit["facing"] * 100.0
    if mode == "SLICE":
        target = unit["look_point"]
        if target == Vector2.ZERO:
            status_label.text = "Set the Slice focus first by tapping a point on the map."
            queue_redraw()
            return
    elif mode == "FIXED":
        target = points[-1] + (points[-1] - points[-2]).normalized() * 100.0

    unit["path"] = final_route
    var new_nodes: Array[Dictionary] = []
    if edit_index >= 0:
        for old_node in unit.get("nodes", []):
            if int(old_node.get("route_index", 999999)) <= edit_index:
                new_nodes.append(old_node)
    unit["nodes"] = new_nodes
    unit["path_index"] = 1
    unit["busy"] = final_route.size() > 1
    unit["look_mode"] = mode
    unit["look_point"] = target
    if mode == "FIXED":
        unit["facing"] = (target - start_pos).normalized()
    officers[officer_index] = unit
    if drawn_route_blocked_by_wall:
        status_label.text = "Officer %s route adjusted around walls and kept aligned with your drag." % unit["tag"]
    elif edit_index >= 0:
        status_label.text = "Officer %s path section replaced. Earlier and reconnected sections kept." % unit["tag"]
    else:
        status_label.text = "Officer %s route planned." % unit["tag"]
    _refresh_ui()
    queue_redraw()

func _build_drawn_route(start_pos: Vector2, drawn_points: Array) -> Array[Vector2]:
    var result: Array[Vector2] = [start_pos]
    var previous_point := start_pos
    var previous_cell := _world_cell(start_pos)
    if not _valid_cell(previous_cell) or astar.is_point_solid(previous_cell):
        return []

    for raw_value in drawn_points:
        var raw_point: Vector2 = raw_value
        if previous_point.distance_to(raw_point) < 2.0:
            continue
        var target_cell := _world_cell(raw_point)
        if _valid_cell(target_cell) and not astar.is_point_solid(target_cell) and _segment_is_clear(previous_point, raw_point):
            if previous_point.distance_to(raw_point) > 2.0:
                result.append(raw_point)
                previous_point = raw_point
                previous_cell = target_cell
            continue

        # Wall-following is deliberately local. A short four-way flood fill
        # follows walkable cells beside the obstacle without using A* to find
        # a route into a distant room. A real opening can still be entered
        # when the finger reaches it and the local walkable connection exists.
        drawn_route_blocked_by_wall = true
        var local_path := _local_reachable_route(previous_cell, raw_point)
        if local_path.is_empty():
            continue
        for cell in local_path:
            var cell_point := _cell_center(cell)
            if previous_point.distance_to(cell_point) > 2.0 and _segment_is_clear(previous_point, cell_point):
                result.append(cell_point)
                previous_point = cell_point
                previous_cell = cell

    return result


func _local_reachable_route(start_cell: Vector2i, finger_point: Vector2) -> Array[Vector2i]:
    var route: Array[Vector2i] = []
    if not _valid_cell(start_cell) or astar.is_point_solid(start_cell):
        return route

    var frontier: Array[Vector2i] = [start_cell]
    var came_from: Dictionary = {start_cell: Vector2i(-1, -1)}
    var depth: Dictionary = {start_cell: 0}
    var best_cell := start_cell
    var best_score := INF
    var directions: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

    while not frontier.is_empty():
        var current: Vector2i = frontier.pop_front()
        var current_depth := int(depth[current])
        var current_point := _cell_center(current)
        var score := current_point.distance_to(finger_point) + float(current_depth) * 2.5
        if current_depth > 0 and score < best_score:
            best_score = score
            best_cell = current
        if current_depth >= 6:
            continue
        for direction in directions:
            var next_cell: Vector2i = current + direction
            if not _valid_cell(next_cell) or astar.is_point_solid(next_cell) or came_from.has(next_cell):
                continue
            came_from[next_cell] = current
            depth[next_cell] = current_depth + 1
            frontier.append(next_cell)

    if best_cell == start_cell:
        return route
    var cursor := best_cell
    while cursor != start_cell:
        route.push_front(cursor)
        cursor = came_from[cursor]
    return route


func _last_clear_point_before_block(from_point: Vector2, to_point: Vector2) -> Vector2:
    var distance := from_point.distance_to(to_point)
    var steps := maxi(1, int(ceil(distance / 2.0)))
    var last_clear := from_point
    for i in range(1, steps + 1):
        var sample := from_point.lerp(to_point, float(i) / float(steps))
        var cell := _world_cell(sample)
        if not _valid_cell(cell) or astar.is_point_solid(cell):
            return last_clear
        last_clear = sample
    return last_clear


func _append_smoothed_grid_path(result: Array[Vector2], grid_path: Array[Vector2i], exact_endpoint: Vector2) -> bool:
    var candidates: Array[Vector2] = [result[-1]]
    for i in range(1, grid_path.size()):
        candidates.append(_cell_center(grid_path[i]))
    var anchor := 0
    while anchor < candidates.size() - 1:
        var farthest := -1
        for candidate_index in range(candidates.size() - 1, anchor, -1):
            if _segment_is_clear(candidates[anchor], candidates[candidate_index]):
                farthest = candidate_index
                break
        if farthest < 0:
            return false
        if result.is_empty() or result[-1].distance_to(candidates[farthest]) > 1.0:
            result.append(candidates[farthest])
        anchor = farthest
    # Keep the user's exact endpoint only when the final approach is also clear.
    if result[-1].distance_to(exact_endpoint) > 1.0 and _segment_is_clear(result[-1], exact_endpoint):
        result.append(exact_endpoint)
    return true


func _route_is_clear(route: Array) -> bool:
    if route.size() < 2:
        return true
    for i in range(route.size() - 1):
        if not _segment_is_clear(route[i], route[i + 1]):
            return false
    return true


func _segment_is_clear(from_point: Vector2, to_point: Vector2) -> bool:
    var distance := from_point.distance_to(to_point)
    var steps := maxi(1, int(ceil(distance / 3.0)))
    for i in range(steps + 1):
        var sample := from_point.lerp(to_point, float(i) / float(steps))
        var cell := _world_cell(sample)
        if not _valid_cell(cell) or astar.is_point_solid(cell):
            return false
    return true

func _handle_map_tap(point: Vector2) -> void:
    var board := Rect2(ORIGIN, Vector2(COLS, ROWS) * CELL)
    if not board.has_point(point):
        return
    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if int(unit["floor"]) == current_floor and unit["pos"].distance_to(point) < 19.0:
            selected = i
            _refresh_ui()
            queue_redraw()
            return
    var face_unit: Dictionary = officers[selected]
    if mode == "SLICE":
        face_unit["look_point"] = point
        face_unit["look_mode"] = "SLICE"
        face_unit["facing"] = (point - face_unit["pos"]).normalized()
        officers[selected] = face_unit
        status_label.text = "Slice focus set. Now draw the officer's route."
        queue_redraw()
        return
    if mode == "FACE":
        face_unit["facing"] = (point - face_unit["pos"]).normalized()
        face_unit["look_mode"] = "FACE"
        officers[selected] = face_unit
        status_label.text = "Simple facing direction updated."
        queue_redraw()
        return
    status_label.text = "Drag from an officer or an existing route segment to plan or edit a route."

func _closest_point_on_segment(point: Vector2, a: Vector2, b: Vector2) -> Vector2:
    var segment := b - a
    var length_squared := segment.length_squared()
    if length_squared <= 0.001:
        return a
    var t := clampf((point - a).dot(segment) / length_squared, 0.0, 1.0)
    return a + segment * t


func _draw() -> void:
    var board := Rect2(ORIGIN, Vector2(COLS, ROWS) * CELL)
    draw_rect(board.grow(8.0), Color(0.025, 0.035, 0.04, 0.72), true)
    draw_rect(board, Color(0.12, 0.16, 0.17), true)
    _draw_floor_tiles()
    _draw_wall_tiles()
    _draw_door_thresholds()

    # Existing orders stay visually distinct from the live finger preview.
    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if int(unit["floor"]) != current_floor:
            continue
        var route: Array = unit["path"]
        var first_segment := maxi(0, int(unit["path_index"]) - 1)
        if route.size() > first_segment + 1:
            _draw_tactical_route(route.slice(first_segment), _mode_color(str(unit["look_mode"])), 3.5, false)

    if drawing_waypath and drag_points.size() > 1:
        var safe_preview := _build_drawn_route(drag_origin, drag_points)
        if safe_preview.size() > 1:
            _draw_tactical_route(safe_preview, _mode_color(mode), 5.5, true)

    var stair_pos := _cell_center(Vector2i(20, 7))
    draw_circle(stair_pos, 19.0, Color(0.05, 0.07, 0.07, 0.8))
    draw_circle(stair_pos, 15.0, Color(0.76, 0.59, 0.25))
    draw_arc(stair_pos, 17.0, 0.0, TAU, 32, Color(1.0, 0.86, 0.48), 2.0)
    draw_string(ThemeDB.fallback_font, stair_pos + Vector2(-5, 6), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.10, 0.10, 0.08))
    draw_string(ThemeDB.fallback_font, ORIGIN + Vector2(8, -10), "LEVEL %d  /  TRAINING FACILITY" % (current_floor + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.78, 0.86, 0.84))

    for i in range(officers.size()):
        var unit: Dictionary = officers[i]
        if int(unit["floor"]) != current_floor:
            continue
        var pos: Vector2 = unit["pos"]
        var angle := unit["facing"].angle()
        draw_circle(pos + Vector2(2, 5), 16.0, Color(0.0, 0.0, 0.0, 0.42))
        if i == selected:
            draw_circle(pos, 25.0, Color(0.93, 0.78, 0.28, 0.10))
            draw_arc(pos, 22.0, 0.0, TAU, 48, Color(0.98, 0.82, 0.30, 0.95), 2.5)
        draw_set_transform(pos, angle, Vector2.ONE)
        draw_rect(Rect2(-7.0, -10.0, 14.0, 20.0), unit["tint"], true)
        draw_rect(Rect2(-7.0, -10.0, 14.0, 20.0), Color(0.08, 0.12, 0.13), false, 1.5)
        draw_circle(Vector2(0, -8), 5.0, Color(0.78, 0.72, 0.59))
        draw_line(Vector2(0, -2), Vector2(0, 12), Color(0.08, 0.11, 0.12), 2.0)
        draw_line(Vector2(0, -1), Vector2(17, -1), Color(0.88, 0.90, 0.82), 2.5)
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        if bool(unit.get("crouched", false)):
            draw_arc(pos, 18.0, 0.0, TAU, 36, Color(0.30, 0.88, 0.69), 2.0)
        draw_circle(pos + Vector2(-14, -17), 8.0, Color(0.035, 0.055, 0.06, 0.95))
        draw_string(ThemeDB.fallback_font, pos + Vector2(-17, -13), unit["tag"], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.96, 0.90))
        if i == selected:
            draw_arc(pos, 27.0, -PI * 0.78, PI * 0.78, 32, Color(0.98, 0.82, 0.30), 2.0)

        var nodes: Array = unit.get("nodes", [])
        for n in range(nodes.size()):
            var node: Dictionary = nodes[n]
            var node_color := Color(0.82, 0.90, 0.86)
            if str(node.get("action", "MOVE")) != "MOVE":
                node_color = Color(1.0, 0.70, 0.22)
            if i == selected_node_officer and n == selected_node_index:
                node_color = Color(0.22, 0.84, 1.0)
            var node_pos: Vector2 = node["pos"]
            draw_circle(node_pos, 10.0, Color(0.02, 0.04, 0.05, 0.8))
            draw_circle(node_pos, 6.5, node_color)
            draw_arc(node_pos, 9.5, 0.0, TAU, 24, Color(0.90, 0.94, 0.88), 1.2)


func _draw_floor_tiles() -> void:
    for y in range(ROWS):
        for x in range(COLS):
            var rect := Rect2(ORIGIN + Vector2(x, y) * CELL, Vector2.ONE * CELL)
            var alternate := (x + y + current_floor) % 2 == 0
            var tile_color := Color(0.16, 0.20, 0.20) if alternate else Color(0.145, 0.185, 0.19)
            draw_rect(rect, tile_color, true)
            draw_line(rect.position + Vector2(2, CELL - 2), rect.position + Vector2(CELL - 2, CELL - 2), Color(0.30, 0.36, 0.34, 0.16), 1.0)
            draw_line(rect.position + Vector2(CELL - 2, 2), rect.position + Vector2(CELL - 2, CELL - 2), Color(0.04, 0.07, 0.08, 0.18), 1.0)


func _draw_wall_tiles() -> void:
    for cell in walls_by_floor[current_floor]:
        var origin := ORIGIN + Vector2(cell) * CELL
        var rect := Rect2(origin + Vector2(1, 1), Vector2.ONE * CELL - Vector2(2, 2))
        draw_rect(rect.grow(2.0), Color(0.025, 0.035, 0.035, 0.55), true)
        draw_rect(rect, Color(0.34, 0.38, 0.36), true)
        draw_rect(Rect2(rect.position + Vector2(2, 2), Vector2(CELL - 6, 5)), Color(0.62, 0.66, 0.60), true)
        draw_rect(Rect2(rect.position + Vector2(2, 8), Vector2(CELL - 6, CELL - 11)), Color(0.27, 0.31, 0.30), true)
        draw_line(rect.position + Vector2(3, CELL - 3), rect.position + Vector2(CELL - 3, CELL - 3), Color(0.08, 0.11, 0.11, 0.8), 2.0)


func _draw_door_thresholds() -> void:
    var doors: Array[Vector2i] = [Vector2i(8, 3), Vector2i(11, 5), Vector2i(15, 8), Vector2i(5, 9)] if current_floor == 0 else [Vector2i(7, 4), Vector2i(11, 7), Vector2i(16, 10)]
    for cell in doors:
        var center := _cell_center(cell)
        var horizontal := cell == Vector2i(11, 5) or cell == Vector2i(5, 9) or cell == Vector2i(16, 10)
        if horizontal:
            draw_line(center + Vector2(-11, -5), center + Vector2(11, -5), Color(0.82, 0.70, 0.43, 0.75), 2.0)
            draw_line(center + Vector2(-11, 5), center + Vector2(11, 5), Color(0.82, 0.70, 0.43, 0.75), 2.0)
        else:
            draw_line(center + Vector2(-5, -11), center + Vector2(-5, 11), Color(0.82, 0.70, 0.43, 0.75), 2.0)
            draw_line(center + Vector2(5, -11), center + Vector2(5, 11), Color(0.82, 0.70, 0.43, 0.75), 2.0)


func _draw_tactical_route(route: Array, route_color: Color, width: float, show_markers: bool) -> void:
    if route.size() < 2:
        return
    for index in range(route.size() - 1):
        var start: Vector2 = route[index]
        var finish: Vector2 = route[index + 1]
        draw_line(start, finish, Color(route_color.r, route_color.g, route_color.b, 0.20), width + 5.0, true)
        draw_line(start, finish, route_color, width, true)
        if finish.distance_to(start) > 28.0:
            var direction := (finish - start).normalized()
            var middle := start.lerp(finish, 0.62)
            var side := Vector2(-direction.y, direction.x)
            var arrow := PackedVector2Array([middle + direction * 7.0, middle - direction * 5.0 + side * 5.0, middle - direction * 5.0 - side * 5.0])
            draw_colored_polygon(arrow, route_color)
    if show_markers:
        draw_circle(route[0], 7.0, Color(0.95, 0.94, 0.82))
        draw_arc(route[0], 11.0, 0.0, TAU, 32, route_color, 2.0)
        var destination: Vector2 = route[-1]
        draw_circle(destination, 8.0, route_color)
        draw_arc(destination, 13.0, 0.0, TAU, 32, Color(0.94, 0.96, 0.88), 2.0)

func _mode_color(mode_name: String) -> Color:
    match mode_name:
        "SLICE":
            return Color(0.72, 0.36, 0.88, 0.95)
        "FIXED":
            return Color(0.25, 0.65, 0.95, 0.95)
        "FACE":
            return Color(1.0, 0.78, 0.25, 0.95)
        _:
            return Color(0.78, 0.86, 0.78, 0.9)


func _cell_center(cell: Vector2i) -> Vector2:
    return ORIGIN + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL

func _world_cell(point: Vector2) -> Vector2i:
    return Vector2i(floor((point.x - ORIGIN.x) / CELL), floor((point.y - ORIGIN.y) / CELL))

func _valid_cell(cell: Vector2i) -> bool:
    return cell.x >= 0 and cell.y >= 0 and cell.x < COLS and cell.y < ROWS

func _select_officer(index: int) -> void:
    if index < 0 or index >= officers.size():
        return
    selected = index
    selected_node_officer = -1
    selected_node_index = -1
    node_panel.visible = false
    _refresh_ui()
    queue_redraw()

func _refresh_ui() -> void:
    if is_instance_valid(mode_label):
        mode_label.text = "MODE  %s     /     OPERATOR  %s" % [mode, officers[selected]["tag"]]
    if is_instance_valid(queue_label):
        queue_label.text = "%s     •     QUEUED ORDERS  %d" % ["PLANNING PAUSED" if paused else "LIVE EXECUTION", queue.size()]
    if is_instance_valid(floor_button):
        floor_button.text = "FLOOR %d" % (current_floor + 1)
    if is_instance_valid(pause_button):
        pause_button.text = "RESUME" if paused else "PAUSE"
    if is_instance_valid(node_panel):
        node_panel.visible = selected_node_officer >= 0 and selected_node_officer < officers.size()
        if node_panel.visible:
            var selected_nodes: Array = officers[selected_node_officer].get("nodes", [])
            if selected_node_index >= 0 and selected_node_index < selected_nodes.size():
                var selected_node: Dictionary = selected_nodes[selected_node_index]
                node_label.text = "ACTION  %s" % str(selected_node.get("action", "MOVE"))
    if get_node_or_null("CanvasLayer/Control") != null:
        var root: Control = get_node("CanvasLayer/Control")
        var roster_list := root.find_child("RosterList", true, false) as VBoxContainer
        if roster_list != null:
            for i in range(mini(roster_list.get_child_count(), officers.size())):
                var roster_button := roster_list.get_child(i) as Button
                var officer: Dictionary = officers[i]
                roster_button.text = "  %s     %s" % [str(officer["tag"]), "WAITING" if str(officer.get("waiting_code", "")) != "" else ("ACTIVE" if officer["busy"] else "READY")]
                roster_button.text = "%s  %s     %s" % ["▶" if i == selected else " ", str(officer["tag"]), "WAITING" if str(officer.get("waiting_code", "")) != "" else ("ACTIVE" if officer["busy"] else "READY")]
        var selected_info := root.find_child("SelectedInfo", true, false) as Label
        if selected_info != null:
            var unit: Dictionary = officers[selected]
            selected_info.text = "OPERATOR %s\n%s\n%s" % [unit["tag"], "WAITING: " + str(unit["waiting_code"]) if str(unit.get("waiting_code", "")) != "" else ("MOVING" if unit["busy"] else "READY"), "CROUCHED" if unit["crouched"] else "STANDING"]