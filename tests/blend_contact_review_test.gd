extends SceneTree
const Review=preload("res://game/presentation/blend_contact_review.gd")
var failures:=0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	var rows: Array[Dictionary]=[]
	for i in range(61):
		var row: Dictionary={}
		for side in ["l","r"]:
			var phase:=fposmod(float(i)/60.0+(0.5 if side=="r" else 0.0),1.0)
			var x: float
			var y: float
			if phase<0.5:
				x=-0.3*phase
				y=0.0
			else:
				x=-0.15+0.3*(phase-0.5)
				y=0.15*sin((phase-0.5)*TAU)
			var point:=Vector3(x,y,0.0)
			row["foot_"+side]=point
			row["ball_"+side]=point
		rows.append(row)
	var result:=Review.measure(rows,Vector2(0.005,0.0))
	check(result["status"]=="calibration_candidate","Ideal periodic planted-foot contact")
	check(float(result["median_world_slip_mps"])<0.001,"World velocity cancels planted motion")
	var wrong:=Review.measure(rows,Vector2(0.0,0.005))
	check(wrong["status"]=="blocked" and "world_contact_slip" in wrong["reasons"],"Wrong direction produces world slip")
	for row in rows:
		for name in Review.FEET:
			var p: Vector3=row[name]
			p.y-=0.1
			row[name]=p
	var submerged:=Review.measure(rows,Vector2(0.005,0.0))
	check("ball_l:ground_penetration" in submerged["reasons"],"Ground penetration blocked")
	check(submerged["approval"]==false,"Review never grants approval")
	print("V2_BLEND_CONTACT_TEST failures=",failures)
	quit(0 if failures==0 else 1)
