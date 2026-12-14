extends SceneTree
const Map = preload("res://game/maps/map_document.gd")
const Env = preload("res://game/environment/environment_document.gd")
const Rig = preload("res://game/environment/environment_rig.gd")
const Architecture = preload("res://game/maps/architecture_mesh.gd")
const Geometry = preload("res://game/maps/map_geometry.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,label: String) -> void:
	if not ok:
		failures+=1
		push_error(label)

func _run() -> void:
	var loaded := Map.load_document("res://editor/review/lighting_layout.json")
	check(bool(loaded["ok"]),"Lighting review map valid")
	if not loaded["ok"]:
		quit(1)
		return
	var map: Dictionary = loaded["document"]
	var result := Env.load_profile("res://editor/review/lighting_profile.json",map)
	check(bool(result["ok"]),"Lighting profile valid: "+str(result["errors"]))
	if not result["ok"]:
		quit(1)
		return
	var profile: Dictionary = result["profile"]
	check(Env.region_at(profile,map,Vector2(3,4))["kind"]=="interior","Interior lookup")
	check(Env.region_at(profile,map,Vector2(13,4))["kind"]=="exterior","Exposed region lookup")
	check(Env.region_at(profile,map,Vector2(0,0))["sound_zone"]=="outdoor","Unclassified space defaults outdoors")
	var day := Rig.build(map,profile,"day")
	var night := Rig.build(map,profile,"night")
	check(day!=null and night!=null,"Both native light rigs build")
	if day!=null and night!=null:
		check(day.get_node("RoofOccluders").get_child_count()==2,"Only interior regions receive shadow roofs")
		for roof in day.get_node("RoofOccluders").get_children():
			check(roof.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"Roof visible only to shadow pass")
		check(day.get_node("LocalLights").get_child_count()==0,"Day fixture does not add compensating room lights")
		check(night.get_node("LocalLights").get_child_count()==2,"Night fixture has two authored local lights")
		check(night.get_node("LocalLights/bedroom_light") is OmniLight3D and night.get_node("LocalLights/hall_light") is SpotLight3D,"Native point and spot light types")
		check(float(day.get_node("Sun").light_energy)>float(night.get_node("Sun").light_energy),"Day and night illumination differ")
		day.free()
		night.free()
	var presentation:=Env.load_profile("res://editor/review/interior_presentation_profile.json",map)
	check(bool(presentation["ok"]),"Interior presentation profile is valid")
	if presentation["ok"]:
		var interior:=Rig.build(map,presentation["profile"],"day")
		check(interior!=null,"Warm interior preview rig builds")
		if interior!=null:
			var lights:=interior.get_node("LocalLights")
			var shadow_count:=0
			for light in lights.get_children():
				if light.shadow_enabled:
					shadow_count+=1
			check(lights.get_child_count()==4 and shadow_count==2,"Bounded presentation lighting budget")
			interior.free()
	var cutaway:=Architecture.cutaway_document(map,{"south_bed":0.65,"south_hall":0.65,"east":1.1,"west":1.1})
	check(not cutaway.is_empty(),"Valid visual cutaway")
	if not cutaway.is_empty():
		var full_wall: Dictionary={}
		var cut_wall: Dictionary={}
		for piece in Geometry.pieces(map):
			if piece["id"]=="south_bed_solid_0":
				full_wall=piece
		for piece in Geometry.pieces(cutaway):
			if piece["id"]=="south_bed_solid_0":
				cut_wall=piece
		check(not full_wall.is_empty() and not cut_wall.is_empty(),"Both wall documents contain foreground wall")
		if not full_wall.is_empty() and not cut_wall.is_empty():
			var full_size: Vector3=full_wall["size"]
			var cut_size: Vector3=cut_wall["size"]
			check(is_equal_approx(full_size.y,2.6) and is_equal_approx(cut_size.y,0.65) and Geometry.footprint(full_wall)==Geometry.footprint(cut_wall),"Cutaway preserves footprint and physical source")
		var generic:=StandardMaterial3D.new()
		var pavement:=StandardMaterial3D.new()
		var built:=Architecture.build(cutaway,generic,generic,generic,{"terrace":pavement})
		check(built!=null,"Room-specific material render builds")
		if built!=null:
			var floor:=built.get_node_or_null("Floor_terrace_floor") as MeshInstance3D
			check(floor!=null and floor.mesh.surface_get_material(0)==pavement,"Terrace uses independent material")
			built.free()
		check(Architecture.build(map,generic,generic,generic,{"unknown":pavement})==null,"Reject unknown floor override")
	check(Architecture.cutaway_document(map,{"partition":0.65}).is_empty(),"Never shorten interactive doorway wall")
	check(Architecture.cutaway_document(map,{"unknown":1.0}).is_empty(),"Reject unknown cutaway wall")
	var bad := profile.duplicate(true)
	bad["map_id"]="another_map"
	check(not Env.validate(bad,map).is_empty(),"Reject mismatched map")
	bad=profile.duplicate(true)
	bad["regions"].append(bad["regions"][0].duplicate(true))
	check(not Env.validate(bad,map).is_empty(),"Reject duplicate region")
	bad=profile.duplicate(true)
	bad["regions"].pop_back()
	check(not Env.validate(bad,map).is_empty(),"Require explicit region coverage")
	bad=profile.duplicate(true)
	bad["regions"][2]["roof_height_m"]=2.6
	check(not Env.validate(bad,map).is_empty(),"Reject exterior roof")
	bad=profile.duplicate(true)
	bad["lights"][0]["position_m"]=[3.5,3.0,4.0]
	check(not Env.validate(bad,map).is_empty(),"Reject light above interior roof")
	bad=profile.duplicate(true)
	var third: Dictionary = bad["lights"][0].duplicate(true)
	third["id"]="extra_light"
	bad["lights"].append(third)
	check(not Env.validate(bad,map).is_empty(),"Enforce local shadow budget")
	check(Rig.build(map,bad,"night")==null,"Invalid profile cannot construct lighting")
	check(Rig.build(map,profile,"unknown")==null,"Reject unknown preset")
	print("V2_ENVIRONMENT failures=",failures)
	quit(0 if failures==0 else 1)
