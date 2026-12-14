extends RefCounted
## Developer review only. Load verified candidate maps, never runtime source URLs.
static func load_candidate(directory: String, asset_id: String, repeat_m: float) -> StandardMaterial3D:
	if repeat_m<=0.0:
		return null
	var manifest_path := directory.path_join("manifest.json")
	if not FileAccess.file_exists(manifest_path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not data is Dictionary or data.get("provider")!="Poly Haven" or data.get("asset_id")!=asset_id or data.get("license")!="CC0-1.0" or data.get("kind")!="material" or data.get("status")!="candidate" or data.get("approval")!=false or not data.get("files") is Dictionary:
		return null
	var textures := {}
	for name in ["albedo.jpg","normal_gl.jpg","roughness.jpg","ao.jpg","metallic.jpg"]:
		if not data["files"].has(name):
			if name in ["albedo.jpg","normal_gl.jpg","roughness.jpg"]:
				return null
			continue
		var record: Variant = data["files"][name]
		var path := directory.path_join(name)
		if not record is Dictionary or not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=record.get("sha256"):
			return null
		var image := Image.load_from_file(path)
		if image==null or image.is_empty():
			return null
		image.generate_mipmaps()
		textures[name]=ImageTexture.create_from_image(image)
	var mat := StandardMaterial3D.new()
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.albedo_texture=textures["albedo.jpg"]
	mat.normal_enabled=true
	mat.normal_texture=textures["normal_gl.jpg"]
	mat.roughness=1.0
	mat.roughness_texture=textures["roughness.jpg"]
	mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.metallic=0.0
	# Wood and plaster are dielectric; do not assign arbitrary metallic maps.
	if textures.has("ao.jpg"):
		mat.ao_enabled=true
		mat.ao_texture=textures["ao.jpg"]
		mat.ao_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.uv1_scale=Vector3(1.0/repeat_m,1.0/repeat_m,1.0)
	return mat
