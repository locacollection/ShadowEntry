extends Node3D
## Explicitly isolated developer preview. The production mission catalog is unchanged.
const Assembly=preload("res://editor/review/character_assembly.gd")
const Candidates=preload("res://editor/review/bedroom_candidates.gd")
const InteriorCandidates=preload("res://game/presentation/interior_candidates.gd")
const Materials=preload("res://editor/review/candidate_materials.gd")
const Motion=preload("res://editor/review/equipped_room_motion.gd")
const PoseTransition=preload("res://game/presentation/pose_transition.gd")
const BlendReview=preload("res://game/presentation/blend_contact_review.gd")
const WorldContact=preload("res://game/presentation/world_contact_correction.gd")
const ContactLibrary=preload("res://game/presentation/contact_profile_library.gd")
const FloorGuard=preload("res://game/presentation/transition_floor_guard.gd")
const Equipment=preload("res://game/presentation/equipment_presentation.gd")
const Doors=preload("res://game/maps/door_runtime.gd")
const DoorRoute=preload("res://game/planning/door_route_validator.gd")
const Visibility=preload("res://game/environment/visibility_field.gd")
const Fog=preload("res://game/presentation/fog_overlay.gd")
const Civilian=preload("res://game/actors/civilian_state.gd")
const MissionEntities=preload("res://game/actors/mission_entities.gd")
const MissionState=preload("res://game/actors/mission_state.gd")
const MissionCatalog=preload("res://game/maps/developer_mission_catalog.gd")
const MissionSession=preload("res://game/actors/mission_session.gd")
const SESSION_KEY="v2_developer_mission_session"
var mission_catalog: MissionCatalog
var mission_session: MissionSession
var mission_picker: OptionButton
var mission_attempt_label: Label
var pending_mission_id: String=""
var catalog_smoke:=false
var check_in_smoke:=false
var assistance_smoke:=false
var arrival_smoke:=false
var deadline_smoke:=false
var deadline_retry_smoke:=false
var deadline_hold_ticks:=0
var deadline_hold: Dictionary={}
var arrival_pause_ticks:=0
var arrival_pause_done:=false
var arrival_hold: Dictionary={}
var arrival_pose_hold: Dictionary={}
var civilian_picker: OptionButton
var mission: MissionState
var mission_label: Label
var mission_goal_label: Label
var mission_restart_dialog: ConfirmationDialog
var mission_enabled:=false
var mission_restarting:=false
const EntityVisibility=preload("res://game/presentation/entity_visibility.gd")
var mission_entities: MissionEntities
var civilian_models: Dictionary={}
var civilian_speed:=0.0
var civilian_active:=false
var civilian_review_started:=false
var visibility_field: Visibility
var fog_overlay: Fog
var fog_button: Button
var visibility_elapsed:=0.0
var visibility_door_state:=""
var extend_mode:=false
var extend_button: Button
var door_runtime: Doors
var door_label: Label
var door_smoke_origin_other:=Vector2.ZERO
var door_smoke_settle:=0
var equipment_label: Label
var equipment_review_dir: String=""
var equipment_frames: Dictionary={}
var equipment_review_failed:=false
const Map=preload("res://game/maps/map_document.gd")
const Env=preload("res://game/environment/environment_document.gd")
const Rig=preload("res://game/environment/environment_rig.gd")
const Architecture=preload("res://game/maps/architecture_mesh.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
const Plan=preload("res://game/planning/route_plan.gd")
const Follower=preload("res://game/actors/route_follower.gd")
const Stance=preload("res://game/actors/stance_state.gd")
const Actions=preload("res://game/planning/waypoint_actions.gd")
const CameraGestures=preload("res://game/presentation/map_camera_gestures.gd")
const PAYLOAD="res://preview_payload.zip"
const CLIPS=["idle","walk_forward","crouch_idle","crouch_walk","walk_forward_mocap","walk_back","walk_left","walk_right"]
const CARDINAL=["walk_forward_mocap","walk_back","walk_left","walk_right"]
const CROUCH_CARDINAL=["crouch_forward_mocap","crouch_back_mocap_alt_1","crouch_left_mocap_alt_2","crouch_right_mocap_alt_1"]
var moderate_enabled:=false
var moderate_smoke:=false
var crouch_axes: Dictionary={}
var crouch_speeds: Dictionary={}
var crouch_library=ContactLibrary.new()
var smoke_moderate_seen: Dictionary={}
var smoke_moderate_pairs: Dictionary={}
var smoke_moderate_intermediate:=0
var smoke_moderate_frames:=0
var smoke_moderate_minimum_toe:=INF
var smoke_moderate_hold: Dictionary={}
var smoke_moderate_hold_ticks:=0
var smoke_moderate_pause_done:=false
var actors: Array[Dictionary]=[]
var clips: Dictionary={}
var camera: Camera3D
var map: Dictionary
var selected:=0
var running:=false
var ready_to_play:=false
var dragging:=false
var pointer:=-1
var edit_mode:=false
var insert_mode:=false
var selected_node:=-1
var drag_offset:=Vector2.ZERO
var insert_button: Button
var delete_button: Button
var edit_button: Button
var route_geometry:=ImmediateMesh.new()
var action_panel: VBoxContainer
var action_options: OptionButton
var wait_seconds: SpinBox
var go_button: Button
var action_pick:=""
var pie_start:=0.0
var camera_mode:=false
var camera_gestures: RefCounted
var camera_button: Button
var go_pulse:=false
var action_signature:=""
var smoke_action_ticks:=0
var smoke_go_sent:=false
const NODE_PICK_PX:=24.0
const SEGMENT_PICK_PX:=24.0
var events: Array[Dictionary]=[]
var commands: Array[String]=[]
var status: Label
var route_mesh: MeshInstance3D
var route_material:=StandardMaterial3D.new()
var tactical_hold:=true
var smoke_pose_hold: Array[Dictionary]=[]
var smoke:=false
var smoke_started:=false
var smoke_paused:=false
var smoke_resumed:=false
var smoke_pause_ticks:=0
var smoke_hold:=Vector2.ZERO
var smoke_directional:=false
var smoke_seen: Dictionary={}
var smoke_diagonal_seen: Dictionary={}
var gait_axes: Dictionary={}
var gait_speeds: Dictionary={}
var contact_library=ContactLibrary.new()
var live_profiles:=false
var live_smoke:=false
var smoke_intermediate:=0
var smoke_live_frames:=0
var smoke_live_peak_step:=0.0
var smoke_peak_context: Dictionary={}
var smoke_previous_feet: Dictionary={}
var stance_button: Button
var smoke_stance_stage:=0
var smoke_crouch_start:=Vector2.ZERO
var smoke_crouch_goal:=Vector2.ZERO
var smoke_crouch_frames:=0
var smoke_stand_height:=0.0
var smoke_crouch_height:=0.0
var smoke_stance_pause_ticks:=0
var smoke_stance_pause_done:=false
var smoke_stance_hold: Dictionary={}
var smoke_stance_feet: Dictionary={}
var smoke_stance_peak:=0.0
var smoke_waypoint_stance_node:=Vector2.ZERO
var smoke_waypoint_stance_end:=Vector2.ZERO
var smoke_waypoint_crouch_ticks:=0
var smoke_waypoint_seen: Dictionary={}

func _ready() -> void:
	_build_ui()
	moderate_smoke="--moderate-live-smoke" in OS.get_cmdline_user_args()
	live_smoke=moderate_smoke or "--profile-live-smoke" in OS.get_cmdline_user_args()
	smoke=live_smoke or "--preview-smoke" in OS.get_cmdline_user_args()
	moderate_enabled=moderate_smoke or not smoke
	await get_tree().process_frame
	var directory:=_unpack()
	if directory.is_empty():
		_fail("Candidate package unavailable or damaged.")
		return
	var problem:=_build_room(directory)
	if not problem.is_empty():
		_fail(problem)
		return
	if moderate_enabled:
		var crouch_problem:=_load_moderate(directory)
		if not crouch_problem.is_empty():
			_fail(crouch_problem)
			return
	var profile_path:="res://contact_profiles.json"
	if FileAccess.file_exists(profile_path):
		var identities: Dictionary={}
		for id in CARDINAL:
			identities[id]={"source_id":clips[id]["source_id"],"sha256":clips[id]["sha256"]}
		if not contact_library.load_report(Assembly._read(profile_path),identities):
			_fail("Invalid source-bound contact profile library.")
			return
		live_profiles=true
		print("V2_LIVE_PROFILE_READY directions=8")
	elif live_smoke or not smoke:
		_fail("Missing verified contact profile library.")
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	for entry in actors:
		var equipment:=Equipment.new()
		if not equipment.bind(entry["actor"],entry["skeleton"],entry["mounts"]):
			_fail("Equipment slot binding failed.")
			return
		entry["equipment"]=equipment
	if moderate_smoke:
		equipment_review_dir=OS.get_environment("SE_EQUIPMENT_REVIEW_OUT")
		if equipment_review_dir.is_empty() or DirAccess.make_dir_recursive_absolute(equipment_review_dir)!=OK:
			_fail("Missing equipment review output directory.")
			return
		var a: Equipment=actors[0]["equipment"]
		var b: Equipment=actors[1]["equipment"]
		var other:=b.visibility()
		if not a.set_visible("helmet",false) or a.visibility()["helmet"]!=false or b.visibility()!=other or a.set_visible("unknown",false) or not a.set_visible("helmet",true):
			_fail("Equipment slot isolation failed.")
			return
		RenderingServer.frame_post_draw.connect(_equipment_frame)
		print("V2_EQUIPMENT_SLOT_ISOLATION PASS actors=2")
	for entry in actors:
		var p: Vector2=entry["start"]
		var clearance:=Clearance.new(get_world_3d().direct_space_state,map,float(entry["radius"]),float(entry["height"]))
		if not clearance.segment_clear(p,p):
			_fail("Spawn clearance failed.")
			return
		entry["clearance"]=clearance
		entry["door_route"]=DoorRoute.new(clearance,door_runtime,float(entry["radius"]))
		entry["plan"]=Plan.new(p,clearance.segment_clear,entry["door_route"].validate)
		entry["follower"]=Follower.new(p,clearance.segment_clear,entry["door_route"].validate)
		entry["action_runner"]=Actions.new()
		entry["stance"]=Stance.new()
		entry["pose_transition"]=PoseTransition.new()
		entry["contact_runtime"]=ContactLibrary.Runtime.new()
		entry["crouch_runtime"]=ContactLibrary.Runtime.new()
		entry["floor_guard"]=FloorGuard.new()
		entry["follower"].facing_rad=float(entry["facing"])
		_pose(entry,"idle",0.0,0.0)
	visibility_field=Visibility.new()
	if not visibility_field.configure(get_world_3d().direct_space_state,map):
		_fail("Visibility field initialization failed.")
		return
	fog_overlay=Fog.new()
	add_child(fog_overlay)
	if not fog_overlay.configure(visibility_field,map):
		_fail("Fog overlay initialization failed.")
		return
	if not _configure_mission_catalog():
		_fail("Invalid developer mission catalog or selected definition.")
		return
	if moderate_enabled and not _build_civilians(directory):
		_fail("Civilian candidate initialization failed.")
		return
	civilian_active=not smoke
	mission_enabled=not smoke
	# Preserve baseline render/animation comparisons. Normal preview enables fog.
	fog_overlay.visible=not smoke
	visibility_elapsed=1.0
	ready_to_play=true
	status.text="Planning | Drag a route from the selected operator."
	print("V2_ANDROID_PREVIEW_READY actors=2")
	if moderate_smoke and get_tree().has_meta("v2_mission_restart_probe"):
		ready_to_play=false
		call_deferred("_verify_mission_restart")

# Run after the native skeleton and attachment transforms have been rendered.
func _equipment_frame() -> void:
	if not ready_to_play or equipment_review_failed:
		return
	for entry in actors:
		var equipment: Equipment=entry["equipment"]
		var problem:=equipment.inspect()
		if not problem.is_empty():
			equipment_review_failed=true
			_fail(problem)
			return
	var label: String=""
	if smoke_stance_stage==0 and smoke_directional and running and smoke_live_frames>30:
		label="gameplay-standing"
	elif smoke_stance_stage==2 and running and smoke_moderate_frames>30:
		label="gameplay-crouched"
	elif arrival_smoke and arrival_pause_done and running and mission.status=="active":
		label="mission-arrival"
	if not label.is_empty() and not equipment_frames.has(label):
		var image:=get_viewport().get_texture().get_image()
		if not _save_equipment_frame(label,image):
			equipment_review_failed=true
			_fail("Missing equipped gameplay frame.")

func _save_equipment_frame(label: String,image: Image) -> bool:
	if image==null or image.is_empty():
		return false
	var path:=equipment_review_dir.path_join(label+".png")
	if image.save_png(path)!=OK:
		return false
	var digest:=FileAccess.get_sha256(path)
	if digest.length()!=64:
		return false
	equipment_frames[label]=digest
	print("V2_EQUIPMENT_FRAME ",label," sha256=",digest)
	return true

func _finish_equipment_review() -> void:
	if equipment_review_failed:
		return
	# Same real room/lighting and actors; a final oblique camera is diagnostic
	# only. It never changes the playable camera or any simulation state.
	if not equipment_frames.has("gameplay-standing") or not equipment_frames.has("gameplay-crouched"):
		_fail("Missing gameplay equipment review frames.")
		return
	var entry: Dictionary=actors[1]
	var actor: Node3D=entry["actor"]
	var equipment: Equipment=entry["equipment"]
	var focus:=actor.global_position+Vector3(0,0.85,0)
	camera.size=2.8
	camera.position=focus+Vector3(-1.2,3.8,1.7)
	camera.look_at(focus)
	for i in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var equipped:=get_viewport().get_texture().get_image()
	if not _save_equipment_frame("oblique-equipped",equipped):
		_fail("Missing oblique equipment frame.")
		return
	var saved_pose:=WorldContact.capture(entry["skeleton"])
	var other: Equipment=actors[0]["equipment"]
	var other_visibility:=other.visibility()
	for id in equipment.slot_ids():
		if not equipment.set_visible(id,false):
			_fail("Cannot hide equipment control.")
			return
	for i in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var control:=get_viewport().get_texture().get_image()
	for id in equipment.slot_ids():
		if not equipment.set_visible(id,true):
			_fail("Cannot restore equipment control.")
			return
	if control==null or control.is_empty() or equipped.get_size()!=control.get_size() or WorldContact.capture(entry["skeleton"])!=saved_pose or other.visibility()!=other_visibility:
		_fail("Equipment visibility changed unrelated state.")
		return
	var changed:=0
	for x in range(5,equipped.get_width(),5):
		for y in range(5,equipped.get_height(),5):
			var a:=equipped.get_pixel(x,y)
			var b:=control.get_pixel(x,y)
			if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.10:
				changed+=1
	if changed<20:
		_fail("Equipment did not visibly contribute to the oblique frame.")
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var evidence: Array[Dictionary]=[]
	for item in actors:
		var slots: Equipment=item["equipment"]
		var problem:=slots.inspect()
		if not problem.is_empty() or slots.samples<20 or slots.slot_ids()!=["helmet","vest"]:
			_fail("Incomplete equipment attachment evidence: "+problem)
			return
		evidence.append({"palette":item["palette"],"equipment":slots.evidence()})
	print("V2_EQUIPMENT_LIVE_REVIEW PASS ",JSON.stringify({"actors":evidence,"frames":equipment_frames,"changed_samples":changed,"approval":false}))
	camera_gestures.reset_view()
	ready_to_play=true
	smoke_stance_stage=5
	door_smoke_origin_other=actors[0]["follower"].position_m
	# Defer the route query to the next physics tick.
	door_smoke_settle=0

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

func _build_civilians(directory: String) -> bool:
	# Existing verified clothed rig without police kit; temporary review art.
	var folder:=directory.path_join("appearance-charcoal")
	var report:=Assembly._read(folder.path_join("clothed_report.json"))
	if report.get("status")!="candidate" or report.get("approval")!=false or report.get("rig")!="se_humanoid_v1":
		return false
	var height:=float(report.get("height_m",0))
	civilian_speed=_gait_speed("walk_forward")
	var spec:=mission_catalog.population(mission_session.selected_id)
	mission_entities=MissionEntities.new()
	add_child(mission_entities)
	if not mission_entities.configure(get_world_3d().direct_space_state,map,spec,civilian_speed,height,_operator_occupants):
		return false
	for id in mission_entities.ids():
		var entity:=mission_entities.state(id)
		var model:=Assembly._verified_model(folder.path_join("clothed_candidate.glb"),String(report.get("sha256","")),folder.path_join("validation.json"))
		if model==null:
			return false
		add_child(model)
		model.hide()
		var skeleton:=Assembly._find_skeleton(model)
		if skeleton==null or skeleton.get_bone_count()!=53:
			return false
		var indices: Dictionary={}
		for clip_id in ["idle","walk_forward"]:
			var clip: Dictionary=clips[clip_id]
			var mapping:=Motion._rest_map(clip["source"],skeleton)
			if mapping.size()!=53:
				return false
			indices[clip_id]=mapping
		model.position=Vector3(entity.position_m.x,0,entity.position_m.y)
		model.rotation.y=entity.yaw
		var visibility:=EntityVisibility.new()
		var pose:=PoseTransition.new()
		if not visibility.bind(model,height):
			return false
		civilian_models[id]={"model":model,"skeleton":skeleton,"indices":indices,"visibility":visibility,"pose":pose}
		if not _civilian_sample(id,"idle",0.0,0.0):
			return false
	for id in mission_entities.ids():
		civilian_picker.add_item(id.replace("_"," ").capitalize())
		civilian_picker.set_item_metadata(civilian_picker.item_count-1,id)
	return true

func _check_in_entity(id: String,owner: int) -> String:
	if mission_entities==null or owner<0 or owner>=actors.size():
		return "invalid"
	return mission_entities.check_in(id,_visibility_observers()[owner],visibility_field)

func _civilian_sample(id: String,clip_id: String,dt: float,phase_dt: float) -> bool:
	var clip: Dictionary=clips[clip_id]
	var row: Dictionary=civilian_models[id]
	return row["pose"].advance(clip_id,clip["source"],row["skeleton"],row["indices"][clip_id],clip["player"],clip["clip"],dt,phase_dt)

func _tick_civilian(delta: float,playing: bool) -> bool:
	if not civilian_active:
		return true
	mission_entities.active=true
	var distances:=mission_entities.tick(delta,playing)
	var observers:=_visibility_observers()
	for id in mission_entities.ids():
		var entity:=mission_entities.state(id)
		var row: Dictionary=civilian_models[id]
		var model: Node3D=row["model"]
		var travelled:=float(distances[id])
		if playing:
			model.position=Vector3(entity.position_m.x,0,entity.position_m.y)
			model.rotation.y=entity.yaw
			if not _civilian_sample(id,"walk_forward" if travelled>0.0 else "idle",delta,travelled/civilian_speed if travelled>0.0 else delta):
				return false
		if not row["visibility"].refresh(visibility_field,observers):
			return false
	return true

func _operator_occupants() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for entry in actors:
		var actor: Node3D=entry["actor"]
		result.append({"point":Vector2(actor.position.x,actor.position.z),"radius":float(entry["radius"])})
	return result

func _door_occupants() -> Array[Dictionary]:
	var result:=_operator_occupants()
	if civilian_active and mission_entities!=null:
		result.append_array(mission_entities.occupants())
	return result

# Thin textile layers only; no furniture proxy or change to physical clearance.
func _add_floor_textile(source: StandardMaterial3D,center: Vector2,extent: Vector2,tint: Color) -> void:
	var material:=source.duplicate() as StandardMaterial3D
	material.albedo_color=tint
	material.uv1_scale=Vector3(extent.x/0.6,extent.y/0.6,1.0)
	material.normal_scale=0.5
	var mesh:=PlaneMesh.new()
	mesh.size=extent
	mesh.material=material
	var rug:=MeshInstance3D.new()
	rug.name="TextileFloorLayer"
	rug.mesh=mesh
	rug.position=Vector3(center.x,0.004,center.y)
	rug.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rug)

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
	var interior:=InteriorCandidates.build(map,directory.path_join("interior-review"))
	if not interior["ok"]:
		return "Living room candidate placement or validation failed."
	map=interior["map"]
	add_child(interior["root"])
	var env:=Env.load_profile("res://editor/review/interior_presentation_profile.json",map)
	var floor_mat:=Materials.load_candidate(directory.path_join("bedroom-sources/wood_floor"),"wood_floor",1.7)
	var wall_mat:=Materials.load_candidate(directory.path_join("bedroom-sources/plaster_grey_04"),"plaster_grey_04",2.0)
	var textile:=Materials.load_candidate(directory.path_join("bedroom-sources/rough_linen"),"rough_linen",0.6)
	var paving:=Materials.load_candidate(directory.path_join("bedroom-sources/concrete_pavement"),"concrete_pavement",1.8)
	if not env["ok"] or floor_mat==null or wall_mat==null or textile==null or paving==null:
		return "Material or lighting validation failed."
	wall_mat.albedo_color=Color("#e5dfd3")
	wall_mat.normal_scale=0.65
	floor_mat.normal_scale=0.85
	var glass:=_paint(Color(0.70,0.83,0.89,0.20),0.18)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var visual_map:=Architecture.cutaway_document(map,{"south_bed":0.65,"south_hall":0.65,"east":1.1,"west":1.1})
	if visual_map.is_empty():
		return "Invalid presentation-only cutaway."
	paving.albedo_color=Color("#a1a09a")
	paving.normal_scale=0.55
	var architecture:=Architecture.build(visual_map,floor_mat,wall_mat,_paint(Color("#33363a"),0.78),{"terrace":paving})
	var details:=Architecture.build_details(visual_map,_paint(Color("#57483b"),0.62),_paint(Color("#c4b39d"),0.72),glass)
	var collision:=Collision.build(map)
	var day:=Rig.build(map,env["profile"],"day")
	for item in [architecture,details,collision,day]:
		if item==null:
			return "World construction failed."
		add_child(item)
	_add_floor_textile(textile,Vector2(3.5,2.85),Vector2(3.1,3.25),Color("#b2a38b"))
	_add_floor_textile(textile,Vector2(8.5,4.0),Vector2(1.75,3.4),Color("#c2b09a"))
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
		actors.append({"actor":actor,"skeleton":item["skeleton"],"mounts":item["mounts"],"palette":palette,"spawn_id":spawn["id"],"start":point,"radius":spawn["radius_m"],"height":item["height_m"],"facing":actor.rotation.y,"phase":0.0})
	var door_definition:=Assembly._read("res://editor/review/lighting_doors.json")
	door_runtime=Doors.new()
	add_child(door_runtime)
	if not door_runtime.configure(map,door_definition,_paint(Color("#716559"),0.75),_door_occupants):
		return "Invalid preview door configuration."
	var motion_dir:=directory.path_join("retarget-review")
	var report:=Assembly._read(motion_dir.path_join("retarget_report.json"))
	var quality:=Assembly._read(motion_dir.path_join("locomotion_quality_report.json"))
	var base:=Assembly._read(directory.path_join("appearance-navy/clothed_report.json"))
	if report.get("approval")!=false or quality.get("approval")!=false or report.get("target_sha256")!=base.get("sha256"):
		return "Motion source identity failed."
	var directional_dir:=directory.path_join("directional-retarget")
	var directional_report:=Assembly._read(directional_dir.path_join("retarget_report.json"))
	var directional_quality:=Assembly._read(directional_dir.path_join("directional_quality_report.json"))
	if directional_report.get("approval")!=false or directional_quality.get("approval")!=false or directional_report.get("source_family")!="100STYLE" or directional_report.get("target_sha256")!=base.get("sha256"):
		return "Directional source identity failed."
	var backward_dir:=directory.path_join("backward-retarget")
	var backward_report:=Assembly._read(backward_dir.path_join("retarget_report.json"))
	var backward_quality:=Assembly._read(backward_dir.path_join("backward_quality_report.json"))
	var backward_comparison:=Assembly._read(backward_dir.path_join("backward_contact_report.json"))
	if backward_report.get("approval")!=false or backward_quality.get("approval")!=false or backward_comparison.get("approval")!=false or backward_report.get("source_family")!="100STYLE_backward_review" or backward_report.get("target_sha256")!=base.get("sha256"):
		return "Backward alternative identity failed."
	var backward_rows: Array=backward_comparison["candidates"].filter(func(row): return row.get("id")=="walk_back_alt_1")
	if backward_rows.size()!=1 or int(backward_rows[0].get("passing",0))!=3 or backward_rows[0].get("approval")!=false:
		return "Backward alternative not qualified."
	for id in CLIPS:
		var is_directional: bool=id in CARDINAL
		var motion_folder:=directional_dir if is_directional else motion_dir
		var selected_report:=directional_report if is_directional else report
		var selected_quality:=directional_quality if is_directional else quality
		var source_id: String=id
		if id=="walk_back":
			source_id="walk_back_alt_1"
			motion_folder=backward_dir
			selected_report=backward_report
			selected_quality=backward_quality
		var rows: Array=selected_report["clips"].filter(func(row): return row.get("id")==source_id)
		var scores: Array=selected_quality["clips"].filter(func(row): return row.get("id")==source_id)
		if rows.size()!=1 or scores.size()!=1 or scores[0].get("status")!="calibration_candidate" or not scores[0].get("reasons",[]).is_empty():
			return "Motion is blocked: "+id
		if id=="walk_back" and (rows[0].get("source_window_frames")!=[3075.0,3112.0] or rows[0].get("source_recording")!="Neutral_BW"):
			return "Unexpected backward source window."
		var source:=Assembly._verified_model(motion_folder.path_join(source_id+".glb"),String(rows[0]["sha256"]),motion_folder.path_join(source_id+"-validation.json"))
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
		clips[id]={"player":player,"clip":player.get_animation(playable[0]),"source":skeleton,"indices":indices,"score":scores[0],"source_id":source_id,"sha256":rows[0]["sha256"]}
		if id=="walk_back":
			print("V2_BACKWARD_PREVIEW_READY ",source_id," ",rows[0]["sha256"])
		if is_directional:
			var expected: Array=scores[0]["expected_direction_xz"]
			var phase_info: Dictionary=scores[0].get("phase_alignment",{})
			var offset:=float(phase_info.get("phase_offset_cycles",-1.0))
			if offset<0.0 or offset>=1.0 or not is_finite(offset):
				return "Directional phase metadata missing."
			gait_axes[id]=Vector2(float(expected[0]),float(expected[1]))
			gait_speeds[id]=_gait_speed(id)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=8.7
	add_child(camera)
	var focus:=Vector3(7.5,0,4.0)
	camera.position=focus+Vector3(0,18,10.3923)
	camera.look_at(focus)
	camera.current=true
	camera_gestures=CameraGestures.new(camera,Map.rect(map["bounds_m"]))
	route_mesh=MeshInstance3D.new()
	add_child(route_mesh)
	route_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	route_material.albedo_color=Color.WHITE
	route_material.no_depth_test=false
	route_material.vertex_color_use_as_albedo=true
	route_geometry.clear_surfaces()
	route_mesh.mesh=route_geometry
	return ""

# Resolve using the rig's actual anatomical axes, not screen-left/right.
# A 3D yaw maps +Z toward +X; the corresponding XZ Vector2 rotation is negative.
# Load only qualified derived clips and independent crouch correction profiles.
func _load_moderate(directory: String) -> String:
	var folder:=directory.path_join("crouch-retarget")
	var inputs:=Assembly._read(folder.path_join("crouch_blend_inputs.json"))
	var review:=Assembly._read(folder.path_join("crouch_blend_report.json"))
	var idle_dir:=directory.path_join("moderate-idle-retarget")
	var idle:=Assembly._read(idle_dir.path_join("moderate_idle_quality.json"))
	var transition:=Assembly._read(idle_dir.path_join("moderate_transition_report.json"))
	var base:=Assembly._read(directory.path_join("appearance-navy/clothed_report.json"))
	if inputs.get("approval")!=false or review.get("approval")!=false or idle.get("approval")!=false or transition.get("approval")!=false or inputs.get("family")!="moderate_crouch" or review.get("family")!="moderate_crouch" or inputs.get("target_sha256")!=base.get("sha256") or idle.get("target_sha256")!=base.get("sha256"):
		return "Moderate crouch source identity failed."
	if int(review.get("passing",0))!=8 or int(transition.get("passing",0))!=16 or idle.get("status")!="calibration_candidate" or not idle.get("reasons",["missing"]).is_empty() or transition.get("idle_sha256")!=idle.get("sha256"):
		return "Incomplete moderate crouch qualification."
	if not inputs.get("clips") is Array or inputs["clips"].size()!=4:
		return "Missing crouch direction inputs."
	var identities: Dictionary={}
	for id in CROUCH_CARDINAL:
		var rows: Array=inputs["clips"].filter(func(row):return row.get("id")==id)
		if rows.size()!=1:
			return "Invalid crouch clip identity."
		var row: Dictionary=rows[0]
		if row.get("approval")!=false or row.get("source_license")!="CC-BY-4.0":
			return "Unverified crouch source."
		var axis: Array=row["axis"]
		var speed:=float(row["speed_mps"])
		var offset:=float(row["phase_alignment"]["phase_offset_cycles"])
		if axis.size()!=2 or not is_finite(speed) or speed<0.12 or speed>1.5 or not is_finite(offset) or offset<0.0 or offset>=1.0:
			return "Invalid crouch calibration."
		crouch_axes[id]=Vector2(float(axis[0]),float(axis[1]))
		crouch_speeds[id]=speed
		identities[id]={"source_id":id,"sha256":row["sha256"]}
		if not _load_moderate_clip(folder,id,String(row["sha256"]),row):
			return "Crouch clip import failed: "+id
	if transition.get("source_clips")!=identities or not crouch_library.load_report(review,identities):
		return "Invalid crouch profile identity."
	if idle.get("id")!="crouch_idle_moderate" or idle.get("source_license")!="CC0-1.0" or not _load_moderate_clip(idle_dir,"crouch_idle_moderate",String(idle["sha256"]),idle):
		return "Moderate idle import failed."
	print("V2_MODERATE_PREVIEW_READY directions=8 transitions=16")
	return ""

func _load_moderate_clip(folder: String,id: String,digest: String,score: Dictionary) -> bool:
	var model:=Assembly._verified_model(folder.path_join(id+".glb"),digest,folder.path_join(id+"-validation.json"))
	if model==null:
		return false
	add_child(model)
	model.hide()
	var player:=Motion._player(model)
	var skeleton:=Assembly._find_skeleton(model)
	if player==null or skeleton==null:
		return false
	var playable: Array[StringName]=[]
	for name in player.get_animation_list():
		if name!=&"RESET":
			playable.append(name)
	if playable.size()!=1:
		return false
	var indices: Array[PackedInt32Array]=[]
	for entry in actors:
		var mapping:=Motion._rest_map(skeleton,entry["skeleton"])
		if mapping.size()!=53:
			return false
		indices.append(mapping)
	player.play(playable[0])
	player.pause()
	clips[id]={"player":player,"clip":player.get_animation(playable[0]),"source":skeleton,"indices":indices,"score":score,"source_id":id,"sha256":digest}
	return true

func _idle_clip(crouched: bool) -> String:
	return ("crouch_idle_moderate" if moderate_enabled else "crouch_idle") if crouched else "idle"

# Only run on freshly sampled poses. Tactical hold never calls this.
func _moderate_floor(entry: Dictionary,dt: float,engaged: bool) -> bool:
	if not moderate_enabled:
		return true
	var guard: FloorGuard=entry["floor_guard"]
	if not engaged and guard.lift_m<=0.000001:
		return true
	return guard.apply(entry["skeleton"],entry["actor"],dt)

func _mix(displacement: Vector2,facing: float,moderate: bool=false) -> Dictionary:
	if displacement.length_squared()<0.00000001:
		return {"weights":{"crouch_forward_mocap":1.0},"speed":crouch_speeds["crouch_forward_mocap"]} if moderate else {"weights":{"walk_forward_mocap":1.0},"speed":_gait_speed("walk_forward_mocap")}
	return PoseTransition.directional_mix(displacement,facing,crouch_axes if moderate else gait_axes,crouch_speeds if moderate else gait_speeds)

func _pose_movement(entry: Dictionary,mix: Dictionary,dt: float,distance: float,moderate: bool=false) -> bool:
	var states: Array[Dictionary]=[]
	var i:=actors.find(entry)
	var speeds: Dictionary=crouch_speeds if moderate else gait_speeds
	for id in (CROUCH_CARDINAL if moderate else CARDINAL):
		if not mix["weights"].has(id):
			continue
		var state: Dictionary=clips[id]
		states.append({"source":state["source"],"player":state["player"],"clip":state["clip"],"mapping":state["indices"][i],"weight":mix["weights"][id],"speed":speeds[id],"offset":state["score"]["phase_alignment"]["phase_offset_cycles"]})
	return entry["pose_transition"].advance_directional(states,entry["skeleton"],dt,distance)

# Verify a serialized profile by sampling the same original blend on either
# equipped rig. Corrected body stride is independent of the source phase clock.
func _replay_contact_profile(entry: Dictionary,mix: Dictionary,direction: Vector2,step: float,profile: Dictionary) -> Dictionary:
	var original=entry["pose_transition"]
	var skeleton: Skeleton3D=entry["skeleton"]
	var actor: Node3D=entry["actor"]
	var saved:=WorldContact.capture(skeleton)
	entry["pose_transition"]=PoseTransition.new()
	var rows: Array[Dictionary]=[]
	var valid:=_pose_movement(entry,mix,PoseTransition.DURATION,0.0)
	var count:=int(profile["samples"])-1
	for i in range(count+1):
		if not valid:
			break
		if i>0:
			valid=_pose_movement(entry,mix,1.0/BlendReview.FPS,step)
		if not valid:
			break
		var phase:=float(i)/float(count)
		var left:=WorldContact.profile_offset(profile,"left",phase)
		var right:=WorldContact.profile_offset(profile,"right",phase)
		if not WorldContact.lift_pelvis(skeleton,actor,float(profile["lift_m"])) or not WorldContact.leg(skeleton,actor,"l",left) or not WorldContact.leg(skeleton,actor,"r",right):
			valid=false
			break
		var row:=BlendReview.sample(skeleton,actor)
		if row.is_empty():
			valid=false
			break
		rows.append(row)
	WorldContact.restore(skeleton,saved)
	entry["pose_transition"]=original
	if not valid:
		return {}
	return BlendReview.measure(rows,direction*step*float(profile["stride_scale"]))

# Run complete cycles on the actual equipped skeleton after the route smoke.
# This is a quantitative review, not a claim that the blended gait looks good.
func _review_blended_contact() -> bool:
	var entry: Dictionary=actors[1]
	var skeleton: Skeleton3D=entry["skeleton"]
	var actor: Node3D=entry["actor"]
	var original=entry["pose_transition"]
	var results: Array[Dictionary]=[]
	var corrected: Array[Dictionary]=[]
	var profiles: Array[Dictionary]=[]
	var directions: Array[Vector2]=[Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(1,-1),Vector2(0,-1),Vector2(-1,-1),Vector2(-1,0),Vector2(-1,1)]
	var labels:=["forward","forward_positive_x","positive_x","back_positive_x","back","back_negative_x","negative_x","forward_negative_x"]
	for j in range(directions.size()):
		var direction:=directions[j].normalized()
		var mix:=_mix(direction,0.0)
		if mix.is_empty():
			return false
		var stride:=0.0
		for id in mix["weights"]:
			var clip: Animation=clips[id]["clip"]
			stride+=float(mix["weights"][id])*float(gait_speeds[id])*clip.length
		var count:=roundi(stride/float(mix["speed"])*BlendReview.FPS)
		if count<20 or count>240 or not is_finite(stride):
			return false
		var step:=stride/float(count)
		var rows: Array[Dictionary]=[]
		var poses: Array[Dictionary]=[]
		entry["pose_transition"]=PoseTransition.new()
		if not _pose_movement(entry,mix,PoseTransition.DURATION,0.0):
			return false
		for i in range(count+1):
			if i>0 and not _pose_movement(entry,mix,1.0/BlendReview.FPS,step):
				return false
			var row:=BlendReview.sample(skeleton,actor)
			if row.is_empty():
				return false
			rows.append(row)
			poses.append(WorldContact.capture(skeleton))
		var result:=BlendReview.measure(rows,direction*step)
		if result.is_empty():
			return false
		result["direction"]=labels[j]
		result["weights"]=mix["weights"]
		result["stride_m"]=stride
		result["samples"]=rows.size()
		result["nominal_speed_mps"]=mix["speed"]
		results.append(result)
		print("V2_BLEND_CONTACT ",JSON.stringify(result))
		var trial:=WorldContact.evaluate(skeleton,actor,rows,poses,direction*step,result)
		if trial.is_empty():
			return false
		var revised: Dictionary=trial["result"]
		revised["direction"]=labels[j]
		revised["weights"]=mix["weights"]
		revised["baseline_status"]=result["status"]
		revised["baseline_slip_mps"]=result["median_world_slip_mps"]
		revised["correction"]=trial["correction"]
		corrected.append(revised)
		print("V2_WORLD_CONTACT_CORRECTION ",JSON.stringify(revised))
		if revised["status"]!="calibration_candidate":
			return false
		var profile: Dictionary=trial["profile"]
		# Round trip through the actual JSON representation before replay.
		var decoded: Variant=JSON.parse_string(JSON.stringify(profile))
		if not decoded is Dictionary or not WorldContact.profile_valid(decoded):
			return false
		profile=decoded
		profile["direction"]=labels[j]
		profile["direction_xz"]=[direction.x,direction.y]
		profile["nominal_stride_m"]=stride
		profile["weights"]=mix["weights"]
		var replay_results: Array[Dictionary]=[]
		for index in range(actors.size()):
			var measured:=_replay_contact_profile(actors[index],mix,direction,step,profile)
			if measured.is_empty() or measured["status"]!="calibration_candidate" or absf(float(measured["median_world_slip_mps"])-float(revised["median_world_slip_mps"]))>0.003:
				push_error("Persisted profile failed replay "+labels[j]+" actor="+str(index)+" "+str(measured))
				return false
			replay_results.append({"actor":index,"median_world_slip_mps":measured["median_world_slip_mps"],"status":measured["status"]})
		profile["replay"]=replay_results
		profiles.append(profile)
		print("V2_CONTACT_PROFILE_REPLAY ",labels[j]," actors=2 passing=2")
	entry["pose_transition"]=original
	var file:=FileAccess.open("user://blend_contact_report.json",FileAccess.WRITE)
	if file==null:
		return false
	file.store_string(JSON.stringify({"schema":2,"approval":false,"sample_fps":BlendReview.FPS,"directions":results,"corrected_candidates":corrected}))
	file.close()
	print("V2_BLEND_CONTACT_REVIEW PASS reviewed=",results.size()," approved=0 blocked=",results.filter(func(row): return row["status"]=="blocked").size())
	print("V2_WORLD_CONTACT_REVIEW PASS reviewed=",corrected.size()," approved=0 blocked=",corrected.filter(func(row): return row["status"]=="blocked").size())
	var identities: Dictionary={}
	for id in CARDINAL:
		identities[id]={"source_id":clips[id]["source_id"],"sha256":clips[id]["sha256"]}
	var profile_path:=OS.get_environment("SE_CONTACT_PROFILE_OUT")
	if profile_path.is_empty():
		profile_path="user://contact_profiles.json"
	var profile_file:=FileAccess.open(profile_path,FileAccess.WRITE)
	if profile_file==null:
		return false
	profile_file.store_string(JSON.stringify({"schema":1,"approval":false,"source_clips":identities,"profiles":profiles}))
	profile_file.close()
	print("V2_CONTACT_PROFILE_REVIEW PASS directions=",profiles.size()," actors=2 approved=0")
	return results.size()==8 and corrected.size()==8 and profiles.size()==8

func _gait_speed(id: String) -> float:
	var score: Dictionary=clips[id]["score"]
	return float(score["estimated_speed_mps"])*float(score.get("direction_dot",1.0))

func _pose(entry: Dictionary,id: String,dt: float,phase_dt: float) -> void:
	var state: Dictionary=clips[id]
	var i:=actors.find(entry)
	if not entry["pose_transition"].advance(id,state["source"],entry["skeleton"],state["indices"][i],state["player"],state["clip"],dt,phase_dt):
		_fail("Invalid animation transition input.")

func _hud_theme() -> Theme:
	var theme:=Theme.new()
	theme.default_font_size=16
	for type in ["Button","OptionButton"]:
		for state_name in ["normal","hover","pressed","disabled","focus"]:
			var style:=StyleBoxFlat.new()
			style.bg_color=Color("#171f27") if state_name in ["normal","disabled"] else Color("#233c4c")
			style.border_color=Color("#4da8cc") if state_name in ["hover","pressed","focus"] else Color("#46525b")
			style.set_border_width_all(1)
			style.set_corner_radius_all(6)
			style.content_margin_left=9
			style.content_margin_right=9
			style.content_margin_top=5
			style.content_margin_bottom=5
			theme.set_stylebox(state_name,type,style)
		theme.set_color("font_color",type,Color("#e7edf2"))
		theme.set_color("font_disabled_color",type,Color("#89939b"))
	theme.set_color("font_color","Label",Color("#edf1f4"))
	theme.set_color("font_outline_color","Label",Color("#10161c"))
	theme.set_constant("outline_size","Label",5)
	return theme

func _build_ui() -> void:
	var layer:=CanvasLayer.new()
	add_child(layer)
	var panel:=VBoxContainer.new()
	layer.add_child(panel)
	var margin:=MarginContainer.new()
	layer.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,12)
	var layout:=VBoxContainer.new()
	layout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	margin.add_child(layout)
	layout.theme=_hud_theme()
	panel.reparent(layout,false)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_theme_constant_override("separation",4)
	var spacer:=Control.new()
	spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	var footer:=VBoxContainer.new()
	footer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation",4)
	layout.add_child(footer)
	status=Label.new()
	status.text="Loading V2 developer preview..."
	status.add_theme_font_size_override("font_size",16)
	panel.add_child(status)
	var row:=HBoxContainer.new()
	panel.add_child(row)
	for item in [["Navy","0"],["Charcoal","1"],["Play / Pause","toggle"],["Clear route","clear"],["Camera","camera"],["Reset view","reset_view"]]:
		var button:=Button.new()
		button.text=item[0]
		button.custom_minimum_size=Vector2(130,56)
		var command: String=item[1]
		button.pressed.connect(func(): commands.append(command))
		row.add_child(button)
		if command=="camera":
			camera_button=button
	var edit_row:=HBoxContainer.new()
	panel.add_child(edit_row)
	for item in [["Edit route","edit"],["Insert node","insert"],["Delete node","delete"],["Crouch / Stand","stance"],["Cancel action route","cancel_door"]]:
		var button:=Button.new()
		button.text=item[0]
		button.custom_minimum_size=Vector2(130,56)
		var command: String=item[1]
		button.pressed.connect(func(): commands.append(command))
		edit_row.add_child(button)
		match command:
			"edit": edit_button=button
			"insert": insert_button=button
			"delete": delete_button=button
			"stance": stance_button=button
	extend_button=Button.new()
	extend_button.text="Extend route"
	extend_button.custom_minimum_size=Vector2(130,56)
	extend_button.pressed.connect(func(): commands.append("extend"))
	edit_row.add_child(extend_button)
	insert_button.hide()
	delete_button.hide()
	go_button=Button.new()
	go_button.text="Send go code"
	go_button.custom_minimum_size=Vector2(130,56)
	go_button.pressed.connect(func(): commands.append("go_signal"))
	row.add_child(go_button)
	go_button.hide()
	action_panel=VBoxContainer.new()
	panel.add_child(action_panel)
	var action_row:=HBoxContainer.new()
	action_panel.add_child(action_row)
	wait_seconds=SpinBox.new()
	wait_seconds.min_value=0.1
	wait_seconds.max_value=30.0
	wait_seconds.step=0.1
	wait_seconds.value=1.0
	wait_seconds.suffix=" s"
	action_row.add_child(wait_seconds)
	for item in [["Wait","wait"],["Fixed facing","fixed"],["Look at point","look"],["Slice the Pie","pie"],["Release facing","release"],["Go gate","go"]]:
		var button:=Button.new()
		button.text=item[0]
		button.custom_minimum_size=Vector2(100,48)
		var command: String="action_"+item[1]
		button.pressed.connect(func(): commands.append(command))
		action_row.add_child(button)
	var sequence_row:=HBoxContainer.new()
	action_panel.add_child(sequence_row)
	for item in [["Crouch here","action_crouch"],["Stand here","action_stand"]]:
		var button:=Button.new()
		button.text=item[0]
		button.custom_minimum_size=Vector2(120,48)
		var command: String=item[1]
		button.pressed.connect(func(): commands.append(command))
		sequence_row.add_child(button)
	action_options=OptionButton.new()
	action_options.custom_minimum_size=Vector2(220,48)
	sequence_row.add_child(action_options)
	for item in [["Earlier","earlier"],["Later","later"],["Remove action","remove"]]:
		var button:=Button.new()
		button.text=item[0]
		button.custom_minimum_size=Vector2(100,48)
		var command: String="action_"+item[1]
		button.pressed.connect(func(): commands.append(command))
		sequence_row.add_child(button)
	var door_row:=HBoxContainer.new()
	action_panel.add_child(door_row)
	for item in [["Open door","action_door_open"],["Close door","action_door_close"]]:
		var button:=Button.new()
		button.text=item[0]
		button.custom_minimum_size=Vector2(130,48)
		var command: String=item[1]
		button.pressed.connect(func(): commands.append(command))
		door_row.add_child(button)
	var civilian_row:=HBoxContainer.new()
	action_panel.add_child(civilian_row)
	civilian_picker=OptionButton.new()
	civilian_picker.custom_minimum_size=Vector2(160,48)
	civilian_row.add_child(civilian_picker)
	var check_button:=Button.new()
	check_button.text="Check in civilian"
	check_button.custom_minimum_size=Vector2(150,48)
	check_button.pressed.connect(func(): commands.append("action_check_in"))
	civilian_row.add_child(check_button)
	action_panel.hide()
	var hint:=Label.new()
	hint.text="DEV PREVIEW | provisional assets | not a finished mission"
	panel.add_child(hint)
	equipment_label=Label.new()
	equipment_label.text="Equipment: loading"
	panel.add_child(equipment_label)
	door_label=Label.new()
	door_label.text="Door: loading"
	panel.add_child(door_label)
	fog_button=Button.new()
	fog_button.text="Fog of war"
	fog_button.custom_minimum_size=Vector2(130,48)
	fog_button.pressed.connect(func(): commands.append("fog"))
	panel.add_child(fog_button)
	var mission_row:=HBoxContainer.new()
	panel.add_child(mission_row)
	mission_label=Label.new()
	mission_label.text="Mission: loading"
	mission_row.add_child(mission_label)
	var restart:=Button.new()
	restart.text="Restart mission"
	restart.custom_minimum_size=Vector2(150,48)
	mission_row.add_child(restart)
	mission_restart_dialog=ConfirmationDialog.new()
	mission_restart_dialog.title="Restart mission?"
	mission_restart_dialog.dialog_text="Discard current routes and mission progress?"
	mission_restart_dialog.confirmed.connect(func(): commands.append("load_mission:"+pending_mission_id))
	add_child(mission_restart_dialog)
	restart.pressed.connect(func(): _confirm_mission(mission_session.selected_id if mission_session!=null else ""))
	mission_picker=OptionButton.new()
	mission_picker.custom_minimum_size=Vector2(180,48)
	mission_row.add_child(mission_picker)
	var load_button:=Button.new()
	load_button.text="Load mission"
	load_button.custom_minimum_size=Vector2(125,48)
	mission_row.add_child(load_button)
	load_button.pressed.connect(func(): 
		if mission_picker.selected>=0 and mission_session!=null:
			_confirm_mission(String(mission_picker.get_item_metadata(mission_picker.selected)))
	)
	mission_attempt_label=Label.new()
	panel.add_child(mission_attempt_label)
	mission_goal_label=Label.new()
	panel.add_child(mission_goal_label)
	mission_label.reparent(panel,false)
	var details:=VBoxContainer.new()
	details.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_child(details)
	for item in [hint,equipment_label,door_label,fog_button,mission_row,mission_attempt_label]:
		item.reparent(details,false)
	details.hide()
	var details_button:=Button.new()
	details_button.text="Mission / tools"
	details_button.custom_minimum_size=Vector2(128,48)
	details_button.pressed.connect(func(): details.visible=not details.visible)
	row.add_child(details_button)
	action_panel.reparent(footer,false)
	edit_row.reparent(footer,false)
	edit_row.alignment=BoxContainer.ALIGNMENT_CENTER
	for container in [row,edit_row,action_panel,action_row,sequence_row,door_row,civilian_row,mission_row]:
		container.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for item in row.get_children():
		if item is Button:
			item.custom_minimum_size=Vector2(112,48)
	for item in edit_row.get_children():
		if item is Button:
			item.custom_minimum_size=Vector2(112,48)

func _unhandled_input(event: InputEvent) -> void:
	if not ready_to_play:
		return
	if event is InputEventScreenTouch:
		events.append({"type":"cancel" if event.canceled else ("down" if event.pressed else "up"),"point":event.position,"id":event.index})
	elif event is InputEventScreenDrag:
		events.append({"type":"drag","point":event.position,"id":event.index})
	elif not OS.has_feature("mobile"):
		if event is InputEventMouseButton and camera_mode and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			events.append({"type":"zoom","point":event.position,"id":0,"factor":0.9 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/0.9})
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			events.append({"type":"down" if event.pressed else "up","point":event.position,"id":0})
		elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			events.append({"type":"drag","point":event.position,"id":0})

func _world_point(screen: Vector2) -> Vector2:
	var origin:=camera.project_ray_origin(screen)
	var direction:=camera.project_ray_normal(screen)
	var p:=origin+direction*(-origin.y/direction.y)
	return Vector2(p.x,p.z)

func _screen_point(p: Vector2) -> Vector2:
	return camera.unproject_position(Vector3(p.x,0,p.y))

func _reset_pointer() -> void:
	dragging=false
	pointer=-1
	drag_offset=Vector2.ZERO

func _reset_edit() -> void:
	_reset_pointer()
	edit_mode=false
	extend_mode=false
	insert_mode=false
	selected_node=-1
	action_pick=""

func _pick_node(plan,screen: Vector2) -> int:
	var best:=NODE_PICK_PX
	var id:=-1
	for node in plan.snapshot():
		var distance:=screen.distance_to(_screen_point(node["point"]))
		if distance<best:
			best=distance
			id=int(node["id"])
	return id

func _insert_at(plan,screen: Vector2) -> int:
	var best:=SEGMENT_PICK_PX
	var before_id:=-1
	var chosen:=Vector2.ZERO
	var previous: Vector2=plan.anchor()
	for node in plan.snapshot():
		var point: Vector2=node["point"]
		var a:=_screen_point(previous)
		var b:=_screen_point(point)
		if a.distance_squared_to(b)>0.0001:
			var near:=Geometry2D.get_closest_point_to_segment(screen,a,b)
			var distance:=near.distance_to(screen)
			if distance<best and near.distance_to(a)>5.0 and near.distance_to(b)>5.0:
				best=distance
				before_id=int(node["id"])
				chosen=_world_point(near)
		previous=point
	return plan.insert_before(before_id,chosen) if before_id>=0 else -1

func _node_actions(plan,id: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for node in plan.snapshot():
		if int(node["id"])==id:
			for action in node["actions"]:
				result.append(action)
			break
	return result

func _append_action(action: Dictionary) -> bool:
	var plan=actors[selected]["plan"]
	var list:=_node_actions(plan,selected_node)
	list.append(action)
	if not Actions.valid_list(list) or not plan.set_actions(selected_node,list):
		status.text="Invalid or full waypoint action list."
		return false
	action_signature=""
	status.text="Waypoint action added."
	return true

func _handle_event(event: Dictionary) -> void:
	if camera_mode:
		if event["type"]=="zoom":
			camera_gestures.zoom_at(event["point"],float(event["factor"]))
		else:
			camera_gestures.handle(event)
		return
	var p:=_world_point(event["point"])
	var kind: String=event["type"]
	var id:=int(event["id"])
	if kind=="up" or kind=="cancel":
		if id==pointer:
			_reset_pointer()
		return
	if running or (mission_enabled and mission!=null and mission.terminal()):
		return
	if edit_mode:
		var entry: Dictionary=actors[selected]
		var plan=entry["plan"]
		if kind=="down" and pointer==-1:
			if not action_pick.is_empty():
				for node in plan.snapshot():
					if int(node["id"])==selected_node:
						var origin: Vector2=node["point"]
						var offset:=p-origin
						if offset.length()<0.05 or not p.is_finite():
							status.text="Choose a point away from the waypoint."
							return
						var angle:=atan2(offset.x,offset.y)
						if action_pick=="pie_start":
							pie_start=angle
							action_pick="pie_end"
							status.text="Slice the Pie | Tap the end direction."
							return
						if action_pick=="pie_end":
							if absf(angle_difference(pie_start,angle))<0.05:
								status.text="Choose a different end direction."
								return
							_append_action({"type":"pie","start":pie_start,"end":angle,"seconds":maxf(0.2,wait_seconds.value)})
						elif action_pick=="fixed":
							_append_action({"type":"fixed","angle":angle})
						else:
							_append_action({"type":"look","point":p})
						break
				action_pick=""
				return
			if insert_mode:
				selected_node=_insert_at(plan,event["point"])
				insert_mode=false
				status.text="Node inserted." if selected_node>=0 else "No valid segment at that position."
				return
			selected_node=_pick_node(plan,event["point"])
			if selected_node>=0:
				for node in plan.snapshot():
					if int(node["id"])==selected_node:
						drag_offset=node["point"]-p
						break
				pointer=id
				dragging=true
				status.text="Waypoint selected | Drag to reposition."
			else:
				status.text="Tap an existing waypoint to edit."
		elif kind=="drag" and dragging and id==pointer and selected_node>=0:
			status.text="Waypoint moved." if plan.move_node(selected_node,p+drag_offset) else "Blocked edit | Previous position preserved."
		return
	if kind=="down" and pointer==-1:
		if extend_mode:
			var nodes: Array=actors[selected]["plan"].snapshot()
			if not nodes.is_empty() and p.distance_to(nodes[-1]["point"])<0.40:
				pointer=id
				dragging=true
			else:
				status.text="Start extension at the last waypoint."
			return
		for i in range(actors.size()):
			var f=actors[i]["follower"]
			if f.position_m.distance_to(p)<0.55:
				selected=i
				if f.status!="idle":
					status.text="Pause and edit, or clear the previous route."
					return
				var plan=actors[i]["plan"]
				if not plan.snapshot().is_empty():
					status.text="Existing route retained | Use Edit route."
					return
				pointer=id
				dragging=true
				return
	elif kind=="drag" and dragging and id==pointer:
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
	if command=="restart_mission" or command.begins_with("load_mission:"):
		if mission_restarting or mission_session==null:
			return
		var target:=mission_session.selected_id if command=="restart_mission" else command.trim_prefix("load_mission:")
		if not mission_catalog.contains(target) or not mission_session.begin(target,mission):
			status.text="Invalid mission selection."
			return
		mission_restarting=true
		running=false
		tactical_hold=true
		ready_to_play=false
		_reset_edit()
		call_deferred("_reload_mission")
		return
	if mission_enabled and mission!=null and mission.terminal() and command not in ["fog","camera","reset_view","0","1"]:
		status.text="Mission ended | Restart to play again."
		return
	if command=="fog":
		if is_instance_valid(fog_overlay):
			fog_overlay.visible=not fog_overlay.visible
			visibility_elapsed=1.0
		return
	if command=="camera":
		_reset_pointer()
		camera_gestures.reset_gesture()
		camera_mode=not camera_mode
		status.text="Camera | Drag to pan, pinch to zoom." if camera_mode else "Planning | Camera locked."
		return
	if command=="reset_view":
		_reset_pointer()
		camera_gestures.reset_view()
		return
	if command in ["0","1"]:
		_reset_edit()
		selected=int(command)
		return
	var entry: Dictionary=actors[selected]
	var f=entry["follower"]
	var plan=entry["plan"]
	if command=="cancel_door":
		if running or f.status!="awaiting_action" or not (entry["action_runner"].pending_door() or entry["action_runner"].pending_check_in()):
			status.text="Pause a pending door or check-in action before cancelling its route."
			return
		door_runtime.abort_owner(selected)
		_reset_edit()
		entry["plan"]=Plan.new(f.position_m,entry["clearance"].segment_clear,entry["door_route"].validate)
		entry["follower"]=Follower.new(f.position_m,entry["clearance"].segment_clear,entry["door_route"].validate)
		entry["follower"].copy_facing(f)
		entry["action_runner"]=Actions.new()
		status.text="Action route cancelled. Door remains at its current angle."
		return
	if command=="stance":
		if f.status=="awaiting_action":
			status.text="Finish the pending waypoint sequence before changing stance manually."
			return
		var stance=entry["stance"]
		stance.request("stand" if stance.requested=="crouch" else "crouch")
		status.text="Stance queued: "+stance.requested+" | Play to apply." if not running else "Changing stance: "+stance.requested
		return
	if command=="go_signal":
		if running:
			go_pulse=true
		return
	if command.begins_with("action_") and edit_mode and not running and selected_node>=0:
		_reset_pointer()
		insert_mode=false
		action_pick=""
		var kind:=command.trim_prefix("action_")
		if kind=="pie":
			action_pick="pie_start"
			status.text="Slice the Pie | Tap the start direction, then the end."
		elif kind in ["fixed","look"]:
			action_pick=kind
			status.text="Tap a point to define the facing direction."
		elif kind=="wait":
			_append_action({"type":"wait","seconds":wait_seconds.value})
		elif kind in ["crouch","stand"]:
			_append_action({"type":"stance","value":kind})
		elif kind in ["door_open","door_close"]:
			for node in plan.snapshot():
				if int(node["id"])==selected_node:
					var id:=door_runtime.nearest(node["point"])
					if id.is_empty():
						status.text="Choose a waypoint near a door."
					else:
						_append_action({"type":"door","door_id":id,"target":"open" if kind=="door_open" else "closed"})
					break
		elif kind=="check_in":
			if mission_entities==null or civilian_picker.selected<0:
				status.text="No civilian identity selected."
				return
			var id:=String(civilian_picker.get_item_metadata(civilian_picker.selected))
			if mission_entities.state(id)==null:
				status.text="Unknown civilian."
				return
			_append_action({"type":"check_in","entity_id":id})
		elif kind in ["release","go"]:
			_append_action({"type":kind})
		elif kind in ["earlier","later","remove"]:
			var list:=_node_actions(plan,selected_node)
			var index:=action_options.selected
			if index>=0 and index<list.size():
				if kind=="remove":
					list.remove_at(index)
				else:
					var next:=index+(-1 if kind=="earlier" else 1)
					if next<0 or next>=list.size():
						return
					var item:=list[index]
					list[index]=list[next]
					list[next]=item
				if not plan.set_actions(selected_node,list):
					status.text="Edit rejected | Later route depends on this door action."
				action_signature=""
		return
	if command=="extend" and not running:
		var was_extending:=extend_mode
		_reset_edit()
		if was_extending:
			status.text="Route extension finished."
			return
		if f.status!="idle" or plan.snapshot().is_empty():
			status.text="Edit or draw a route before extending."
			return
		extend_mode=true
		status.text="Extend route | Drag from the last waypoint."
		return
	if command=="edit" and not running:
		_reset_pointer()
		if edit_mode:
			_reset_edit()
			return
		if f.status=="awaiting_action":
			status.text="Resolve the pending waypoint action first."
			return
		if f.status!="idle":
			if not plan.rebase_remaining(f.position_m,f.remaining_nodes()):
				status.text="Cannot rebase remaining route."
				return
			var replacement=Follower.new(f.position_m,entry["clearance"].segment_clear,entry["door_route"].validate)
			replacement.copy_facing(f)
			entry["follower"]=replacement
		if plan.snapshot().is_empty():
			status.text="Draw a route before editing."
			return
		edit_mode=true
		selected_node=-1
		status.text="Edit | Tap a waypoint or insert on a segment."
		return
	if command=="insert" and edit_mode and not running:
		_reset_pointer()
		insert_mode=not insert_mode
		action_pick=""
		selected_node=-1
		status.text="Tap a route segment to insert." if insert_mode else "Edit | Tap a waypoint."
		return
	if command=="delete" and edit_mode and not running and selected_node>=0:
		_reset_pointer()
		if plan.remove_node(selected_node):
			selected_node=-1
			status.text="Waypoint removed."
		else:
			status.text="Cannot remove waypoint: action or blocked shortcut."
		return
	if command=="clear" and not running:
		if f.status=="awaiting_action":
			status.text="Resolve the pending waypoint action first."
			return
		var unexecuted: Array=plan.snapshot() if f.status=="idle" else f.remaining_nodes()
		for node in unexecuted:
			if not node["actions"].is_empty():
				status.text="Route has actions | Explicit removal required."
				return
		_reset_edit()
		entry["plan"]=Plan.new(f.position_m,entry["clearance"].segment_clear,entry["door_route"].validate)
		entry["follower"]=Follower.new(f.position_m,entry["clearance"].segment_clear,entry["door_route"].validate)
		entry["follower"].copy_facing(f)
		return
	if command!="toggle":
		return
	_reset_edit()
	if running:
		for actor_entry in actors:
			actor_entry["follower"].pause()
		running=false
		tactical_hold=true
		if mission_enabled:
			mission.pause()
		status.text="Paused | Play to resume."
	else:
		var any:=false
		for actor_entry in actors:
			var follower=actor_entry["follower"]
			if follower.status=="idle":
				follower.load_route(actor_entry["plan"],_gait_speed("walk_forward_mocap"))
			if follower.resume() or follower.status=="awaiting_action" or actor_entry["stance"].pending():
				any=true
		running=any
		tactical_hold=not any
		if mission_enabled and any:
			mission.start()
		status.text="Executing routes" if any else "Draw a route first."

func _line(a: Vector2,b: Vector2,color: Color) -> void:
	route_geometry.surface_set_color(color)
	route_geometry.surface_add_vertex(Vector3(a.x,0.05,a.y))
	route_geometry.surface_add_vertex(Vector3(b.x,0.05,b.y))

func _ring(center: Vector2,radius: float,color: Color,sides: int=16) -> void:
	for j in range(sides):
		var a:=center+Vector2.from_angle(TAU*j/float(sides))*radius
		var b:=center+Vector2.from_angle(TAU*(j+1)/float(sides))*radius
		_line(a,b,color)

func _arc(center: Vector2,start: float,end: float,radius: float,color: Color) -> void:
	var previous:=center+Vector2(sin(start),cos(start))*radius
	_line(center,previous,color)
	for j in range(1,21):
		var angle:=lerp_angle(start,end,float(j)/20.0)
		var next:=center+Vector2(sin(angle),cos(angle))*radius
		_line(previous,next,color)
		previous=next
	_line(center,previous,color)

func _draw_routes() -> void:
	route_geometry.clear_surfaces()
	route_geometry.surface_begin(Mesh.PRIMITIVE_LINES,route_material)
	for i in range(actors.size()):
		var entry: Dictionary=actors[i]
		var f=entry["follower"]
		var plan=entry["plan"]
		var previous: Vector2=f.position_m if f.status!="idle" else plan.anchor()
		var nodes: Array=f.remaining_nodes() if f.status!="idle" else plan.snapshot()
		var color:=Color("#64e0f6") if i==selected else Color("#687a89")
		for node in nodes:
			var p: Vector2=node["point"]
			_line(previous,p,color)
			if i==selected and not running:
				var focused:=edit_mode and int(node["id"])==selected_node
				_ring(p,0.13 if focused else 0.065,Color("#ffd76a") if focused or not node["actions"].is_empty() else color,12)
				if not node["actions"].is_empty():
					_ring(p,0.17,Color("#ffd76a"),12)
				if focused:
					for action in node["actions"]:
						if action["type"]=="pie":
							_arc(p,float(action["start"]),float(action["end"]),0.8,Color("#ffd76a"))
			previous=p
		_ring(f.position_m,0.38 if i==selected else 0.29,color,24)
		var heading:=Vector2(sin(f.facing_rad),cos(f.facing_rad))
		_line(f.position_m,f.position_m+heading*0.6,Color("#ffd76a") if f.fixed_facing or f.look_target!=null else color)
		if i==selected and f.look_target is Vector2:
			_line(f.position_m,f.look_target,Color("#ffd76a"))
	if mission_enabled and not mission.terminal():
		var goal:=mission.current_goal()
		if goal.get("type")=="reach":
			_ring(goal["point"],float(goal["radius"]),Color("#b8d68b"),32)
	route_geometry.surface_end()
	camera_button.text="Lock camera" if camera_mode else "Camera"
	edit_button.disabled=running
	edit_button.text="Done editing" if edit_mode else "Edit route"
	extend_button.disabled=running or actors[selected]["follower"].status!="idle" or actors[selected]["plan"].snapshot().is_empty()
	extend_button.text="Done extending" if extend_mode else "Extend route"
	insert_button.visible=edit_mode and not running
	insert_button.text="Cancel insert" if insert_mode else "Insert node"
	delete_button.visible=edit_mode and not running and selected_node>=0
	action_panel.visible=edit_mode and not running and selected_node>=0
	if action_panel.visible:
		var list:=_node_actions(actors[selected]["plan"],selected_node)
		var signature:=str(selected)+":"+str(selected_node)+":"+str(list)
		if signature!=action_signature:
			action_signature=signature
			action_options.clear()
			for action in list:
				action_options.add_item(actors[selected]["action_runner"].label(action))
			if not list.is_empty():
				action_options.select(list.size()-1)
	go_button.visible=false
	for entry in actors:
		if running and entry["action_runner"].waiting_signal:
			go_button.show()
			break

func _visibility_observers() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for entry in actors:
		var actor: Node3D=entry["actor"]
		var stance=entry["stance"]
		var eye:=1.55 if stance.current=="stand" else (1.30 if moderate_enabled else 1.05)
		result.append({"point":Vector2(actor.position.x,actor.position.z),"yaw":wrapf(actor.rotation.y,-PI,PI),"height":eye})
	return result

func _update_visibility(delta: float) -> bool:
	if visibility_field==null or fog_overlay==null:
		return false
	fog_button.text="Fog: on" if fog_overlay.visible else "Fog: off"
	# Fixed-rate presentation sampling, not one ray per cell per frame.
	# Invalidate immediately on a settled door state change.
	visibility_elapsed+=delta
	var state:=door_runtime.state("door_a")
	if visibility_elapsed<0.20 and state==visibility_door_state:
		return true
	visibility_elapsed=0.0
	visibility_door_state=state
	return visibility_field.refresh(_visibility_observers()) and fog_overlay.update_mask()

func _physics_process(delta: float) -> void:
	if not ready_to_play:
		return
	for command in commands:
		_command(command)
	commands.clear()
	if not ready_to_play:
		events.clear()
		return
	for event in events:
		_handle_event(event)
	events.clear()
	if smoke and not smoke_started:
		smoke_started=true
		var start: Vector2=actors[1]["start"]
		var initial_pos:=camera.position
		var initial_size:=camera.size
		_command("camera")
		var view_center:=get_viewport().get_visible_rect().size*0.5
		_handle_event({"type":"down","point":view_center,"id":11})
		_handle_event({"type":"drag","point":view_center+Vector2(45,20),"id":11})
		if camera.position.distance_to(initial_pos)<0.05:
			_fail("Smoke camera pan failed.")
			return
		_handle_event({"type":"up","point":view_center,"id":11})
		_handle_event({"type":"down","point":view_center-Vector2(50,0),"id":11})
		_handle_event({"type":"down","point":view_center+Vector2(50,0),"id":12})
		_handle_event({"type":"drag","point":view_center+Vector2(100,0),"id":12})
		if camera.size>=initial_size or not actors[1]["plan"].snapshot().is_empty():
			_fail("Smoke pinch failed or mutated route.")
			return
		_handle_event({"type":"cancel","point":view_center,"id":11})
		_handle_event({"type":"up","point":view_center,"id":12})
		_command("reset_view")
		_command("camera")
		if camera.position!=initial_pos or camera.size!=initial_size or camera_mode:
			_fail("Smoke camera reset failed.")
			return
		print("V2_CAMERA_GESTURE_SMOKE PASS")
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
		var plan=actors[1]["plan"]
		var first_id:=int(plan.snapshot()[0]["id"])
		_handle_event({"type":"down","point":start_screen,"id":7})
		_handle_event({"type":"drag","point":goal_screen+Vector2(0,30),"id":7})
		_handle_event({"type":"up","point":goal_screen,"id":7})
		if plan.snapshot().size()!=1:
			_fail("Smoke appended accidental second route.")
			return
		_command("edit")
		_handle_event({"type":"down","point":goal_screen,"id":7})
		if selected_node!=first_id:
			_fail("Smoke failed to select original waypoint.")
			return
		var original: Vector2=plan.snapshot()[0]["point"]
		_handle_event({"type":"drag","point":blocked_screen,"id":7})
		if plan.snapshot()[0]["point"]!=original:
			_fail("Smoke moved waypoint through wall.")
			return
		var moved_screen:=_screen_point(start+Vector2(0.8,0.3))
		_handle_event({"type":"drag","point":moved_screen,"id":7})
		if plan.snapshot()[0]["point"].distance_to(start+Vector2(0.8,0.3))>0.002:
			_fail("Smoke valid waypoint drag failed.")
			return
		_handle_event({"type":"drag","point":goal_screen,"id":7})
		_handle_event({"type":"up","point":goal_screen,"id":7})
		_command("insert")
		var middle_screen:=_screen_point(start+Vector2(0.4,0))
		_handle_event({"type":"down","point":middle_screen,"id":7})
		_handle_event({"type":"up","point":middle_screen,"id":7})
		if plan.snapshot().size()!=2 or selected_node<=first_id or int(plan.snapshot()[1]["id"])!=first_id:
			_fail("Smoke waypoint insertion changed identity.")
			return
		_command("delete")
		if plan.snapshot().size()!=1 or int(plan.snapshot()[0]["id"])!=first_id:
			_fail("Smoke waypoint deletion changed identity.")
			return
		print("V2_ROUTE_EDITOR_SMOKE PASS")
		_handle_event({"type":"down","point":goal_screen,"id":7})
		_handle_event({"type":"up","point":goal_screen,"id":7})
		wait_seconds.value=0.3
		_command("action_wait")
		_command("action_fixed")
		var facing_screen:=_screen_point(start+Vector2(0.8,0.6))
		_handle_event({"type":"down","point":facing_screen,"id":7})
		_handle_event({"type":"up","point":facing_screen,"id":7})
		_command("action_pie")
		wait_seconds.value=0.4
		_handle_event({"type":"down","point":_screen_point(start+Vector2(1.4,0)),"id":7})
		_handle_event({"type":"up","point":goal_screen,"id":7})
		_handle_event({"type":"down","point":facing_screen,"id":7})
		_handle_event({"type":"up","point":facing_screen,"id":7})
		_command("action_go")
		var sequence:=_node_actions(plan,first_id)
		if sequence.size()!=4 or sequence[0]["type"]!="wait" or sequence[1]["type"]!="fixed" or sequence[2]["type"]!="pie" or sequence[3]["type"]!="go":
			_fail("Smoke contextual action sequence failed.")
			return
		_command("toggle")
		if not running:
			_fail("Smoke execution did not start.")
			return
	if smoke and not catalog_smoke and smoke_started and not smoke_paused:
		var follower=actors[1]["follower"]
		if follower.position_m.distance_to(actors[1]["start"])>0.2:
			smoke_paused=true
			_command("toggle")
			smoke_hold=follower.position_m
			smoke_pose_hold.clear()
			for entry in actors:
				var actor: Node3D=entry["actor"]
				smoke_pose_hold.append({"pose":WorldContact.capture(entry["skeleton"]),"phase":entry["pose_transition"].phase,"clip":entry["pose_transition"].clip_id,"yaw":actor.rotation.y})
			var original: Array=actors[1]["plan"].snapshot()
			_command("edit")
			if not edit_mode or actors[1]["plan"].anchor().distance_to(smoke_hold)>0.002 or actors[1]["plan"].snapshot()!=original:
				_fail("Smoke paused route rebase failed.")
				return
			print("V2_PAUSED_ROUTE_EDIT_SMOKE PASS")
	if smoke and not catalog_smoke and smoke_paused and not smoke_resumed:
		if running or actors[1]["follower"].position_m.distance_to(smoke_hold)>0.0001:
			_fail("Smoke pause failed.")
			return
		for i in range(actors.size()):
			var entry: Dictionary=actors[i]
			var held: Dictionary=smoke_pose_hold[i]
			var actor: Node3D=entry["actor"]
			if WorldContact.capture(entry["skeleton"])!=held["pose"] or entry["pose_transition"].phase!=held["phase"] or entry["pose_transition"].clip_id!=held["clip"] or actor.rotation.y!=held["yaw"]:
				_fail("Tactical pause changed a displayed pose, phase or facing.")
				return
		smoke_pause_ticks+=1
		if smoke_pause_ticks>=12:
			print("V2_TACTICAL_POSE_HOLD_SMOKE PASS actors=2")
			_command("toggle")
			smoke_resumed=true
			if not running:
				_fail("Smoke resume failed.")
				return
	if smoke and not catalog_smoke and smoke_resumed and running:
		var follower=actors[1]["follower"]
		var runner=actors[1]["action_runner"]
		if follower.status=="awaiting_action":
			smoke_action_ticks+=1
			if runner.waiting_signal and smoke_action_ticks>=30 and not smoke_go_sent:
				if not follower.fixed_facing or absf(follower.facing_rad)>0.01:
					_fail("Smoke facing action not applied.")
					return
				_command("go_signal")
				smoke_go_sent=true
	door_runtime.tick(delta,running)
	var active:=false
	var stance_blocked:=false
	for entry in actors:
		var f=entry["follower"]
		var actor: Node3D=entry["actor"]
		var stance=entry["stance"]
		if stance.pending():
			var was_pending: bool=stance.tick(delta,running)
			if running and was_pending:
				entry["contact_runtime"].reset()
				entry["crouch_runtime"].reset()
				_pose(entry,_idle_clip(stance.requested=="crouch"),delta,delta)
				if not _moderate_floor(entry,delta,true):
					_fail("Invalid stance floor correction.")
					return
				if f.status=="awaiting_action":
					status.text=entry["action_runner"].progress()
				active=true
			continue
		var crouched: bool=stance.current=="crouch"
		var moderate: bool=crouched and moderate_enabled
		var action_pending: bool=entry["action_runner"].tick(f,delta,running,go_pulse,stance,door_runtime,actors.find(entry),_check_in_entity.bind(actors.find(entry)))
		var before: Vector2=f.position_m
		var tangent: Vector2=f.next_displacement()
		var heading: float=f.facing_rad
		if not f.fixed_facing and f.look_target==null and tangent.length_squared()>0.00000001:
			heading=atan2(tangent.x,tangent.y)
		# Moderate movement uses the visible yaw for both cadence and pose.
		if moderate and running and not action_pending and not f.paused and tangent.length_squared()>0.00000001:
			actor.rotation.y=rotate_toward(actor.rotation.y,heading,delta*8.0)
		var planned_heading: float=actor.rotation.y if moderate else heading
		var mix:=_mix(tangent,planned_heading,moderate)
		var stride_scale:=1.0
		if (live_profiles and not crouched or moderate) and tangent.length_squared()>0.00000001:
			var planned: Dictionary=(crouch_library if moderate else contact_library).sample(tangent.rotated(planned_heading),0.0)
			if planned.is_empty():
				_fail("Invalid planned contact direction.")
				return
			stride_scale=float(planned["stride"])
		var speed:=float(clips["crouch_walk"]["score"]["estimated_speed_mps"]) if crouched and not moderate else float(mix["speed"])*stride_scale
		if mix.is_empty() or not f.set_speed_mps(speed):
			_fail("Invalid directional speed.")
			return
		var movement_delta:=delta
		if crouched and not moderate and running and not action_pending and not f.paused and tangent.length_squared()>0.00000001:
			if not Stance.forward_compatible(tangent,heading):
				f.pause()
				stance_blocked=true
				_pose(entry,"crouch_idle",delta,delta)
				continue
			actor.rotation.y=rotate_toward(actor.rotation.y,heading,delta*8.0)
			if not Stance.forward_compatible(tangent,actor.rotation.y):
				_pose(entry,"crouch_idle",delta,delta)
				active=true
				continue
			# End this tick at the waypoint rather than walking a second
			# segment using a forward-only animation with the old heading.
			movement_delta=minf(delta,(tangent.length()+0.000001)/speed)
		if moderate and tangent.length_squared()>0.00000001:
			movement_delta=minf(delta,(tangent.length()+0.000001)/speed)
		var travelled: float=f.tick(movement_delta) if running and not action_pending else 0.0
		actor.position=Vector3(f.position_m.x,0,f.position_m.y)
		if travelled>0 and crouched and not moderate:
			entry["contact_runtime"].reset()
			_pose(entry,"crouch_walk",delta,travelled/speed)
			if live_smoke and smoke_stance_stage==1 and entry==actors[1]:
				smoke_crouch_frames+=1
		elif travelled>0:
			if not moderate:
				actor.rotation.y=rotate_toward(actor.rotation.y,f.facing_rad,delta*8.0)
			# During turns use the actually displayed yaw, not the target
			# heading. A route corner never teleports the skeletal pose.
			var visual_heading: float=actor.rotation.y if live_profiles else f.facing_rad
			var actual_direction: Vector2=f.position_m-before
			if actual_direction.length_squared()<0.00000001:
				actual_direction=tangent
			mix=_mix(actual_direction,visual_heading,moderate)
			if live_profiles and not entry["pose_transition"].prepare_direction(entry["skeleton"],actual_direction.rotated(visual_heading)):
				_fail("Invalid displayed movement direction.")
				return
			if mix.is_empty() or not _pose_movement(entry,mix,delta,travelled/stride_scale,moderate):
				_fail("Invalid directional pose mix.")
				return
			if live_profiles:
				var state=entry["pose_transition"]
				var contact: Dictionary=(crouch_library if moderate else contact_library).sample(actual_direction.rotated(visual_heading),state.phase)
				var envelope:=smoothstep(0.0,1.0,float(state.elapsed)/PoseTransition.DURATION)
				if moderate:
					entry["crouch_runtime"].apply(entry["skeleton"],actor,contact,delta,envelope)
					if not _moderate_floor(entry,delta,true):
						_fail("Invalid moderate movement floor correction.")
						return
					if moderate_smoke and entry==actors[1]:
						if smoke_stance_stage==1:
							smoke_crouch_frames+=1
						elif smoke_stance_stage==2:
							smoke_moderate_frames+=1
							var weights: Dictionary=mix["weights"]
							if weights.size()==1:
								smoke_moderate_seen[weights.keys()[0]]=true
							elif weights.size()==2:
								var pair: Array=weights.keys()
								pair.sort()
								smoke_moderate_pairs[str(pair)]=true
							if float(contact.get("blend",0.0))>0.01 and float(contact.get("blend",0.0))<0.99:
								smoke_moderate_intermediate+=1
				else:
					entry["contact_runtime"].apply(entry["skeleton"],actor,contact,delta,envelope)
				if live_smoke and smoke_directional and not moderate and smoke_stance_stage==0 and entry==actors[1]:
					smoke_live_frames+=1
					if float(contact.get("blend",0.0))>0.01 and float(contact.get("blend",0.0))<0.99:
						smoke_intermediate+=1
					var feet:=BlendReview.sample(entry["skeleton"],actor)
					if feet.is_empty():
						_fail("Invalid live corrected skeleton.")
						return
					for key in feet:
						var position: Vector3=actor.to_global(feet[key])
						if smoke_previous_feet.has(key):
							var foot_step: float=position.distance_to(smoke_previous_feet[key])
							if foot_step>smoke_live_peak_step:
								smoke_live_peak_step=foot_step
								smoke_peak_context={"frame":smoke_live_frames,"foot":key,"weights":mix["weights"],"phase":state.phase,"yaw":visual_heading,"facing":f.facing_rad,"travelled":travelled,"transition_elapsed":state.elapsed,"direction_transitions":state.direction_transition_count}
							if foot_step>0.18:
								print("V2_LIVE_FOOT_STEP_EXCESS ",JSON.stringify({"step_m":foot_step,"context":smoke_peak_context}))
						smoke_previous_feet[key]=position
			if smoke and smoke_directional and smoke_stance_stage==0 and not moderate and entry==actors[1]:
				var weights: Dictionary=mix["weights"]
				if weights.size()==1:
					smoke_seen[weights.keys()[0]]=true
				elif weights.size()==2:
					var pair: Array=weights.keys()
					pair.sort()
					smoke_diagonal_seen[str(pair)]=true
		elif not tactical_hold and (running or f.status in ["idle","completed","blocked"]):
			entry["contact_runtime"].reset()
			entry["crouch_runtime"].reset()
			_pose(entry,_idle_clip(crouched),delta,delta)
			if not _moderate_floor(entry,delta,moderate):
				_fail("Invalid idle floor correction.")
				return
			if running and (f.fixed_facing or f.look_target!=null):
				actor.rotation.y=rotate_toward(actor.rotation.y,f.facing_rad,delta*8.0)
		if not f.paused or f.status=="awaiting_action":
			active=true
		if running and action_pending:
			var progress: String=entry["action_runner"].progress()
			if not progress.is_empty():
				status.text=progress
	go_pulse=false
	if not _tick_civilian(delta,running):
		_fail("Civilian simulation or visibility failed.")
		return
	if mission_enabled and running:
		_tick_mission(delta)
	if running and not active:
		running=false
		if mission_enabled:
			mission.pause()
		status.text="Crouch direction unsupported | Stand, then resume." if stance_blocked else "Route finished or blocked | clear to plan again."
	if (not smoke or smoke_stance_stage>=5) and not _update_visibility(delta):
		_fail("Visibility refresh failed.")
		return
	_draw_routes()
	if mission!=null:
		mission_label.text="Mission: %s | %d/%d | %.0fs left"%[mission.status.capitalize(),mission.completed,mission.total(),ceilf(mission.remaining_s())] if mission_enabled else "Mission: review mode"
		if not mission_enabled:
			mission_goal_label.text=""
		elif mission.status=="failed":
			mission_goal_label.text="Time limit reached | %d/%d objectives complete | Retry"%[mission.completed,mission.total()]
		elif mission.status=="succeeded":
			mission_goal_label.text="Mission complete | %.2fs | Replay"%mission.elapsed_s
		else:
			mission_goal_label.text=String(mission.current_goal().get("label","All objectives complete"))
		var best:=mission_session.best_seconds(mission_session.selected_id)
		mission_attempt_label.text="%s | Attempt %d | Best %s | Results %d"%[mission_catalog.title(mission_session.selected_id),mission_session.attempt_id,("%.2fs"%best) if best>=0.0 else "none",mission_session.history().size()]
	if door_label!=null:
		door_label.text="Door: "+door_runtime.state("door_a")
	if equipment_label!=null:
		var equipment: Equipment=actors[selected]["equipment"]
		var worn: Array[String]=[]
		var visible:=equipment.visibility()
		for id in equipment.slot_ids():
			if visible[id]:
				worn.append(String(id).capitalize())
		equipment_label.text="Equipment | "+String(actors[selected]["palette"]).capitalize()+": "+", ".join(worn)
	if stance_button!=null:
		var selected_stance=actors[selected]["stance"]
		stance_button.text="Stance: "+selected_stance.requested+(" (queued)" if selected_stance.pending() else "")
	if catalog_smoke:
		_catalog_smoke_tick()
		return
	if live_smoke and smoke_stance_stage>0:
		_stance_smoke_tick()
		return
	if smoke and smoke_directional and not running:
		var f=actors[1]["follower"]
		if smoke_seen.size()!=4 or smoke_diagonal_seen.size()!=4 or not f.fixed_facing or absf(f.facing_rad)>0.01 or f.position_m.distance_to(actors[1]["start"]+Vector2(0.8,0))>0.002:
			_fail("Directional movement smoke failed: "+str(smoke_seen)+" diagonals="+str(smoke_diagonal_seen))
			return
		print("V2_DIRECTIONAL_PREVIEW_SMOKE PASS ",smoke_seen)
		print("V2_DIAGONAL_BLEND_SMOKE PASS ",smoke_diagonal_seen)
		if live_smoke:
			var runtime=actors[1]["contact_runtime"]
			if not live_profiles or actors[1]["pose_transition"].direction_transition_count<4 or smoke_intermediate<5 or smoke_live_frames<30 or runtime.applied_frames<30 or smoke_live_peak_step>0.18 or runtime.rejected_frames>maxi(2,roundi(smoke_live_frames*0.05)):
				_fail("Live profile smoke failed: "+str({"frames":smoke_live_frames,"intermediate":smoke_intermediate,"applied":runtime.applied_frames,"rejected":runtime.rejected_frames,"peak_step_m":smoke_live_peak_step,"peak_context":smoke_peak_context}))
				return
			print("V2_LIVE_PROFILE_SMOKE PASS ",JSON.stringify({"frames":smoke_live_frames,"intermediate":smoke_intermediate,"applied":runtime.applied_frames,"rejected":runtime.rejected_frames,"peak_world_step_m":smoke_live_peak_step,"peak_context":smoke_peak_context,"direction_transitions":actors[1]["pose_transition"].direction_transition_count,"approval":false}))
		elif not _review_blended_contact():
			_fail("Native blended contact review failed to produce valid evidence.")
			return
		if live_smoke:
			_start_stance_smoke()
			return
		print("V2_ANDROID_PREVIEW_SMOKE PASS")
		get_tree().quit(0)
		return
	if smoke and smoke_resumed and not running:
		var goal: Vector2=actors[1]["start"]+Vector2(0.8,0)
		if actors[1]["follower"].position_m.distance_to(goal)>0.002 or not smoke_go_sent or smoke_action_ticks<30:
			_fail("Smoke route or action sequence failed.")
		else:
			var other=actors[0]["follower"]
			if other.position_m.distance_to(actors[0]["start"])>0.002:
				_fail("Smoke moved unselected operator.")
				return
			_command("clear")
			if not actors[1]["plan"].snapshot().is_empty() or actors[1]["plan"].anchor().distance_to(goal)>0.002:
				_fail("Smoke clear did not preserve actor position.")
				return
			if actors[1]["pose_transition"].transition_count<2 or actors[1]["pose_transition"].clip_id!="idle" or actors[0]["pose_transition"].transition_count!=0:
				_fail("Smoke per-actor pose transitions failed.")
				return
			print("V2_POSE_TRANSITION_SMOKE PASS")
			print("V2_PIE_SWEEP_SMOKE PASS")
			print("V2_WAYPOINT_ACTION_SMOKE PASS")
			var plan=actors[1]["plan"]
			actors[1]["follower"].set_fixed_facing(0.0)
			var offsets: Array[Vector2]=[Vector2(0,-0.45),Vector2(0.45,-0.45),Vector2(0.45,0),Vector2.ZERO,Vector2(0.3,-0.3),Vector2(0.6,0),Vector2(0.3,0.3),Vector2.ZERO]
			if live_smoke:
				offsets.append_array([Vector2(0.35,-0.15),Vector2(0.5,0.2),Vector2(0.1,0.35),Vector2.ZERO])
			for offset in offsets:
				if plan.append(goal+offset)<0:
					_fail("Directional fixture route blocked.")
					return
			smoke_directional=true
			_command("toggle")
			if not running:
				_fail("Directional fixture did not start.")


func _pelvis_height(entry: Dictionary) -> float:
	var skeleton: Skeleton3D=entry["skeleton"]
	var actor: Node3D=entry["actor"]
	var index:=skeleton.find_bone("pelvis")
	if index<0:
		return -1.0
	return actor.to_local(skeleton.to_global(skeleton.get_bone_global_pose(index).origin)).y

func _start_stance_smoke() -> void:
	selected=1
	_command("clear")
	var entry: Dictionary=actors[1]
	var f=entry["follower"]
	smoke_crouch_start=f.position_m
	smoke_crouch_goal=smoke_crouch_start+Vector2(0,0.65)
	smoke_stand_height=_pelvis_height(entry)
	f.set_fixed_facing(0.0)
	_command("stance")
	if entry["plan"].append(smoke_crouch_goal)<0:
		_fail("Crouch fixture route blocked.")
		return
	smoke_stance_stage=1
	_command("toggle")
	if not running:
		_fail("Crouch fixture did not start.")

func _door_smoke_tick() -> void:
	var entry: Dictionary=actors[1]
	var f=entry["follower"]
	if actors[0]["follower"].position_m!=door_smoke_origin_other:
		_fail("Door interaction moved unrelated operator.")
		return
	var approach:=Vector2(7.25,3.7)
	var far_side:=Vector2(5.4,3.7)
	if smoke_stance_stage==5:
		selected=1
		_command("clear")
		var plan=entry["plan"]
		var node: int=plan.append(approach)
		if door_runtime.state("door_a")!="closed" or node<0 or plan.append(far_side)>=0:
			_fail("Closed door failed to reject unplanned crossing.")
			return
		_command("edit")
		selected_node=node
		_command("action_door_open")
		if _node_actions(plan,node).size()!=1:
			_fail("Cannot author planned door action.")
			return
		_command("extend")
		var start_screen:=camera.unproject_position(Vector3(approach.x,0,approach.y))
		var end_screen:=camera.unproject_position(Vector3(far_side.x,0,far_side.y))
		_handle_event({"type":"down","point":start_screen,"id":23})
		_handle_event({"type":"drag","point":end_screen,"id":23})
		_handle_event({"type":"up","point":end_screen,"id":23})
		_command("extend")
		var nodes: Array=plan.snapshot()
		if nodes.size()!=2 or Vector2(nodes[1]["point"]).distance_to(far_side)>0.002:
			_fail("Touch extension through predicted open door failed.")
			return
		var unchanged: Array=plan.snapshot()
		var empty_actions: Array[Dictionary]=[]
		if plan.set_actions(node,empty_actions) or plan.snapshot()!=unchanged:
			_fail("Removing required door action did not roll back.")
			return
		_command("edit")
		selected_node=int(nodes[1]["id"])
		_command("action_door_close")
		if _node_actions(plan,selected_node).size()!=1 or door_runtime.state("door_a")!="closed":
			_fail("Cannot schedule close without moving the real door.")
			return
		mission_enabled=true
		_command("toggle")
		if not running or mission.status!="active":
			_fail("Conditional route failed to start.")
			return
		civilian_active=true
		smoke_stance_stage=6
		print("V2_DOOR_PLAN_SMOKE PASS")
		return
	if running:
		return
	if f.status!="completed" or door_runtime.state("door_a")!="closed" or f.position_m.distance_to(far_side)>0.002:
		_fail("Scheduled door sequence failed: "+str({"status":f.status,"door":door_runtime.state("door_a"),"position":f.position_m}))
		return
	door_smoke_settle+=1
	if door_smoke_settle<3:
		return
	if entry["clearance"].segment_clear(far_side,approach):
		_fail("Closed preview door failed to block route.")
		return
	var counts:=visibility_field.counts()
	if visibility_field.samples<2 or counts["visible"]<=0 or counts["unknown"]<=0 or not fog_overlay.update_mask():
		_fail("Incomplete live visibility evidence.")
		return
	fog_overlay.visible=true
	print("V2_VISIBILITY_PREVIEW PASS ",JSON.stringify({"counts":counts,"samples":visibility_field.samples,"last_rays":visibility_field.ray_count,"approval":false}))
	if mission.status!="succeeded" or mission.completed!=4:
		_fail("Mission objective sequence failed: "+str(mission.snapshot()))
		return
	print("V2_MISSION_OBJECTIVES_PREVIEW PASS ",JSON.stringify(mission.snapshot()))
	print("V2_DOOR_PREVIEW_SMOKE PASS open=true crossed=true closed=true other_unchanged=true")
	ready_to_play=false
	call_deferred("_review_civilian_visibility")

func _review_civilian_visibility() -> void:
	if civilian_review_started:
		return
	civilian_review_started=true
	if mission_entities.ids()!=["civilian_a","civilian_b"]:
		_fail("Mission entity registry identity mismatch.")
		return
	var before:=mission_entities.snapshot()
	var poses: Dictionary={}
	var phases: Dictionary={}
	var other_positions: Array[Vector2]=[]
	for entry in actors:
		other_positions.append(entry["follower"].position_m)
	for id in mission_entities.ids():
		var entity:=mission_entities.state(id)
		var row: Dictionary=civilian_models[id]
		if entity.distance_m<0.5 or entity.arrivals<1 or row["pose"].transition_count<2:
			_fail("Civilian did not simulate independently: "+id)
			return
		poses[id]=WorldContact.capture(row["skeleton"])
		phases[id]=row["pose"].phase
		var model: Node3D=row["model"]
		var point:=entity.position_m
		# Review from the interior side of each authored hall loop. The
		# northern loop is at z=2; subtracting 1 m placed the observer
		# inside the north wall at z=1, correctly blocking both rays.
		var offset:=Vector2(0,-1) if id=="civilian_a" else Vector2(0,1)
		var observer_point:=point+offset
		var toward: Vector2=point-observer_point
		var reveal_yaw:=atan2(toward.x,toward.y)
		var hide_yaw:=wrapf(reveal_yaw+PI,-PI,PI)
		var observer: Array[Dictionary]=[{"point":observer_point,"yaw":hide_yaw,"height":1.55}]
		await get_tree().physics_frame
		var observer_clearance:=Clearance.new(get_world_3d().direct_space_state,map,0.3,1.8)
		if not observer_clearance.segment_clear(observer_point,observer_point):
			_fail("Civilian review observer is physically obstructed: "+id+" point="+str(observer_point))
			return
		if not row["visibility"].refresh(visibility_field,observer) or model.visible:
			_fail("Unseen civilian model leaked: "+id)
			return
		observer[0]["yaw"]=reveal_yaw
		if not row["visibility"].refresh(visibility_field,observer) or not model.visible:
			_fail("Civilian model did not reveal: "+id+" observer="+str(observer_point)+" target="+str(point)+" yaw="+str(reveal_yaw))
			return
		await RenderingServer.frame_post_draw
		observer[0]["yaw"]=hide_yaw
		await get_tree().physics_frame
		if not row["visibility"].refresh(visibility_field,observer) or model.visible:
			_fail("Civilian model remained visible: "+id)
			return
	for i in range(8):
		await get_tree().physics_frame
		mission_entities.tick(1.0/60.0,false)
		if mission_entities.snapshot()!=before:
			_fail("Paused entity registry changed state.")
			return
		for id in mission_entities.ids():
			var row: Dictionary=civilian_models[id]
			if WorldContact.capture(row["skeleton"])!=poses[id] or row["pose"].phase!=phases[id]:
				_fail("Paused civilian changed pose: "+id)
				return
	for i in range(actors.size()):
		if actors[i]["follower"].position_m!=other_positions[i]:
			_fail("Civilian review changed operator position.")
			return
	var evidence: Dictionary={}
	for id in mission_entities.ids():
		var entity:=mission_entities.state(id)
		var row: Dictionary=civilian_models[id]
		evidence[id]={"travel_m":entity.distance_m,"arrivals":entity.arrivals,"pose_transitions":row["pose"].transition_count,"reveals":row["visibility"].reveals,"hides":row["visibility"].hides,"pause_exact":true,"approval":false}
	print("V2_CIVILIAN_PREVIEW PASS ",JSON.stringify(evidence["civilian_a"]))
	print("V2_MISSION_ENTITIES_PREVIEW PASS ",JSON.stringify({"entities":evidence,"approval":false}))
	get_tree().set_meta("v2_mission_restart_probe","retry")
	_command("restart_mission")

func _tick_mission(delta: float) -> void:
	var positions: Dictionary={}
	for entry in actors:
		positions[entry["spawn_id"]]=entry["follower"].position_m
	var states: Dictionary={}
	for id in door_runtime.doors:
		states[id]=door_runtime.state(id)
	var entity_states:=mission_entities.snapshot() if mission_entities!=null else {}
	mission.tick(delta,positions,states,entity_states)
	if mission.terminal():
		mission_session.record(mission)
		for entry in actors:
			entry["follower"].pause()
		running=false
		tactical_hold=true
		_reset_edit()
		status.text="Mission complete | Restart to replay." if mission.status=="succeeded" else "Mission failed: time limit | Restart to retry."

func _configure_mission_catalog() -> bool:
	mission_catalog=MissionCatalog.new()
	var documents: Dictionary={
		"room_inspection":Assembly._read("res://editor/review/lighting_mission.json"),
		"hall_review":Assembly._read("res://editor/review/lighting_mission_hall.json"),
		"civilian_assistance":Assembly._read("res://editor/review/lighting_mission_assistance.json"),
		"civilian_arrival_review":Assembly._read("res://editor/review/lighting_mission_arrival.json"),
		"deadline_review":Assembly._read("res://editor/review/lighting_mission_deadline.json")
	}
	var population:=Assembly._read("res://editor/review/lighting_entities.json")
	if not mission_catalog.configure(map,Assembly._read("res://editor/review/lighting_missions.json"),documents,population,{"civilian_arrival_review":Assembly._read("res://editor/review/lighting_entities_arrival.json")}):
		return false
	var tree:=get_tree()
	if tree.has_meta(SESSION_KEY):
		mission_session=tree.get_meta(SESSION_KEY) as MissionSession
	else:
		mission_session=MissionSession.new()
		if not mission_session.configure(mission_catalog):
			return false
		tree.set_meta(SESSION_KEY,mission_session)
	if mission_session==null or not mission_catalog.contains(mission_session.selected_id):
		return false
	mission=MissionState.new()
	if not mission.configure(map,mission_catalog.document(mission_session.selected_id),mission_catalog.population(mission_session.selected_id)):
		return false
	mission_picker.clear()
	for id in mission_catalog.ids():
		mission_picker.add_item(mission_catalog.title(id))
		var index:=mission_picker.item_count-1
		mission_picker.set_item_metadata(index,id)
		if id==mission_session.selected_id:
			mission_picker.select(index)
	return true

func _confirm_mission(id: String) -> void:
	if not ready_to_play or mission_catalog==null or not mission_catalog.contains(id):
		return
	pending_mission_id=id
	mission_restart_dialog.title="Replay mission?" if id==mission_session.selected_id else "Load mission?"
	mission_restart_dialog.dialog_text="Discard current routes and load "+mission_catalog.title(id)+"?"
	mission_restart_dialog.popup_centered()

func _reload_mission() -> void:
	var tree:=get_tree()
	var result:=tree.reload_current_scene()
	if result!=OK:
		mission_restarting=false
		ready_to_play=true
		_fail("Mission restart failed: "+str(result))

func _verify_mission_restart() -> void:
	await get_tree().physics_frame
	var stage:=String(get_tree().get_meta("v2_mission_restart_probe",""))
	get_tree().remove_meta("v2_mission_restart_probe")
	if mission.status!="planning" or mission.elapsed_s!=0.0 or mission.completed!=0 or running or door_runtime.state("door_a")!="closed" or mission_entities.ids()!=["civilian_a","civilian_b"]:
		_fail("Restart did not restore authored mission state.")
		return
	for entry in actors:
		if entry["follower"].position_m!=entry["start"] or not entry["plan"].snapshot().is_empty() or entry["stance"].current!="stand":
			_fail("Restart did not restore operator routes and spawn.")
			return
	for id in mission_entities.ids():
		var state:=mission_entities.state(id)
		if state.distance_m!=0.0 or state.arrivals!=0 or civilian_models[id]["model"].visible:
			_fail("Restart retained civilian movement or visibility.")
			return
	var counts:=visibility_field.counts()
	if counts["visible"]!=0 or counts["explored"]!=0 or counts["unknown"]!=counts["supported"]:
		_fail("Restart retained explored fog.")
		return
	if stage=="retry":
		var history:=mission_session.history()
		if mission.mission_id()!="room_inspection" or mission_session.attempt_id!=2 or history.size()!=1 or history[0]["status"]!="succeeded" or mission_session.best_seconds("room_inspection")<=0.0:
			_fail("Replay lost or duplicated original result.")
			return
		print("V2_MISSION_RESTART_PREVIEW PASS")
		get_tree().set_meta("v2_mission_restart_probe","switch")
		_command("load_mission:hall_review")
		return
	if stage in ["deadline","deadline_retry"]:
		var retry:=stage=="deadline_retry"
		var history:=mission_session.history()
		if mission.mission_id()!="deadline_review" or mission.total()!=2 or mission_session.attempt_id!=(7 if retry else 6) or history.size()!=(5 if retry else 4) or mission_session.best_seconds("deadline_review")!=-1.0:
			_fail("Deadline mission or retry did not preserve prior results.")
			return
		if retry and (history[4]["status"]!="failed" or history[4]["failure_reason"]!="time_limit"):
			_fail("Retry lost failed attempt.")
			return
		ready_to_play=true
		smoke_started=true
		catalog_smoke=true
		deadline_smoke=true
		deadline_retry_smoke=retry
		smoke_stance_stage=8
		mission_enabled=true
		civilian_active=true
		selected=1
		var deadline_plan=actors[1]["plan"]
		var first: int=deadline_plan.append(Vector2(8.8,4))
		var second: int=deadline_plan.append(Vector2(8.8,4.8))
		var delay_actions: Array[Dictionary]=[{"type":"wait","seconds":10.0}]
		if first<0 or second<0 or (not retry and not deadline_plan.set_actions(first,delay_actions)):
			_fail("Deadline fixture route invalid.")
			return
		_command("toggle")
		if not running:
			_fail("Deadline fixture did not start.")
		return
	if stage=="arrival":
		if mission.mission_id()!="civilian_arrival_review" or mission.total()!=2 or mission_session.attempt_id!=5 or mission_session.history().size()!=3:
			_fail("Arrival mission selection lost prior results.")
			return
		var initial_entities:=mission_entities.snapshot()
		if initial_entities["civilian_a"]["behavior"]!="once" or initial_entities["civilian_b"]["behavior"]!="stationary" or not is_equal_approx(mission_entities.state("civilian_b").yaw,PI/2.0):
			_fail("Arrival mission did not load its independent population.")
			return
		ready_to_play=true
		smoke_started=true
		catalog_smoke=true
		arrival_smoke=true
		smoke_stance_stage=8
		mission_enabled=true
		civilian_active=true
		selected=1
		var arrival_plan=actors[1]["plan"]
		var wait_node: int=arrival_plan.append(Vector2(8.8,4))
		var arrival_actions: Array[Dictionary]=[{"type":"wait","seconds":4.0}]
		if wait_node<0 or arrival_plan.append(Vector2(8.8,4.8))<0 or not arrival_plan.set_actions(wait_node,arrival_actions):
			_fail("Arrival mission route invalid.")
			return
		_command("toggle")
		if not running:
			_fail("Arrival mission did not start.")
		return
	if stage=="assistance":
		if mission.mission_id()!="civilian_assistance" or mission.total()!=3 or mission_session.attempt_id!=4 or mission_session.history().size()!=2:
			_fail("Assistance mission selection lost prior results.")
			return
		for id in mission_entities.ids():
			if mission_entities.state(id).checked_in:
				_fail("Restart retained a completed civilian interaction.")
				return
		ready_to_play=true
		smoke_started=true
		catalog_smoke=true
		assistance_smoke=true
		smoke_stance_stage=8
		mission_enabled=true
		civilian_active=true
		selected=1
		var entry: Dictionary=actors[1]
		var route=entry["plan"]
		var first: int=route.append(Vector2(8.8,4))
		var approach: int=route.append(Vector2(8.8,4.8))
		var south: int=route.append(Vector2(9.65,4.8))
		var north: int=route.append(Vector2(9.65,3.0))
		if first<0 or approach<0 or south<0 or north<0:
			_fail("Assistance mission route blocked.")
			return
		var south_actions: Array[Dictionary]=[{"type":"check_in","entity_id":"civilian_a"}]
		var north_actions: Array[Dictionary]=[{"type":"fixed","angle":PI},{"type":"wait","seconds":1.0},{"type":"check_in","entity_id":"civilian_b"}]
		if not route.set_actions(south,south_actions) or not route.set_actions(north,north_actions):
			_fail("Cannot author assistance mission interactions.")
			return
		entry["follower"].set_fixed_facing(0.0)
		_command("toggle")
		if not running:
			_fail("Assistance mission did not start.")
		return
	if stage!="switch" or mission.mission_id()!="hall_review" or mission.total()!=2 or mission_session.attempt_id!=3 or mission_session.history().size()!=1 or mission_session.best_seconds("hall_review")!=-1.0:
		_fail("Mission switch retained previous goals or result.")
		return
	# Run the second mission using the same native route follower.
	ready_to_play=true
	smoke_started=true
	catalog_smoke=true
	smoke_stance_stage=8
	mission_enabled=true
	civilian_active=true
	selected=1
	var plan=actors[1]["plan"]
	if plan.append(Vector2(8.8,4))<0 or plan.append(Vector2(8.8,4.8))<0:
		_fail("Second mission route invalid.")
		return
	_command("toggle")
	if not running:
		_fail("Second mission did not start.")

func _catalog_smoke_tick() -> void:
	if deadline_smoke:
		if running:
			return
		var history:=mission_session.history()
		if deadline_retry_smoke:
			if mission.status!="succeeded" or mission.completed!=2 or history.size()!=6 or history[5]["attempt"]!=7 or history[5]["status"]!="succeeded" or history[5]["failure_reason"]!="" or mission_session.best_seconds("deadline_review")<=0.0 or mission.elapsed_s>=5.0:
				_fail("Deadline retry failed: "+str(history))
				return
			print("V2_DEADLINE_RETRY_PREVIEW PASS ",JSON.stringify({"history":history,"best_s":mission_session.best_seconds("deadline_review")}))
			print("V2_ANDROID_PREVIEW_SMOKE PASS")
			get_tree().quit(0)
			return
		if mission.status!="failed" or mission.failure_reason()!="time_limit" or mission.completed!=1 or mission.remaining_s()!=0.0 or history.size()!=5 or history[4]["attempt"]!=6 or history[4]["failure_reason"]!="time_limit" or mission_session.best_seconds("deadline_review")!=-1.0:
			_fail("Expected deadline failure did not occur: "+str(history))
			return
		var state: Dictionary={"mission":mission.snapshot(),"entities":mission_entities.snapshot(),"door":door_runtime.state("door_a"),"actors":[]}
		for entry in actors:
			state["actors"].append({"point":entry["follower"].position_m,"pose":WorldContact.capture(entry["skeleton"]),"phase":entry["pose_transition"].phase})
		if deadline_hold_ticks==0:
			deadline_hold=state
			_command("toggle")
			if running:
				_fail("Terminal mission restarted without confirmation.")
				return
		elif state!=deadline_hold or mission_session.history().size()!=5:
			_fail("Terminal failure did not freeze simulation.")
			return
		deadline_hold_ticks+=1
		if deadline_hold_ticks>=12:
			print("V2_DEADLINE_FAILURE_PREVIEW PASS ",JSON.stringify({"history":history,"frozen":true,"reason":mission.failure_reason()}))
			get_tree().set_meta("v2_mission_restart_probe","deadline_retry")
			_command("restart_mission")
		return
	if arrival_smoke:
		var moving:=mission_entities.state("civilian_a")
		var stationary:=mission_entities.state("civilian_b")
		if not arrival_pause_done:
			if arrival_pause_ticks==0:
				if not running:
					_fail("Arrival mission stopped before pause fixture.")
					return
				if moving.distance_m>0.1 and not moving.arrived:
					_command("toggle")
					arrival_hold={"entities":mission_entities.snapshot(),"mission":mission.snapshot()}
					for id in mission_entities.ids():
						var row: Dictionary=civilian_models[id]
						arrival_pose_hold[id]={"pose":WorldContact.capture(row["skeleton"]),"phase":row["pose"].phase}
					arrival_pause_ticks=1
			else:
				if running or mission_entities.snapshot()!=arrival_hold["entities"] or mission.snapshot()!=arrival_hold["mission"]:
					_fail("Arrival mission pause changed simulation.")
					return
				for id in mission_entities.ids():
					var row: Dictionary=civilian_models[id]
					if WorldContact.capture(row["skeleton"])!=arrival_pose_hold[id]["pose"] or row["pose"].phase!=arrival_pose_hold[id]["phase"]:
						_fail("Arrival mission pause changed NPC pose.")
						return
				arrival_pause_ticks+=1
				if arrival_pause_ticks>=12:
					arrival_pause_done=true
					_command("toggle")
					if not running:
						_fail("Arrival mission resume failed.")
			return
		if running:
			return
		var history:=mission_session.history()
		var moving_pose: Dictionary=civilian_models["civilian_a"]
		if mission.status!="succeeded" or mission.completed!=2 or history.size()!=4 or history[3]["mission_id"]!="civilian_arrival_review" or history[3]["attempt"]!=5 or not moving.arrived or moving.arrivals!=1 or moving.checked_in or absf(moving.distance_m-0.9)>0.005 or stationary.distance_m!=0.0 or stationary.status!="stationary" or moving_pose["pose"].transition_count<2 or moving_pose["pose"].clip_id!="idle":
			_fail("Arrival mission contract failed: "+str({"mission":mission.snapshot(),"entities":mission_entities.snapshot(),"history":history}))
			return
		print("V2_ARRIVAL_MISSION_PREVIEW PASS ",JSON.stringify({"mission":mission.snapshot(),"history":history,"travel_m":moving.distance_m,"arrivals":moving.arrivals,"stationary_travel_m":stationary.distance_m,"pause_exact":arrival_pause_done,"pose_transitions":moving_pose["pose"].transition_count}))
		get_tree().set_meta("v2_mission_restart_probe","deadline")
		_command("load_mission:deadline_review")
		return
	if running:
		return
	if assistance_smoke:
		var history:=mission_session.history()
		if mission.status!="succeeded" or mission.completed!=3 or history.size()!=3 or history[2]["mission_id"]!="civilian_assistance" or history[2]["status"]!="succeeded" or history[2]["attempt"]!=4 or not mission_entities.state("civilian_a").checked_in or not mission_entities.state("civilian_b").checked_in:
			_fail("Assistance mission objectives failed: "+str({"mission":mission.snapshot(),"entities":mission_entities.snapshot(),"history":history}))
			return
		print("V2_ASSISTANCE_MISSION_PREVIEW PASS ",JSON.stringify({"mission":mission.snapshot(),"history":history,"checked_in":2}))
		get_tree().set_meta("v2_mission_restart_probe","arrival")
		_command("load_mission:civilian_arrival_review")
		return
	if check_in_smoke:
		var entity:=mission_entities.state("civilian_a")
		var other:=mission_entities.state("civilian_b")
		if not entity.checked_in or other.checked_in or actors[1]["follower"].status!="completed" or entity.status!="checked_in":
			_fail("Civilian check-in waypoint did not complete: "+str(entity.snapshot()))
			return
		print("V2_CIVILIAN_CHECK_IN_PREVIEW PASS ",JSON.stringify({"entity":"civilian_a","checked_in":true,"other_unchanged":true,"history_count":mission_session.history().size()}))
		get_tree().set_meta("v2_mission_restart_probe","assistance")
		_command("load_mission:civilian_assistance")
		return
	var history:=mission_session.history()
	if mission.status!="succeeded" or mission.completed!=2 or history.size()!=2 or history[0]["mission_id"]!="room_inspection" or history[1]["mission_id"]!="hall_review" or history[1]["attempt"]!=3 or history[1]["status"]!="succeeded" or mission_session.best_seconds("hall_review")<=0.0 or mission_session.record(mission):
		_fail("Second mission or attempt history failed: "+str(history))
		return
	print("V2_MISSION_SELECTION_PREVIEW PASS ",JSON.stringify({"attempts":mission_session.attempt_id,"history":history,"selected":mission_session.selected_id}))
	# Separate developer interaction fixture; do not alter either result.
	mission_enabled=false
	_command("clear")
	var entry: Dictionary=actors[1]
	var plan=entry["plan"]
	var node: int=plan.append(Vector2(9.65,4.8))
	if node<0:
		_fail("Check-in waypoint blocked.")
		return
	_command("edit")
	selected_node=node
	civilian_picker.select(0)
	_command("action_check_in")
	if _node_actions(plan,node).size()!=1:
		_fail("Cannot author civilian check-in.")
		return
	entry["follower"].set_fixed_facing(0.0)
	check_in_smoke=true
	_command("toggle")
	if not running:
		_fail("Check-in route did not start.")

func _stance_smoke_tick() -> void:
	if smoke_stance_stage>=5:
		_door_smoke_tick()
		return
	var entry: Dictionary=actors[1]
	var stance=entry["stance"]
	var f=entry["follower"]
	if actors[0]["stance"].current!="stand" or actors[0]["stance"].pending():
		_fail("Stance request affected the other operator.")
		return
	var actor: Node3D=entry["actor"]
	var feet:=BlendReview.sample(entry["skeleton"],actor)
	if feet.is_empty():
		_fail("Invalid stance pose feet.")
		return
	for key in feet:
		var point: Vector3=actor.to_global(feet[key])
		if smoke_stance_feet.has(key):
			smoke_stance_peak=maxf(smoke_stance_peak,point.distance_to(smoke_stance_feet[key]))
		smoke_stance_feet[key]=point
		if moderate_smoke and key.begins_with("ball"):
			smoke_moderate_minimum_toe=minf(smoke_moderate_minimum_toe,point.y)
	if smoke_stance_stage==1:
		if not smoke_stance_pause_done and stance.pending() and stance.elapsed>=0.1 and running:
			_command("toggle")
			smoke_stance_hold={"elapsed":stance.elapsed,"position":f.position_m,"pose":WorldContact.capture(entry["skeleton"])}
			return
		if not smoke_stance_hold.is_empty() and not smoke_stance_pause_done:
			if running or stance.elapsed!=smoke_stance_hold["elapsed"] or f.position_m!=smoke_stance_hold["position"] or WorldContact.capture(entry["skeleton"])!=smoke_stance_hold["pose"]:
				_fail("Paused stance transition changed.")
				return
			smoke_stance_pause_ticks+=1
			if smoke_stance_pause_ticks>=8:
				smoke_stance_pause_done=true
				_command("toggle")
				if not running:
					_fail("Paused stance did not resume.")
					return
				print("V2_STANCE_PAUSE_SMOKE PASS")
			return
		if stance.pending() and f.position_m.distance_to(smoke_crouch_start)>0.0001:
			_fail("Movement occurred during stance transition.")
			return
		if running:
			return
		smoke_crouch_height=_pelvis_height(entry)
		if stance.current!="crouch" or smoke_crouch_frames<20 or f.position_m.distance_to(smoke_crouch_goal)>0.002 or smoke_stand_height-smoke_crouch_height<0.10:
			_fail("Crouch fixture failed: "+str({"stance":stance.current,"frames":smoke_crouch_frames,"stand_height":smoke_stand_height,"crouch_height":smoke_crouch_height,"position":f.position_m}))
			return
		_command("clear")
		if moderate_smoke:
			var offsets: Array[Vector2]=[Vector2(0,-0.45),Vector2(0.45,-0.45),Vector2(0.45,0),Vector2.ZERO,Vector2(0.3,-0.3),Vector2(0.6,0),Vector2(0.3,0.3),Vector2.ZERO,Vector2(0.35,-0.15),Vector2(0.5,0.2),Vector2(0.1,0.35),Vector2.ZERO]
			for offset in offsets:
				if entry["plan"].append(smoke_crouch_goal+offset)<0:
					_fail("Moderate directional fixture blocked by geometry.")
					return
		elif entry["plan"].append(smoke_crouch_goal+Vector2(0.3,0))<0:
			_fail("Sideways negative-control fixture blocked by geometry.")
			return
		smoke_stance_stage=2
		_command("toggle")
		return
	if smoke_stance_stage==4:
		if f.status=="awaiting_action" and stance.pending():
			var expected:=smoke_waypoint_stance_node if stance.requested=="crouch" else smoke_waypoint_stance_end
			if f.position_m.distance_to(expected)>0.002:
				_fail("Waypoint stance moved away from its node.")
				return
			smoke_waypoint_seen[stance.requested]=true
			var request: String=stance.requested
			_command("stance")
			if stance.requested!=request:
				_fail("Manual stance interrupted pending action.")
				return
		if stance.current=="crouch" and not stance.pending() and entry["pose_transition"].clip_id==("directional" if moderate_smoke else "crouch_walk"):
			smoke_waypoint_crouch_ticks+=1
		if running:
			return
		if f.status!="completed" or stance.current!="stand" or stance.pending() or f.position_m.distance_to(smoke_waypoint_stance_end)>0.002 or smoke_waypoint_seen.size()!=2 or smoke_waypoint_crouch_ticks<10 or smoke_stance_peak>0.18:
			_fail("Waypoint stance fixture failed: "+str({"status":f.status,"stance":stance.current,"nodes":smoke_waypoint_seen,"crouch_ticks":smoke_waypoint_crouch_ticks,"peak":smoke_stance_peak}))
			return
		print("V2_WAYPOINT_STANCE_SMOKE PASS ",JSON.stringify({"transitions":smoke_waypoint_seen,"crouch_walk_frames":smoke_waypoint_crouch_ticks,"peak_world_step_m":smoke_stance_peak,"approval":false}))
		if moderate_smoke:
			print("V2_MODERATE_WAYPOINT_SMOKE PASS")
			ready_to_play=false
			call_deferred("_finish_equipment_review")
			return
		print("V2_ANDROID_PREVIEW_SMOKE PASS")
		get_tree().quit(0)
		return
	if smoke_stance_stage==2:
		if moderate_smoke:
			var runtime=entry["crouch_runtime"]
			var guard: FloorGuard=entry["floor_guard"]
			var state=entry["pose_transition"]
			if not smoke_moderate_pause_done and smoke_moderate_hold.is_empty() and running and smoke_moderate_frames>20:
				_command("toggle")
				smoke_moderate_hold={"position":f.position_m,"pose":WorldContact.capture(entry["skeleton"]),"phase":state.phase,"yaw":actor.rotation.y,"left":runtime.left,"right":runtime.right,"lift":runtime.lift,"floor":guard.lift_m}
				return
			if not smoke_moderate_hold.is_empty() and not smoke_moderate_pause_done:
				if running or f.position_m!=smoke_moderate_hold["position"] or WorldContact.capture(entry["skeleton"])!=smoke_moderate_hold["pose"] or state.phase!=smoke_moderate_hold["phase"] or actor.rotation.y!=smoke_moderate_hold["yaw"] or runtime.left!=smoke_moderate_hold["left"] or runtime.right!=smoke_moderate_hold["right"] or runtime.lift!=smoke_moderate_hold["lift"] or guard.lift_m!=smoke_moderate_hold["floor"]:
					_fail("Moderate tactical pause changed movement or correction state.")
					return
				smoke_moderate_hold_ticks+=1
				if smoke_moderate_hold_ticks>=8:
					smoke_moderate_pause_done=true
					_command("toggle")
					if not running:
						_fail("Moderate tactical pause did not resume.")
						return
					print("V2_MODERATE_PAUSE_SMOKE PASS")
				return
			if running:
				return
			if f.status!="completed" or f.position_m.distance_to(smoke_crouch_goal)>0.002 or stance.current!="crouch" or not f.fixed_facing or absf(f.facing_rad)>0.01 or smoke_moderate_seen.size()!=4 or smoke_moderate_pairs.size()!=4 or smoke_moderate_intermediate<5 or smoke_moderate_frames<30 or runtime.applied_frames<30 or runtime.rejected_frames>maxi(2,roundi(smoke_moderate_frames*0.05)) or guard.rejected_frames!=0 or smoke_stance_peak>0.18 or smoke_moderate_minimum_toe< -0.04 or not smoke_moderate_pause_done:
				_fail("Moderate directional route smoke failed: "+str({"status":f.status,"position":f.position_m,"cardinal":smoke_moderate_seen,"pairs":smoke_moderate_pairs,"intermediate":smoke_moderate_intermediate,"frames":smoke_moderate_frames,"applied":runtime.applied_frames,"rejected":runtime.rejected_frames,"peak_step":smoke_stance_peak,"minimum_toe":smoke_moderate_minimum_toe}))
				return
			print("V2_MODERATE_DIRECTIONAL_SMOKE PASS ",JSON.stringify({"cardinal":smoke_moderate_seen,"pairs":smoke_moderate_pairs,"intermediate":smoke_moderate_intermediate,"frames":smoke_moderate_frames,"applied":runtime.applied_frames,"rejected":runtime.rejected_frames,"peak_world_step_m":smoke_stance_peak,"minimum_toe_m":smoke_moderate_minimum_toe,"approval":false}))
		else:
			if running:
				return
			if f.position_m.distance_to(smoke_crouch_goal)>0.002 or stance.current!="crouch":
				_fail("Unsupported crouched strafe moved operator.")
				return
			print("V2_CROUCH_DIRECTION_GUARD_SMOKE PASS")
		_command("clear")
		_command("stance")
		smoke_stance_stage=3
		_command("toggle")
		if not running:
			_fail("Stand-only transition did not start.")
		return
	if running:
		return
	var height:=_pelvis_height(entry)
	if stance.current!="stand" or stance.pending() or f.position_m.distance_to(smoke_crouch_goal)>0.002 or height-smoke_crouch_height<0.10 or smoke_stance_peak>0.18 or not smoke_stance_pause_done:
		_fail("Stand transition fixture failed.")
		return
	print("V2_STANCE_SMOKE PASS ",JSON.stringify({"crouch_walk_frames":smoke_crouch_frames,"standing_pelvis_m":height,"crouch_pelvis_m":smoke_crouch_height,"other_unchanged":true,"peak_world_step_m":smoke_stance_peak,"approval":false}))
	_command("clear")
	f=entry["follower"]
	f.set_fixed_facing(PI)
	smoke_waypoint_stance_node=smoke_crouch_goal-Vector2(0,0.25)
	smoke_waypoint_stance_end=smoke_crouch_start+Vector2(0.25,0) if moderate_smoke else smoke_crouch_start
	var plan=entry["plan"]
	var first: int=plan.append(smoke_waypoint_stance_node)
	var second: int=plan.append(smoke_waypoint_stance_end)
	if first<0 or second<0:
		_fail("Waypoint stance route fixture blocked.")
		return
	_command("edit")
	selected_node=first
	_command("action_crouch")
	_command("action_wait")
	selected_node=second
	_command("action_stand")
	var nodes: Array=plan.snapshot()
	if nodes[0]["actions"].size()!=2 or nodes[0]["actions"][0]!={"type":"stance","value":"crouch"} or nodes[1]["actions"]!=[{"type":"stance","value":"stand"}]:
		_fail("Waypoint stance authoring failed.")
		return
	smoke_stance_stage=4
	_command("toggle")
	if not running:
		_fail("Waypoint stance route did not start.")
