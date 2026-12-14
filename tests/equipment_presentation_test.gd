extends SceneTree
const Equipment=preload("res://game/presentation/equipment_presentation.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool,message: String) -> void:
	if not condition:
		failures+=1
		push_error(message)

func fixture() -> Dictionary:
	var actor:=Node3D.new()
	root.add_child(actor)
	var s:=Skeleton3D.new()
	actor.add_child(s)
	var mounts: Dictionary={}
	for id in ["helmet","vest"]:
		var i:=s.get_bone_count()
		s.add_bone(id)
		var socket:=Node3D.new()
		actor.add_child(socket)
		var mount:=Node3D.new()
		socket.add_child(mount)
		mount.add_child(Node3D.new())
		mounts[id]={"node":mount,"socket":socket,"bone_index":i}
	s.force_update_all_bone_transforms()
	return {"actor":actor,"skeleton":s,"mounts":mounts}

func _run() -> void:
	var a:=fixture()
	var b:=fixture()
	var first:=Equipment.new()
	var second:=Equipment.new()
	check(first.bind(a["actor"],a["skeleton"],a["mounts"]),"Bind first operator")
	check(second.bind(b["actor"],b["skeleton"],b["mounts"]),"Bind second operator")
	check(not first.bind(a["actor"],a["skeleton"],a["mounts"]),"Reject duplicate bind")
	check(first.slot_ids()==["helmet","vest"],"Stable slot IDs")
	check(first.inspect().is_empty() and second.inspect().is_empty(),"Initial attachment identity")
	check(first.set_visible("vest",false),"Hide registered slot")
	check(first.visibility()["vest"]==false and second.visibility()["vest"]==true,"Independent visibility")
	check(first.inspect().is_empty(),"Hidden slot retains attachment")
	check(not first.set_visible("unknown",false),"Reject unknown slot")
	check(first.set_visible("vest",true),"Restore registered slot")
	var socket: Node3D=a["mounts"]["helmet"]["socket"]
	socket.position.x+=0.04
	check(not first.inspect().is_empty(),"Detect attachment drift")
	socket.position.x-=0.04
	check(first.inspect().is_empty(),"Restore correct attachment")
	var mount: Node3D=a["mounts"]["vest"]["node"]
	mount.scale=Vector3(1.1,1,1)
	check(not first.inspect().is_empty(),"Detect gear resize")
	mount.scale=Vector3.ONE
	check(first.inspect().is_empty(),"Restore gear scale")
	a["actor"].scale=Vector3(1.1,1.1,1.1)
	check(not first.inspect().is_empty(),"Detect operator resize")
	a["actor"].scale=Vector3.ONE
	var invalid:=Equipment.new()
	var duplicate: Dictionary=a["mounts"].duplicate()
	duplicate["duplicate"]=duplicate["helmet"]
	check(not invalid.bind(a["actor"],a["skeleton"],duplicate),"Reject duplicate socket ownership")
	check(invalid.slot_ids().is_empty(),"Failed binding is atomic")
	a["actor"].free()
	b["actor"].free()
	print("V2_EQUIPMENT_PRESENTATION_TEST failures=",failures)
	quit(0 if failures==0 else 1)
