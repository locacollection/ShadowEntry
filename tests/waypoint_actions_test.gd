extends SceneTree
const Actions=preload("res://game/planning/waypoint_actions.gd")
const Plan=preload("res://game/planning/route_plan.gd")
const Follower=preload("res://game/actors/route_follower.gd")
var failures:=0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures+=1
		push_error(label)

func _clear(_a: Vector2,_b: Vector2) -> bool:
	return true

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	check(not Actions.valid({"type":"unknown"}) and not Actions.valid({"type":"wait","seconds":NAN}) and not Actions.valid({"type":"look","point":Vector2(INF,0)}),"Reject invalid actions")
	var plan:=Plan.new(Vector2.ZERO,_clear)
	var first:=plan.append(Vector2(1,0))
	var second:=plan.append(Vector2(2,0))
	var sequence: Array[Dictionary]=[{"type":"wait","seconds":0.5},{"type":"fixed","angle":0.0},{"type":"go"},{"type":"look","point":Vector2(2,2)}]
	check(plan.set_actions(first,sequence),"Assign ordered actions")
	check(plan.set_actions(second,[{"type":"release"}] as Array[Dictionary]),"Release at next waypoint")
	var f:=Follower.new(Vector2.ZERO,_clear)
	var runner:=Actions.new()
	check(f.load_route(plan,1.0) and f.resume(),"Load action route")
	f.tick(1.0)
	check(f.pending_waypoint_id==first and f.position_m.is_equal_approx(Vector2(1,0)),"Arrive exactly")
	runner.tick(f,0.2,true,true)
	runner.tick(f,0.5,false,true)
	check(absf(runner.elapsed-0.2)<0.0001 and not runner.waiting_signal,"Pause freezes wait and early signal ignored")
	runner.tick(f,0.3,true,true)
	check(runner.waiting_signal and f.fixed_facing and absf(f.facing_rad)<0.001 and f.paused,"Wait then fixed facing then gate; early pulse not carried")
	runner.tick(f,0.1,false,true)
	check(runner.waiting_signal and f.paused,"Paused gate ignores signal")
	runner.tick(f,0.1,true,false)
	check(f.paused,"Gate does not release automatically")
	runner.tick(f,0.1,true,true)
	check(not f.paused and f.look_target==Vector2(2,2),"Explicit signal executes remaining look action")
	f.tick(0.5)
	check(f.position_m.is_equal_approx(Vector2(1.5,0)) and absf(f.facing_rad-atan2(0.5,2.0))<0.001,"Look at point updates independently of travel")
	f.tick(0.5)
	runner.tick(f,0.1,true)
	check(f.status=="completed" and f.look_target==null and not f.fixed_facing,"Release action at endpoint")
	# Timed sweep uses shortest signed angular arc and simulation time.
	var sweep_plan:=Plan.new(Vector2.ZERO,_clear)
	var sweep_id:=sweep_plan.append(Vector2(1,0))
	var sweep: Array[Dictionary]=[{"type":"pie","start":deg_to_rad(170.0),"end":deg_to_rad(-170.0),"seconds":1.0}]
	check(Actions.valid_list(sweep) and sweep_plan.set_actions(sweep_id,sweep),"Accept valid angular sweep")
	check(not Actions.valid({"type":"pie","start":0.0,"end":0.0,"seconds":1.0}),"Reject zero sweep")
	check(not Actions.valid({"type":"pie","start":0.0,"end":1.0,"seconds":NAN}),"Reject nonfinite duration")
	var sweeping:=Follower.new(Vector2.ZERO,_clear)
	var sweep_runner:=Actions.new()
	check(sweeping.load_route(sweep_plan,1.0) and sweeping.resume(),"Load sweep route")
	sweeping.tick(1.0)
	sweep_runner.tick(sweeping,0.5,true)
	check(sweeping.paused and sweeping.fixed_facing and absf(absf(sweeping.facing_rad)-PI)<0.001,"Shortest wraparound half sweep")
	var midpoint:=sweeping.facing_rad
	sweep_runner.tick(sweeping,0.5,false)
	check(sweeping.facing_rad==midpoint and absf(sweep_runner.elapsed-0.5)<0.001,"Tactical pause freezes sweep")
	sweep_runner.tick(sweeping,0.5,true)
	check(sweeping.status=="completed" and absf(angle_difference(sweeping.facing_rad,deg_to_rad(-170.0)))<0.001,"Sweep completes at exact authored heading")
	check(sweeping.position_m.is_equal_approx(Vector2(1,0)),"Sweep does not translate operator")
	print("V2_WAYPOINT_ACTIONS failures=",failures)
	quit(0 if failures==0 else 1)
