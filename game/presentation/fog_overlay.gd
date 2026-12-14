extends Node3D
## One bounded texture, one world-space plane per authored room. The overlay
## shades the floor only, never replaces exact entity visibility or collision.
const Field=preload("res://game/environment/visibility_field.gd")
const Map=preload("res://game/maps/map_document.gd")
var _field: Field
var _texture: ImageTexture
var _image: Image
var _revision:=-1

func configure(field: Field,map: Dictionary) -> bool:
	if field==null or field.dimensions.x<=0 or field.dimensions.y<=0 or not Map.validate(map).is_empty() or _texture!=null:
		return false
	_field=field
	_image=Image.create_empty(field.dimensions.x,field.dimensions.y,false,Image.FORMAT_RGBA8)
	_image.fill(Color(0.015,0.025,0.035,0.92))
	_texture=ImageTexture.create_from_image(_image)
	var shader:=Shader.new()
	shader.code="""shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform sampler2D fog_mask : filter_nearest, repeat_disable;
uniform vec2 origin_m;
uniform vec2 extent_m;
varying vec2 world_xz;
void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec4 fog = texture(fog_mask, (world_xz - origin_m) / extent_m);
	ALBEDO = fog.rgb;
	ALPHA = fog.a;
}"""
	var material:=ShaderMaterial.new()
	material.shader=shader
	material.set_shader_parameter("fog_mask",_texture)
	material.set_shader_parameter("origin_m",field.bounds.position)
	material.set_shader_parameter("extent_m",Vector2(field.dimensions)*Field.CELL_M)
	for room in map["rooms"]:
		var rect:=Map.rect(room["rect_m"])
		var mesh:=PlaneMesh.new()
		mesh.size=rect.size
		var instance:=MeshInstance3D.new()
		instance.mesh=mesh
		instance.material_override=material
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.position=Vector3(rect.get_center().x,0.012,rect.get_center().y)
		add_child(instance)
	return update_mask()

func update_mask() -> bool:
	if _field==null or _texture==null:
		return false
	if _revision==_field.revision:
		return true
	for i in range(_field.cells.size()):
		var color:=Color(0.015,0.025,0.035,0.92)
		match _field.cells[i]:
			Field.VISIBLE: color=Color(0,0,0,0)
			Field.EXPLORED: color=Color(0.035,0.05,0.065,0.55)
		_image.set_pixel(i%_field.dimensions.x,floori(float(i)/float(_field.dimensions.x)),color)
	_texture.update(_image)
	_revision=_field.revision
	return true

func alpha_at(point: Vector2) -> float:
	var index:=_field.cell_index(point) if _field!=null else -1
	if index<0:
		return 1.0
	return _image.get_pixel(index%_field.dimensions.x,floori(float(index)/float(_field.dimensions.x))).a
