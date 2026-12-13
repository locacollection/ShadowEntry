extends RefCounted
## Review-only native assembly. No production catalog or gameplay animation.
const COMPONENTS := {"helmet":{"socket":"HeadSocket","bone":"head"},"vest":{"socket":"TorsoSocket","bone":"spine_03"}}
const PALETTES := ["navy","charcoal"]

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

static func _verified_model(path: String,digest: String,validation_path: String) -> Node3D:
	if digest.length()!=64 or not FileAccess.file_exists(path) or FileAccess.get_sha256(path)!=digest:
		return null
	var checked := _read(validation_path)
	if not checked.get("issues") is Dictionary or checked["issues"].get("numErrors")!=0:
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path,state)!=OK:
		return null
	return document.generate_scene(state) as Node3D

static func _find_skeleton(node: Node) -> Skeleton3D:
	var skeleton := node as Skeleton3D
	if skeleton!=null:
		return skeleton
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found!=null:
			return found
	return null

static func _failure(message: String,root: Node3D=null) -> Dictionary:
	if root!=null:
		root.free()
	return {"ok":false,"error":message,"root":null}

static func build(character_dir: String,kit_dir: String,palette: String) -> Dictionary:
	if palette not in PALETTES:
		return _failure("Unsupported character palette")
	var report := _read(character_dir.path_join("clothed_report.json"))
	var kit := _read(kit_dir.path_join("kit_report.json"))
	if report.get("status")!="candidate" or report.get("approval")!=false or report.get("costume")!=true or kit.get("status")!="candidate" or kit.get("approval")!=false:
		return _failure("Unverified character or equipment report")
	if report.get("rig")!="se_humanoid_v1" or kit.get("rig")!=report["rig"] or kit.get("source_commit")!=report.get("source_commit") or absf(float(kit.get("source_height_m",0))-float(report.get("height_m",1)))>0.001:
		return _failure("Character and kit rig identity mismatch")
	var root := _verified_model(character_dir.path_join("clothed_candidate.glb"),String(report.get("sha256","")),character_dir.path_join("validation.json"))
	if root==null:
		return _failure("Clothed character import failed")
	var skeleton := _find_skeleton(root)
	if skeleton==null or skeleton.get_bone_count()!=int(report.get("bones",0)) or skeleton.get_bone_count()!=53:
		return _failure("Imported skeleton contract mismatch",root)
	if not kit.get("variants") is Dictionary or not kit["variants"].get(palette) is Dictionary or not kit.get("components") is Dictionary:
		return _failure("Missing kit metadata",root)
	var mounts := {}
	for component in COMPONENTS:
		var contract: Dictionary = COMPONENTS[component]
		var row: Variant = kit["components"].get(component)
		if not row is Dictionary or row.get("bone")!=contract["bone"] or row.get("socket")!=contract["socket"]:
			return _failure("Component mount metadata mismatch",root)
		var bone_index := skeleton.find_bone(contract["bone"])
		var socket := root.find_child(contract["socket"],true,false) as Node3D
		if bone_index<0 or socket==null:
			return _failure("Missing imported bone socket: "+component,root)
		var file := String(component)+"_"+palette
		var gear := _verified_model(kit_dir.path_join(file+".glb"),String(kit["variants"][palette].get(component,"")),kit_dir.path_join(file+"-validation.json"))
		if gear==null:
			return _failure("Equipment import failed: "+component,root)
		var mount := Node3D.new()
		mount.name=String(component)+"_mount"
		socket.add_child(mount)
		mount.add_child(gear)
		mounts[component]={"node":mount,"socket":socket,"bone_index":bone_index,"rest_matrix":row["rest_socket_matrix"]}
	return {"ok":true,"error":"","root":root,"skeleton":skeleton,"mounts":mounts,"palette":palette,"height_m":float(report["height_m"])}

## Convert source Blender Z-up matrix to Godot/glTF Y-up, preserving translation and basis.
static func expected_socket(rows: Array) -> Transform3D:
	var b := Basis(Vector3(float(rows[0][0]),float(rows[1][0]),float(rows[2][0])),Vector3(float(rows[0][1]),float(rows[1][1]),float(rows[2][1])),Vector3(float(rows[0][2]),float(rows[1][2]),float(rows[2][2])))
	var t := Transform3D(b,Vector3(float(rows[0][3]),float(rows[1][3]),float(rows[2][3])))
	var convert := Transform3D(Basis(Vector3.RIGHT,Vector3(0,0,-1),Vector3.UP),Vector3.ZERO)
	return convert*t*convert.affine_inverse()

static func verify_rest(assembled: Dictionary) -> String:
	var root: Node3D = assembled["root"]
	for component in COMPONENTS:
		var entry: Dictionary = assembled["mounts"][component]
		var mount: Node3D = entry["node"]
		var actual := root.global_transform.affine_inverse()*mount.global_transform
		var expected := expected_socket(entry["rest_matrix"])
		if actual.origin.distance_to(expected.origin)>0.015:
			return "Socket translation mismatch: "+component+" actual="+str(actual.origin)+" expected="+str(expected.origin)
		if (actual.basis.x-expected.basis.x).length()>0.025 or (actual.basis.y-expected.basis.y).length()>0.025 or (actual.basis.z-expected.basis.z).length()>0.025:
			return "Socket orientation mismatch: "+component
		if not actual.basis.get_scale().is_equal_approx(Vector3.ONE) or mount.scale!=Vector3.ONE:
			return "Unexpected equipment scale: "+component
	return ""
