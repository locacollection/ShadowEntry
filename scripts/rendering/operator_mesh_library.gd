extends RefCounted
# Original fitted, ring-profile meshes in normalized local dimensions.
# UVs wrap the garment; small radial variations model broad cloth folds.
static var cache: Dictionary = {}

# Bevelled soft equipment uses rounded-rectangle cross sections rather
# than inflated ellipsoids. Dimensions are still set by the original rig.
const EQUIPMENT := ["FrontVest", "BackPanel", "UtilityPack", "PackPanel", "Pouch", "BeltPouch", "Boot", "Glove", "KneePanel"]

static func profile_for(part: String) -> Array:
	match part:
		"Torso":
			return [Vector3(-0.5, 0.64, 0.75), Vector3(-0.38, 0.83, 0.87), Vector3(-0.15, 0.95, 0.90), Vector3(0.08, 0.98, 0.96), Vector3(0.30, 0.94, 1.0), Vector3(0.43, 0.82, 0.90), Vector3(0.5, 0.54, 0.63)]
		"Thigh":
			return [Vector3(-0.5, 0.62, 0.66), Vector3(-0.34, 0.77, 0.79), Vector3(-0.12, 0.88, 0.88), Vector3(0.13, 1.0, 1.0), Vector3(0.35, 0.97, 0.93), Vector3(0.5, 0.76, 0.75)]
		"Shin":
			return [Vector3(-0.5, 0.63, 0.64), Vector3(-0.30, 0.72, 0.75), Vector3(-0.05, 0.93, 0.92), Vector3(0.20, 1.0, 1.0), Vector3(0.40, 0.86, 0.84), Vector3(0.5, 0.73, 0.72)]
		"Arm":
			return [Vector3(-0.5, 0.68, 0.68), Vector3(-0.30, 0.77, 0.80), Vector3(0.0, 0.92, 0.89), Vector3(0.25, 1.0, 1.0), Vector3(0.40, 0.89, 0.88), Vector3(0.5, 0.58, 0.60)]
		"Helmet":
			return [Vector3(-0.5, 0.86, 0.88), Vector3(-0.38, 1.0, 1.0), Vector3(-0.13, 0.99, 0.99), Vector3(0.12, 0.90, 0.91), Vector3(0.32, 0.71, 0.73), Vector3(0.46, 0.42, 0.44), Vector3(0.5, 0.12, 0.12)]
		"Face":
			return [Vector3(-0.5, 0.45, 0.51), Vector3(-0.30, 0.74, 0.72), Vector3(-0.05, 0.96, 0.94), Vector3(0.23, 1.0, 1.0), Vector3(0.43, 0.76, 0.76), Vector3(0.5, 0.24, 0.25)]
		"FrontVest", "BackPanel":
			return [Vector3(-0.5, 0.78, 0.82), Vector3(-0.39, 0.97, 0.95), Vector3(0.28, 1.0, 1.0), Vector3(0.40, 0.94, 0.90), Vector3(0.5, 0.72, 0.76)]
		"UtilityPack", "PackPanel":
			return [Vector3(-0.5, 0.72, 0.78), Vector3(-0.37, 0.94, 0.96), Vector3(0.05, 1.0, 1.0), Vector3(0.34, 0.96, 0.94), Vector3(0.5, 0.68, 0.72)]
		"Pouch", "BeltPouch":
			return [Vector3(-0.5, 0.82, 0.84), Vector3(-0.36, 0.98, 0.98), Vector3(0.34, 1.0, 1.0), Vector3(0.5, 0.91, 0.93)]
		"Boot":
			return [Vector3(-0.5, 0.94, 0.90), Vector3(-0.36, 1.0, 1.0), Vector3(-0.05, 0.97, 0.92), Vector3(0.26, 0.81, 0.82), Vector3(0.5, 0.55, 0.68)]
		"Glove", "KneePanel":
			return [Vector3(-0.5, 0.70, 0.72), Vector3(-0.30, 0.94, 0.94), Vector3(0.0, 1.0, 1.0), Vector3(0.30, 0.94, 0.94), Vector3(0.5, 0.68, 0.72)]
		_:
			return []

static func has_profile(part: String) -> bool:
	return not profile_for(part).is_empty()

static func _point(profile: Vector3, angle: float, ring: int, folds: float, exponent: float = 1.0) -> Vector3:
	var ripple := 1.0 + folds * (sin(angle * 3.0 + float(ring) * 1.7) * 0.6 + cos(angle * 5.0 - float(ring)) * 0.4)
	var x := cos(angle)
	var z := sin(angle)
	return Vector3(signf(x) * pow(absf(x), exponent) * profile.y * 0.5 * ripple, profile.x, signf(z) * pow(absf(z), exponent) * profile.z * 0.5 * ripple)

static func _vertex(st: SurfaceTool, pos: Vector3, uv: Vector2) -> void:
	st.set_uv(uv)
	st.add_vertex(pos)

static func mesh_for(part: String) -> ArrayMesh:
	if cache.has(part):
		return cache[part]
	var rings := profile_for(part)
	if rings.is_empty():
		return null
	var equipment := part in EQUIPMENT
	var segments := 16 if equipment else 32
	var exponent := 0.50 if equipment else 1.0
	var folds := 0.045 if part in ["Torso", "Thigh", "Shin", "Arm"] else 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(rings.size() - 1):
		var lo: Vector3 = rings[ring]
		var hi: Vector3 = rings[ring + 1]
		for i in range(segments):
			var u0 := float(i) / float(segments)
			var u1 := float(i + 1) / float(segments)
			var a := _point(lo, TAU * u0, ring, folds, exponent)
			var b := _point(lo, TAU * u1, ring, folds, exponent)
			var c := _point(hi, TAU * u1, ring + 1, folds, exponent)
			var d := _point(hi, TAU * u0, ring + 1, folds, exponent)
			_vertex(st, a, Vector2(u0, lo.x + 0.5))
			_vertex(st, b, Vector2(u1, lo.x + 0.5))
			_vertex(st, c, Vector2(u1, hi.x + 0.5))
			_vertex(st, a, Vector2(u0, lo.x + 0.5))
			_vertex(st, c, Vector2(u1, hi.x + 0.5))
			_vertex(st, d, Vector2(u0, hi.x + 0.5))
	# Close the ends with separate flat shading and nondegenerate UVs.
	st.set_smooth_group(-1)
	for end in [0, rings.size() - 1]:
		var p: Vector3 = rings[end]
		for i in range(segments):
			var a := _point(p, TAU * float(i) / float(segments), end, folds, exponent)
			var b := _point(p, TAU * float(i + 1) / float(segments), end, folds, exponent)
			_vertex(st, Vector3(0, p.x, 0), Vector2(0.5, 0.5))
			if end == 0:
				_vertex(st, b, Vector2(b.x + 0.5, b.z + 0.5))
				_vertex(st, a, Vector2(a.x + 0.5, a.z + 0.5))
			else:
				_vertex(st, a, Vector2(a.x + 0.5, a.z + 0.5))
				_vertex(st, b, Vector2(b.x + 0.5, b.z + 0.5))
	st.generate_normals()
	st.generate_tangents()
	st.index()
	var result := st.commit()
	cache[part] = result
	return result
