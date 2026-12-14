extends Node3D
## Explicitly isolated developer preview. The production mission catalog is unchanged.
const Assembly=preload("res://editor/review/character_assembly.gd")
const Candidates=preload("res://editor/review/bedroom_candidates.gd")
const Materials=preload("res://editor/review/candidate_materials.gd")
const Motion=preload("res://editor/review/equipped_room_motion.gd")
const Map=preload("res://game/maps/map_document.gd")
const Env=preload("res://game/environment/environment_document.gd")
const Rig=preload("res://game/environment/environment_rig.gd")
const Architecture=preload("res://game/maps/architecture_mesh.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
const Plan=preload("res://game/planning/route_plan.gd")
const Follower=preload("res://game/actors/route_follower.gd")
const PAYLOAD="res://preview_payload.zip"
const CLIPS=["idle","walk_forward"]
var actors: Array[Dictionary]=[]
var clips: Dictionary={}
var camera: Camera3D
var map: Dictionary
var selected:=0
var running:=false
var ready_to_play:=false
var dragging:=false
var pointer:=-1
var events: Array[Dictionary]=[]
var commands: Array[String]=[]
var status: Label
var route_mesh: MeshInstance3D
var route_material:=StandardMaterial3D.new()
var clock:=0.0
var smoke:=false
var smoke_started:=false
var smoke_paused:=false
var smoke_resumed:=false
var smoke_pause_ticks:=0
var smoke_hold:=Vector2.ZERO

func _ready() -> void:
	_build_ui()
	smoke="--preview-smoke" in OS.get_cmdline_user_args()
	await get_tree().process_frame
	var directory:=_unpack()
	if directory.is_empty():
		_fail("Candidate package unavailable or damaged.")
		return
	var problem:=_build_room(directory)
	if not problem.is_empty():
		_fail(problem)
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	for entry in actors:
		var p: Vector2=entry["start"]
		var clearance:=Clearance.new(get_world_3d().direct_space_state,map,float(entry["radius"]),float(entry["height"]))
		if not clearance.segment_clear(p,p):
			_fail("Spawn clearance failed.")
			return
		entry["clearance"]=clearance
		entry["plan"]=Plan.new(p,clearance.segment_clear)
		entry["follower"]=Follower.new(p,clearance.segment_clear)
		entry["follower"].facing_rad=float(entry["facing"])
		_pose(entry,"idle",0.0)
	ready_to_play=true
	status.text="Planning | Drag a route from the selected operator."
	print("V2_ANDROID_PREVIEW_READY actors=2")

func _fail(message: String) -> void:
	status.text=message
	push_error(message)
	if smoke:
		get_tree().quit(1)

func _unpack() -> String:
	var zip:=ZIPReader.new()
	if zip.open(PAYLOAD)!=OK:
		return ""
	var folder:="user://developer_preview_"+FileAccess.get_sha256(PAYLOAD).left(16)
	var names:=zip.get_files()
	if names.size()>100 or names.is_empty():
		zip.close()
		return ""
	var total:=0
	for name in names:
		if name.begins_with("/") or name.contains("..") or name.contains("\\") or name.contains(":") or name.ends_with("/"):
			zip.close()
			return ""
		var bytes:=zip.read_file(name)
		total+=bytes.size()
		if bytes.is_empty() or total>350*1024*1024:
			zip.close()
			return ""
		var path:=folder.path_join(name)
		if DirAccess.make_dir_recursive_absolute(path.get_base_dir())!=OK:
			zip.close()
			return ""
		var file:=FileAccess.open(path,FileAccess.WRITE)
		if file==null:
			zip.close()
			return ""
		file.store_buffer(bytes)
		file.close()
	zip.close()
	return folder

func _paint(color: Color,roughness: float) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=roughness
	return mat

func _build_room(directory: String) -> String:
	var loaded:=Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		return "Map data invalid."
	var placements: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/bedroom_placements.json"))
	var result:=Candidates.build(loaded["document"],directory.path_join("bedroom-review"),placements)
	if not result["ok"]:
		return String(result["error"])
	map=result["map"]
	add_child(result["root"])
	var env:=Env.load_profile("res://editor/review/lighting_profile.json",map)
	var floor_mat:=Materials.load_candidate(directory.path_join("bedroom-sources/wood_floor"),"wood_floor",1.7)
	var wall_mat:=Materials.load_candidate(directory.path_join("bedroom-sources/plaster_grey_04"),"plaster_grey_04",2.0)
	if not env["ok"] or floor_mat==null or wall_mat==null:
		return "Material or lighting validation failed."
	var glass:=_paint(Color(0.70,0.83,0.89,0.20),0.18)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var architecture:=Architecture.build(map,floor_mat,wall_mat,_paint(Color("#444b50"),0.85))
	var details:=Architecture.build_details(map,_paint(Color("#d9d5ca"),0.55),_paint(Color("#ddd9d0"),0.65),glass)
	var collision:=Collision.build(map)
	var day:=Rig.build(map,env["profile"],"day")
	for item in [architecture,details,collision,day]:
		if item==null:
			return "World construction failed."
		add_child(item)
	for i in range(2):
		var spawn: Dictionary=map["spawns"][i]
		var palette: String=Assembly.PALETTES[i]
		var item:=Assembly.build(directory.path_join("appearance-"+palette),directory.path_join("assembly-kit"),palette)
		if not item["ok"]:
			return String(item["error"])
		var actor: Node3D=item["root"]
		var point:=Map.point(spawn["position_m"])
		add_child(actor)
		actor.position=Vector3(point.x,0,point.y)
		actor.rotation.y=deg_to_rad(float(spawn["facing_deg"]))
		actors.append({"actor":actor,"skeleton":item["skeleton"],"start":point,"radius":spawn["radius_m"],"height":item["height_m"],"facing":actor.rotation.y,"phase":0.0})
	var motion_dir:=directory.path_join("retarget-review")
	var report:=Assembly._read(motion_dir.path_join("retarget_report.json"))
	var quality:=Assembly._read(motion_dir.path_join("locomotion_quality_report.json"))
	var base:=Assembly._read(directory.path_join("appearance-navy/clothed_report.json"))
	if report.get("approval")!=false or quality.get("approval")!=false or report.get("target_sha256")!=base.get("sha256"):
		return "Motion source identity failed."
	for id in CLIPS:
		var rows: Array=report["clips"].filter(func(row): return row.get("id")==id)
		var scores: Array=quality["clips"].filter(func(row): return row.get("id")==id)
		if rows.size()!=1 or scores.size()!=1 or scores[0].get("status")!="calibration_candidate":
			return "Motion is blocked: "+id
		var source:=Assembly._verified_model(motion_dir.path_join(id+".glb"),String(rows[0]["sha256"]),motion_dir.path_join(id+"-validation.json"))
		if source==null:
			return "Motion import failed."
		add_child(source)
		source.hide()
		var player:=Motion._player(source)
		var skeleton:=Assembly._find_skeleton(source)
		if player==null or skeleton==null:
			return "Motion rig missing."
		var names:=player.get_animation_list()
		var playable: Array[StringName]=[]
		for name in names:
			if name!=&"RESET":
				playable.append(name)
		if playable.size()!=1:
			return "Unexpected animation count."
		player.play(playable[0])
		player.pause()
		var indices: Array[PackedInt32Array]=[]
		for entry in actors:
			var mapping:=Motion._rest_map(skeleton,entry["skeleton"])
			if mapping.size()!=53:
				return "Rig rest mismatch."
			indices.append(mapping)
		clips[id]={"player":player,"clip":player.get_animation(playable[0]),"source":skeleton,"indices":indices,"score":scores[0]}
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=9.5
	add_child(camera)
	camera.position=Vector3(7.8,18,4.0)
	camera.look_at(Vector3(7.8,0,4.0),Vector3(0,0,-1))
	camera.current=true
	route_mesh=MeshInstance3D.new()
	add_child(route_mesh)
	route_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	route_material.albedo_color=Color("#64e0f6")
	route_material.no_depth_test=true
	return ""

func _pose(entry: Dictionary,id: String,seconds: float) -> void:
	var state: Dictionary=clips[id]
	var i:=actors.find(entry)
	Motion._sample(state["player"],state["clip"],state["source"],entry["skeleton"],state["indices"][i],seconds)

func _build_ui() -> void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	var panel:=VBoxContainer.new()
	layer.add_child(panel)
	panel.position=Vector2(16,12)
	panel.add_theme_constant_override("separation",6)
	status=Label.new()
	status.text="Loading V2 developer preview..."
	status.add_theme_font_size_override("font_size",22)
	panel.add_child(status)
	var row:=HBoxContainer.new()
	panel.add_child(row)
	for item in [["Navy","0"],["Charcoal","1"],["Play / Pause","toggle"],["Clear route","clear"]]:
		var button:=Button.new()
		button.text=item[0]
		button.custom_minimum_size=Vector2(130,56)
		var command: String=item[1]
		button.pressed.connect(func(): commands.append(command))
		row.add_child(button)
	var hint:=Label.new()
	hint.text="DEV PREVIEW | provisional assets | not a finished mission"
	panel.add_child(hint)

func _unhandled_input(event: InputEvent) -> void:
	if not ready_to_play:
		return
	if event is InputEventScreenTouch:
		events.append({"type":"down" if event.pressed else "up","point":event.position,"id":event.index})
	elif event is InputEventScreenDrag:
		events.append({"type":"drag","point":event.position,"id":event.index})
	elif not OS.has_feature("mobile"):
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			events.append({"type":"down" if event.pressed else "up","point":event.position,"id":0})
		elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			events.append({"type":"drag","point":event.position,"id":0})

func _world_point(screen: Vector2) -> Vector2:
	var origin:=camera.project_ray_origin(screen)
	var direction:=camera.project_ray_normal(screen)
	var p:=origin+direction*(-origin.y/direction.y)
	return Vector2(p.x,p.z)

func _handle_event(event: Dictionary) -> void:
	var p:=_world_point(event["point"])
	var kind: String=event["type"]
	if kind=="up" and int(event["id"])==pointer:
		dragging=false
		pointer=-1
	if running:
		return
	if kind=="down" and pointer==-1:
		for i in range(actors.size()):
			var f=actors[i]["follower"]
			if f.position_m.distance_to(p)<0.55:
				selected=i
				if f.status!="idle":
					status.text="Clear the previous route before drawing again."
					return
				pointer=int(event["id"])
				dragging=true
				return
	elif kind=="drag" and dragging and int(event["id"])==pointer:
		var entry: Dictionary=actors[selected]
		var plan=entry["plan"]
		var nodes: Array=plan.snapshot()
		var last: Vector2=plan.anchor() if nodes.is_empty() else nodes[-1]["point"]
		if last.distance_to(p)>=0.12:
			if plan.append(p)<0:
				status.text="Blocked route | drag around the obstacle."
			else:
				status.text="Planning | route added."

func _command(command: String) -> void:
	if command in ["0","1"]:
		dragging=false
		pointer=-1
		selected=int(command)
		return
	if command=="clear" and not running:
		dragging=false
		pointer=-1
		var entry: Dictionary=actors[selected]
		var f=entry["follower"]
		entry["plan"]=Plan.new(f.position_m,entry["clearance"].segment_clear)
		entry["follower"]=Follower.new(f.position_m,entry["clearance"].segment_clear)
		entry["follower"].facing_rad=f.facing_rad
		return
	if command!="toggle":
		return
	dragging=false
	pointer=-1
	if running:
		for entry in actors:
			entry["follower"].pause()
		running=false
		status.text="Paused | Play to resume."
	else:
		var any:=false
		for entry in actors:
			var f=entry["follower"]
			if f.status=="idle":
				f.load_route(entry["plan"],float(clips["walk_forward"]["score"]["estimated_speed_mps"]))
			if f.resume():
				any=true
		running=any
		status.text="Executing routes" if any else "Draw a route first."

func _draw_routes() -> void:
	var mesh:=ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,route_material)
	for i in range(actors.size()):
		var entry: Dictionary=actors[i]
		var f=entry["follower"]
		var plan=entry["plan"]
		var previous: Vector2=plan.anchor()
		for node in plan.snapshot():
			var p: Vector2=node["point"]
			mesh.surface_add_vertex(Vector3(previous.x,0.05,previous.y))
			mesh.surface_add_vertex(Vector3(p.x,0.05,p.y))
			previous=p
		var center: Vector2=f.position_m
		var radius:=0.38 if i==selected else 0.29
		for j in range(24):
			var a:=center+Vector2.from_angle(TAU*j/24.0)*radius
			var b:=center+Vector2.from_angle(TAU*(j+1)/24.0)*radius
			mesh.surface_add_vertex(Vector3(a.x,0.05,a.y))
			mesh.surface_add_vertex(Vector3(b.x,0.05,b.y))
	mesh.surface_end()
	route_mesh.mesh=mesh

func _physics_process(delta: float) -> void:
	if not ready_to_play:
		return
	for command in commands:
		_command(command)
	commands.clear()
	for event in events:
		_handle_event(event)
	events.clear()
	if smoke and not smoke_started:
		smoke_started=true
		var start: Vector2=actors[1]["start"]
		var start_screen:=camera.unproject_position(Vector3(start.x,0,start.y))
		var blocked_screen:=camera.unproject_position(Vector3(5,0,5.5))
		var goal_screen:=camera.unproject_position(Vector3(start.x+0.8,0,start.y))
		# Use the same screen projection and touch handling as the interactive scene.
		_handle_event({"type":"down","point":start_screen,"id":7})
		if selected!=1 or pointer!=7:
			_fail("Smoke operator selection failed.")
			return
		_handle_event({"type":"drag","point":goal_screen,"id":8})
		_handle_event({"type":"drag","point":blocked_screen,"id":7})
		if not actors[1]["plan"].snapshot().is_empty():
			_fail("Smoke accepted invalid touch or wall crossing.")
			return
		_handle_event({"type":"drag","point":goal_screen,"id":7})
		_handle_event({"type":"up","point":goal_screen,"id":7})
		if actors[1]["plan"].snapshot().size()!=1 or pointer!=-1:
			_fail("Smoke valid touch route failed.")
			return
		_command("toggle")
		if not running:
			_fail("Smoke execution did not start.")
			return
	if smoke and smoke_started and not smoke_paused:
		var follower=actors[1]["follower"]
		if follower.position_m.distance_to(actors[1]["start"])>0.2:
			smoke_paused=true
			_command("toggle")
			smoke_hold=follower.position_m
	if smoke and smoke_paused and not smoke_resumed:
		if running or actors[1]["follower"].position_m.distance_to(smoke_hold)>0.0001:
			_fail("Smoke pause failed.")
			return
		smoke_pause_ticks+=1
		if smoke_pause_ticks>=12:
			_command("toggle")
			smoke_resumed=true
			if not running:
				_fail("Smoke resume failed.")
				return
	var active:=false
	clock+=delta
	for entry in actors:
		var f=entry["follower"]
		var actor: Node3D=entry["actor"]
		var travelled: float=f.tick(delta) if running else 0.0
		actor.position=Vector3(f.position_m.x,0,f.position_m.y)
		if travelled>0:
			entry["phase"]+=delta
			var direction: Array=clips["walk_forward"]["score"]["direction_xz"]
			actor.rotation.y=f.facing_rad-atan2(float(direction[0]),float(direction[1]))
			_pose(entry,"walk_forward",float(entry["phase"]))
		elif running or f.status in ["idle","completed","blocked"]:
			_pose(entry,"idle",clock)
		if not f.paused:
			active=true
	if running and not active:
		running=false
		status.text="Route finished or blocked | clear to plan again."
	_draw_routes()
	if smoke and smoke_resumed and not running:
		var goal: Vector2=actors[1]["start"]+Vector2(0.8,0)
		if actors[1]["follower"].position_m.distance_to(goal)>0.002:
			_fail("Smoke route failed.")
		else:
			var other=actors[0]["follower"]
			if other.position_m.distance_to(actors[0]["start"])>0.002:
				_fail("Smoke moved unselected operator.")
				return
			_command("clear")
			if not actors[1]["plan"].snapshot().is_empty() or actors[1]["plan"].anchor().distance_to(goal)>0.002:
				_fail("Smoke clear did not preserve actor position.")
				return
			print("V2_ANDROID_PREVIEW_SMOKE PASS")
			get_tree().quit(0)
