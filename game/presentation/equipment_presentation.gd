extends RefCounted
## Independent presentation-only equipment slots bound to authored rig sockets.
## Never changes collision, movement, bone poses, or the character's scale.
const POSITION_LIMIT:=0.025
const BASIS_LIMIT:=0.04
var _actor: Node3D
var _skeleton: Skeleton3D
var _slots: Dictionary={}
var samples:=0
var peak_position_error_m:=0.0
var peak_basis_error:=0.0

func bind(actor: Node3D,skeleton: Skeleton3D,mounts: Dictionary) -> bool:
	if _actor!=null or actor==null or skeleton==null or not actor.is_inside_tree() or not actor.is_ancestor_of(skeleton) or mounts.is_empty():
		return false
	var pending: Dictionary={}
	for id in mounts:
		if not id is String or id.is_empty():
			return false
		var row: Dictionary=mounts[id]
		var mount: Node3D=row.get("node")
		var socket: Node3D=row.get("socket")
		var index:=int(row.get("bone_index",-1))
		if mount==null or socket==null or index<0 or index>=skeleton.get_bone_count() or mount.get_parent()!=socket or not actor.is_ancestor_of(socket) or mount.get_child_count()!=1 or mount.transform!=Transform3D.IDENTITY:
			return false
		var model:=mount.get_child(0) as Node3D
		if model==null or not mount.visible:
			return false
		var bone:=skeleton.global_transform*skeleton.get_bone_global_pose(index)
		var offset:=bone.affine_inverse()*mount.global_transform
		if not offset.is_finite() or not offset.basis.get_scale().is_equal_approx(Vector3.ONE):
			return false
		for existing in pending.values():
			if existing["mount"]==mount or existing["socket"]==socket:
				return false
		pending[id]={"mount":mount,"socket":socket,"bone_index":index,"offset":offset,"visible":true}
	_actor=actor
	_skeleton=skeleton
	_slots=pending
	return true

func slot_ids() -> Array:
	var ids:=_slots.keys()
	ids.sort()
	return ids

func set_visible(id: String,value: bool) -> bool:
	if not _slots.has(id):
		return false
	var slot: Dictionary=_slots[id]
	var mount: Node3D=slot["mount"]
	if not is_instance_valid(mount) or mount.get_parent()!=slot["socket"]:
		return false
	mount.visible=value
	slot["visible"]=value
	return true

func visibility() -> Dictionary:
	var result: Dictionary={}
	for id in _slots:
		result[id]=_slots[id]["visible"]
	return result

## Inspect actual rendered attachment nodes after the native bone update.
## The check is deliberately separate from pose sampling and gameplay.
func inspect() -> String:
	if not is_instance_valid(_actor) or not is_instance_valid(_skeleton) or _slots.is_empty() or not _actor.scale.is_equal_approx(Vector3.ONE):
		return "Invalid equipment rig or actor scale."
	for id in _slots:
		var slot: Dictionary=_slots[id]
		var mount: Node3D=slot["mount"]
		if not is_instance_valid(mount) or mount.get_parent()!=slot["socket"] or mount.get_child_count()!=1 or mount.transform!=Transform3D.IDENTITY or mount.visible!=slot["visible"]:
			return "Equipment slot changed outside presentation: "+id
		var bone:=_skeleton.global_transform*_skeleton.get_bone_global_pose(int(slot["bone_index"]))
		var actual:=bone.affine_inverse()*mount.global_transform
		var expected: Transform3D=slot["offset"]
		if not actual.is_finite() or not actual.basis.get_scale().is_equal_approx(Vector3.ONE):
			return "Equipment transform is invalid: "+id
		var position_error:=actual.origin.distance_to(expected.origin)
		var basis_error:=maxf((actual.basis.x-expected.basis.x).length(),maxf((actual.basis.y-expected.basis.y).length(),(actual.basis.z-expected.basis.z).length()))
		peak_position_error_m=maxf(peak_position_error_m,position_error)
		peak_basis_error=maxf(peak_basis_error,basis_error)
		if position_error>POSITION_LIMIT or basis_error>BASIS_LIMIT:
			return "Equipment attachment drift: "+id+" position="+str(position_error)+" basis="+str(basis_error)
	samples+=1
	return ""

func evidence() -> Dictionary:
	return {"slots":slot_ids(),"samples":samples,"peak_position_error_m":peak_position_error_m,"peak_basis_error":peak_basis_error,"visibility":visibility(),"approval":false}
