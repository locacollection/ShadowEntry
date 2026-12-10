extends RefCounted
# Original game VFX definitions. A bounded emitter bank, independent of
# gameplay, map collisions, damage or perception. Preview/world-space metres.
const SPECS := {
	"ambient_dust": {"loop": true, "layers": [{"kind":"puff","count":18,"life":4.0,"speed":0.12,"size":0.35,"color":Color(0.75,0.68,0.54,0.26),"gravity":Vector3.ZERO,"area":Vector3(1.2,0.5,1.2)}]},
	"dust_puff": {"loop": false, "layers": [{"kind":"puff","count":14,"life":0.85,"speed":0.65,"size":0.20,"color":Color(0.65,0.57,0.45,0.60),"gravity":Vector3(0,0.12,0)}]},
	"smoke": {"loop": true, "layers": [{"kind":"puff","count":24,"life":3.2,"speed":0.28,"size":0.40,"color":Color(0.43,0.45,0.46,0.48),"gravity":Vector3(0,0.12,0)}]},
	"glass_debris": {"loop": false, "layers": [{"kind":"shard","count":16,"life":0.85,"speed":1.4,"size":0.065,"color":Color(0.64,0.82,0.88,0.76),"gravity":Vector3(0,-3.0,0)}]},
	"surface_debris": {"loop": false, "layers": [{"kind":"puff","count":10,"life":0.65,"speed":0.45,"size":0.18,"color":Color(0.62,0.57,0.51,0.55),"gravity":Vector3(0,0.1,0)},{"kind":"shard","count":12,"life":0.75,"speed":1.0,"size":0.05,"color":Color(0.51,0.48,0.42),"gravity":Vector3(0,-2.8,0)}]},
	"sparks": {"loop": false, "layers": [{"kind":"spark","count":12,"life":0.38,"speed":1.8,"size":0.045,"color":Color(1.0,0.69,0.24),"gravity":Vector3(0,-1.5,0)}]},
	"rain": {"loop": true, "outdoor_only":true,"layers": [{"kind":"rain","count":96,"life":0.65,"speed":5.0,"size":0.18,"color":Color(0.65,0.76,0.84,0.45),"gravity":Vector3.ZERO,"area":Vector3(2.0,0.1,2.0),"offset":Vector3(0,3.2,0),"direction":Vector3(0.12,-1.0,0.08)}]},
	"fire": {"loop": true,"layers":[{"kind":"flame","count":20,"life":0.7,"speed":0.45,"size":0.24,"color":Color(1,0.45,0.12,0.8),"gravity":Vector3(0,0.6,0)},{"kind":"puff","count":14,"life":2.1,"speed":0.3,"size":0.34,"color":Color(0.29,0.30,0.30,0.48),"gravity":Vector3(0,0.18,0),"offset":Vector3(0,0.35,0)}]},
	"water_splash": {"loop": false,"layers":[{"kind":"drop","count":18,"life":0.55,"speed":0.8,"size":0.035,"color":Color(0.65,0.81,0.88,0.68),"gravity":Vector3(0,-3.5,0)}]},
	"emergency_glow": {"loop": true,"layers":[{"kind":"glow","count":2,"life":0.55,"speed":0.0,"size":0.40,"color":Color(0.25,0.48,1.0,0.50),"gravity":Vector3.ZERO,"offset":Vector3(-0.15,0,0)},{"kind":"glow","count":2,"life":0.72,"speed":0.0,"size":0.40,"color":Color(1.0,0.18,0.12,0.50),"gravity":Vector3.ZERO,"offset":Vector3(0.15,0,0)}]}
}
const MAX_PARTICLES_PER_EFFECT := 128
static var meshes: Dictionary = {}
static var soft_texture: GradientTexture2D

static func ids() -> Array:
	return SPECS.keys()

static func specification(id: String) -> Dictionary:
	return SPECS.get(id, {}).duplicate(true)

static func particle_count(id: String) -> int:
	var total := 0
	for layer in specification(id).get("layers", []):
		total += int(layer["count"])
	return total

static func _soft_texture() -> GradientTexture2D:
	if soft_texture == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0,0.35,0.72,1.0])
		ramp.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.78), Color(1,1,1,0.18), Color(1,1,1,0)])
		soft_texture = GradientTexture2D.new()
		soft_texture.gradient = ramp
		soft_texture.width = 64
		soft_texture.height = 64
		soft_texture.fill = GradientTexture2D.FILL_RADIAL
		soft_texture.fill_from = Vector2(0.5,0.5)
		soft_texture.fill_to = Vector2(1.0,0.5)
	return soft_texture

static func _mesh(kind: String, color: Color) -> Mesh:
	var key := kind + str(color)
	if meshes.has(key):
		return meshes[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh: Mesh
	if kind in ["puff","flame","glow"]:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
		material.albedo_texture = _soft_texture()
		if kind != "puff":
			material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mesh = quad
	elif kind in ["rain","spark"]:
		var box := BoxMesh.new()
		box.size = Vector3(0.045,1.0,0.045) if kind == "rain" else Vector3(0.16,0.8,0.16)
		mesh = box
	else:
		var shard := BoxMesh.new()
		shard.size = Vector3(1,0.25,0.6)
		mesh = shard
	mesh.surface_set_material(0,material)
	meshes[key] = mesh
	return mesh

static func _emitter(layer: Dictionary, looping: bool, fraction: float) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.emitting = false
	emitter.amount = maxi(1, int(round(float(layer["count"]) * fraction)))
	emitter.lifetime = float(layer["life"])
	emitter.one_shot = not looping
	emitter.explosiveness = 0.0 if looping else 0.9
	emitter.randomness = 0.35
	emitter.local_coords = true
	emitter.direction = layer.get("direction", Vector3.UP)
	emitter.spread = 5.0 if layer["kind"] == "rain" else 70.0
	emitter.gravity = layer["gravity"]
	emitter.initial_velocity_min = float(layer["speed"]) * 0.4
	emitter.initial_velocity_max = float(layer["speed"])
	emitter.scale_amount_min = float(layer["size"]) * 0.65
	emitter.scale_amount_max = float(layer["size"])
	emitter.position = layer.get("offset",Vector3.ZERO)
	if layer.has("area"):
		emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		emitter.emission_box_extents = layer["area"]
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0,0.16,0.68,1.0])
	fade.colors = PackedColorArray([Color(1,1,1,0),Color.WHITE,Color(1,1,1,0.75),Color(1,1,1,0)])
	emitter.color_ramp = fade
	emitter.mesh = _mesh(layer["kind"],layer["color"])
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return emitter

static func build(id: String, quality: float = 1.0, outdoors: bool = true) -> Node3D:
	var spec := specification(id)
	if spec.is_empty() or (spec.get("outdoor_only",false) and not outdoors):
		return null
	var root := Node3D.new()
	root.name = id
	root.set_meta("asset_id",id)
	root.set_meta("loop",spec["loop"])
	var fraction := clampf(quality,0.25,1.0)
	for layer in spec["layers"]:
		root.add_child(_emitter(layer,spec["loop"],fraction))
	return root

static func set_emitting(effect: Node3D, enabled: bool) -> void:
	if effect == null:
		return
	for child in effect.get_children():
		if child is CPUParticles3D:
			if enabled:
				child.restart()
			child.emitting = enabled
