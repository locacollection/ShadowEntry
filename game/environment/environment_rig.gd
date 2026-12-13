extends RefCounted
## Native Compatibility renderer lighting; no per-prop brightness compensation.
const Profile = preload("res://game/environment/environment_document.gd")
const Document = preload("res://game/maps/map_document.gd")

static func _color(v: Array) -> Color:
	return Color(float(v[0]),float(v[1]),float(v[2]))

static func _vector(v: Array) -> Vector3:
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

static func build(map: Dictionary,profile: Dictionary,preset: String) -> Node3D:
	if not Profile.validate(profile,map).is_empty() or not profile["presets"].has(preset):
		return null
	var root := Node3D.new()
	root.name="EnvironmentRig"
	var p: Dictionary = profile["presets"][preset]
	var environment := Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=_color(p["background_rgb"])
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=_color(p["ambient_rgb"])
	environment.ambient_light_energy=float(p["ambient_energy"])
	var world_env := WorldEnvironment.new()
	world_env.name="WorldEnvironment"
	world_env.environment=environment
	root.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.name="Sun"
	sun.rotation_degrees=_vector(p["sun_rotation_deg"])
	sun.light_color=_color(p["sun_rgb"])
	sun.light_energy=float(p["sun_energy"])
	sun.shadow_enabled=sun.light_energy>0.0
	root.add_child(sun)
	var roofs := Node3D.new()
	roofs.name="RoofOccluders"
	root.add_child(roofs)
	for region in profile["regions"]:
		if region["kind"]!="interior":
			continue
		for room in map["rooms"]:
			if room["id"]!=region["room_id"]:
				continue
			var rect := Document.rect(room["rect_m"])
			var roof := MeshInstance3D.new()
			roof.name=String(room["id"])
			var mesh := BoxMesh.new()
			mesh.size=Vector3(rect.size.x,0.08,rect.size.y)
			roof.mesh=mesh
			roof.position=Vector3(rect.get_center().x,float(region["roof_height_m"])+0.04,rect.get_center().y)
			# Cutaway camera sees the room; the roof remains a real shadow caster.
			roof.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			roofs.add_child(roof)
			break
	var locals := Node3D.new()
	locals.name="LocalLights"
	root.add_child(locals)
	for entry in profile["lights"]:
		var energy := float(entry["energy"][preset])
		if energy<=0.0:
			continue
		var light: Light3D
		if entry["kind"]=="point":
			var omni := OmniLight3D.new()
			omni.omni_range=float(entry["range_m"])
			omni.omni_attenuation=float(entry["attenuation"])
			light=omni
		else:
			var spot := SpotLight3D.new()
			spot.spot_range=float(entry["range_m"])
			spot.spot_attenuation=float(entry["attenuation"])
			spot.spot_angle=float(entry["angle_deg"])
			spot.rotation_degrees=_vector(entry["rotation_deg"])
			light=spot
		light.name=String(entry["id"])
		light.position=_vector(entry["position_m"])
		light.light_color=_color(entry["rgb"])
		light.light_energy=energy
		light.shadow_enabled=bool(entry["shadow"])
		locals.add_child(light)
	return root
