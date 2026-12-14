extends SceneTree
const Library=preload("res://game/presentation/contact_profile_library.gd")
var failures:=0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	var identities={"walk_back":{"source_id":"fixture","sha256":"fixture"}}
	var rows: Array[Dictionary]=[]
	for i in range(8):
		var points: Array=[]
		var axis: Vector2=Library.AXES[i].normalized()
		for j in range(61):
			points.append([0.01*sin(TAU*float(j)/60.0)*axis.x,0.01*sin(TAU*float(j)/60.0)*axis.y])
		rows.append({"direction":Library.LABELS[i],"direction_xz":[axis.x,axis.y],"approval":false,"samples":61,"left":points.duplicate(true),"right":points.duplicate(true),"lift_m":0.01,"stride_scale":0.9+0.02*i,"replay":[{"actor":0,"status":"calibration_candidate"},{"actor":1,"status":"calibration_candidate"}]})
	var report={"schema":1,"approval":false,"source_clips":identities,"profiles":rows}
	var library:=Library.new()
	check(library.load_report(report,identities),"Valid source-bound profile report")
	var exact:=library.sample(Vector2.DOWN,0.25)
	check(absf(float(exact["stride"])-0.9)<0.0001 and float(exact["blend"])==0.0,"Exact forward profile")
	var intermediate:=library.sample(Vector2(sin(PI/8),cos(PI/8)),0.25)
	check(absf(float(intermediate["stride"])-0.91)<0.0001 and absf(float(intermediate["blend"])-0.5)<0.0001,"Interpolate adjacent stride")
	var wrap_a:=library.sample(Vector2(-0.0001,1),0.25)
	var wrap_b:=library.sample(Vector2(0.0001,1),0.25)
	var left_a: Vector2=wrap_a["left"]
	var left_b: Vector2=wrap_b["left"]
	check(left_a.distance_to(left_b)<0.0001 and absf(float(wrap_a["stride"])-float(wrap_b["stride"]))<0.0001,"Continuous angle seam")
	var phase_a:=library.sample(Vector2.DOWN,0.0)
	var phase_b:=library.sample(Vector2.DOWN,1.0)
	check(phase_a["left"]==phase_b["left"],"Continuous gait seam")
	check(library.sample(Vector2.ZERO,0.0).is_empty(),"Reject stationary direction")
	check(not library.load_report(report,{}),"Reject source mismatch")
	check(library.profiles.is_empty(),"Failed load clears profiles")
	rows[0]["left"][2]=[0.2,0.]
	check(not library.load_report(report,identities),"Reject unsafe offset")
	var first:=Library.Runtime.new()
	var second:=Library.Runtime.new()
	first.left=Vector2(0.01,0)
	check(second.left==Vector2.ZERO,"Independent correction state")
	first.reset()
	check(first.left==Vector2.ZERO,"Reset correction state")
	print("V2_CONTACT_LIBRARY_TEST failures=",failures)
	quit(0 if failures==0 else 1)
