extends RefCounted
## One validated environment document per map. No rendering state drives gameplay.
const Document = preload("res://game/maps/map_document.gd")
const MAX_LOCAL_LIGHTS := 16
const MAX_SHADOW_LIGHTS := 2

static func _number(value: Variant, lo: float, hi: float) -> bool:
	return Document._number(value,lo,hi)

static func _triple(value: Variant, lo: float, hi: float) -> bool:
	if not value is Array or value.size()!=3:
		return false
	for item in value:
		if not _number(item,lo,hi):
			return false
	return true

static func load_profile(path: String, map: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok":false,"errors":["Missing environment profile"],"profile":{}}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var errors := validate(parsed,map)
	return {"ok":errors.is_empty(),"errors":errors,"profile":parsed if errors.is_empty() else {}}

static func validate(profile: Variant,map: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if not Document.validate(map).is_empty():
		return ["Invalid map"]
	if not profile is Dictionary or profile.get("schema")!=1 or profile.get("map_id")!=map["id"]:
		return ["Environment schema or map identity mismatch"]
	var regions: Variant = profile.get("regions")
	var presets: Variant = profile.get("presets")
	var lights: Variant = profile.get("lights")
	if not regions is Array or not presets is Dictionary or not lights is Array or lights.size()>MAX_LOCAL_LIGHTS:
		return ["Invalid environment collections"]
	var rooms := {}
	for room in map["rooms"]:
		rooms[room["id"]]=Document.rect(room["rect_m"])
	var classified := {}
	for region in regions:
		if not region is Dictionary or not region.get("room_id") is String or not rooms.has(region["room_id"]) or classified.has(region["room_id"]) or region.get("kind") not in ["interior","exterior"] or not Document._id(region.get("sound_zone")):
			errors.append("Invalid or duplicate environmental region")
			continue
		if region["kind"]=="interior":
			if not _number(region.get("roof_height_m"),1.5,10.0):
				errors.append("Invalid interior roof height")
		elif region.has("roof_height_m"):
			errors.append("Exterior cannot contain a roof")
		classified[region["room_id"]]=region
	if classified.size()!=rooms.size():
		errors.append("Every room needs exactly one environmental classification")
	if presets.size()!=2:
		errors.append("Exactly day and night presets required")
	for name in ["day","night"]:
		var p: Variant = presets.get(name)
		if not p is Dictionary or not _triple(p.get("background_rgb"),0.0,1.0) or not _triple(p.get("ambient_rgb"),0.0,1.0) or not _number(p.get("ambient_energy"),0.0,2.0) or not _triple(p.get("sun_rgb"),0.0,1.0) or not _triple(p.get("sun_rotation_deg"),-360.0,360.0) or not _number(p.get("sun_energy"),0.0,4.0):
			errors.append("Invalid lighting preset: "+name)
			continue
		if not _number(p["sun_rotation_deg"][0],-89.9,-10.0):
			errors.append("Directional light must point down")
	var ids := {}
	var shadows := {"day":0,"night":0}
	for light in lights:
		if not light is Dictionary or not Document._id(light.get("id")) or ids.has(light["id"]) or light.get("kind") not in ["point","spot"] or not light.get("room_id") is String or not classified.has(light["room_id"]) or not _triple(light.get("position_m"),-1000.0,1000.0) or not _triple(light.get("rgb"),0.0,1.0) or not _number(light.get("range_m"),0.1,12.0) or not _number(light.get("attenuation"),0.1,4.0) or not light.get("shadow") is bool or not light.get("energy") is Dictionary:
			errors.append("Invalid or duplicate local light")
			continue
		ids[light["id"]]=true
		var v: Array = light["position_m"]
		var region: Dictionary = classified[light["room_id"]]
		var rect: Rect2 = rooms[light["room_id"]]
		var ceiling := float(region.get("roof_height_m",10.0))
		if not rect.has_point(Vector2(float(v[0]),float(v[2]))) or not _number(v[1],0.1,ceiling-0.05):
			errors.append("Light outside its region or above roof: "+String(light["id"]))
		if light["kind"]=="spot":
			if not _triple(light.get("rotation_deg"),-360.0,360.0) or not _number(light.get("angle_deg"),5.0,80.0):
				errors.append("Invalid spotlight direction or cone")
		for name in ["day","night"]:
			var energy: Variant = light["energy"].get(name)
			if not _number(energy,0.0,8.0):
				errors.append("Invalid local light energy")
				continue
			if light["shadow"] and float(energy)>0.0:
				shadows[name]+=1
	for name in shadows:
		if shadows[name]>MAX_SHADOW_LIGHTS:
			errors.append("Local shadow budget exceeded: "+name)
	return errors

## Deterministic planar region lookup. No dependency on GPU visibility.
static func region_at(profile: Dictionary,map: Dictionary,p: Vector2) -> Dictionary:
	for region in profile["regions"]:
		for room in map["rooms"]:
			if room["id"]==region["room_id"] and Document.rect(room["rect_m"]).has_point(p):
				return region.duplicate(true)
	return {"kind":"exterior","sound_zone":"outdoor","room_id":""}
