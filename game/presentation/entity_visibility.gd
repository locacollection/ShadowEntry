extends RefCounted
## A neutral entity's render root may disappear, but its simulation is not
## disabled, freed, moved, or exposed through explored floor memory.
const Field=preload("res://game/environment/visibility_field.gd")
var _root: Node3D
var _samples:=PackedVector3Array()
var seen:=false
var updates:=0
var reveals:=0
var hides:=0

func bind(root: Node3D,height: float) -> bool:
	if _root!=null or not is_instance_valid(root) or not is_finite(height) or height<1.0 or height>2.5:
		return false
	_root=root
	_samples=PackedVector3Array([Vector3(0,height*0.62,0),Vector3(0,height*0.88,0)])
	_root.hide()
	return true

func refresh(field: Field,observers: Array[Dictionary]) -> bool:
	if not is_instance_valid(_root) or field==null:
		return false
	var world:=PackedVector3Array()
	for sample in _samples:
		world.append(_root.to_global(sample))
	var next:=field.visible_samples(observers,world)
	if next and not seen:
		reveals+=1
	elif seen and not next:
		hides+=1
	seen=next
	_root.visible=seen
	updates+=1
	return true
