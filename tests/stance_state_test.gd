extends SceneTree
const Stance=preload("res://game/actors/stance_state.gd")
var failures:=0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	var first:=Stance.new()
	var second:=Stance.new()
	check(first.current=="stand" and not first.pending(),"Standing default")
	check(not first.request("invalid"),"Invalid request rejected")
	check(first.request("crouch") and first.pending(),"Crouch requested")
	check(first.tick(0.1,false) and first.elapsed==0.0,"Paused transition does not advance")
	check(first.tick(0.18,true) and first.current=="stand","Movement held during transition")
	check(first.tick(0.18,true) and first.current=="crouch" and not first.pending(),"Transition completes")
	check(not first.tick(0.1,true),"Completed stance releases movement")
	check(second.current=="stand" and not second.pending(),"Independent operator stance")
	check(first.request("stand") and first.tick(0.1,true),"Begin standing")
	check(first.request("crouch") and first.pending() and first.elapsed==0.0,"Interrupted stance settles to requested pose")
	check(first.tick(0.36,true) and first.current=="crouch" and not first.pending(),"Interrupted stance settles")
	check(Stance.forward_compatible(Vector2.DOWN,0),"Forward movement permitted")
	check(Stance.forward_compatible(Vector2.RIGHT,PI/2),"World movement evaluated against facing")
	check(not Stance.forward_compatible(Vector2.RIGHT,0),"Unsupported strafe rejected")
	check(not Stance.forward_compatible(Vector2.UP,0),"Unsupported backward movement rejected")
	check(not Stance.forward_compatible(Vector2(NAN,0),0),"Nonfinite direction rejected")
	print("V2_STANCE_STATE_TEST failures=",failures)
	quit(0 if failures==0 else 1)
