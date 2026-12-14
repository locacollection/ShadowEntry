"""Deterministic, fail-closed selection of reviewed crouched source alternatives."""
import math

DIRECTIONS={"forward":"crouch_forward_mocap","backward":"crouch_back_mocap","left":"crouch_left_mocap","right":"crouch_right_mocap"}
BASELINE_FRAMES={"forward":[2682,2715],"backward":[798,833],"left":[1960,2008],"right":[81,120]}

def select(source,baked,scores):
    assert source["approval"] is baked["approval"] is False
    assert source["selection"]=="crouched_directional_review" and baked["source_family"]=="100STYLE_crouch_review"
    src={r["id"]:r for r in source["clips"]}
    dst={r["id"]:r for r in baked["clips"]}
    reviewed={r["id"]:r for r in scores}
    assert len(src)==len(source["clips"])==len(dst)==len(baked["clips"])==len(reviewed)==len(scores)<=13
    assert src.keys()==dst.keys()==reviewed.keys()
    directions=[]
    for direction,base in DIRECTIONS.items():
        variants=[r for r in src.values() if r["direction"]==direction]
        allowed={base} if direction=="forward" else {base}|{f"{base}_alt_{i}" for i in range(1,4)}
        assert all(r["id"] in allowed for r in variants)
        assert base in src and [src[base]["start_frame"],src[base]["end_frame"]]==BASELINE_FRAMES[direction], "Original comparison window changed"
        rows=[]
        for row in variants:
            id=row["id"];score=reviewed[id];bake=dst[id]
            assert row["approval"] is bake["approval"] is score["approval"] is False
            frames=[row["start_frame"],row["end_frame"]]
            assert bake["source_cycle_sha256"]==row["sha256"] and bake["source_window_frames"]==score["source_window_frames"]==frames
            assert bake["source_direction"]==direction and bake["source_recording"]==row["source_recording"]
            assert bake["recording_sha256"]==row["source_sha256"]
            if id!=base:
                assert abs(frames[0]-BASELINE_FRAMES[direction][0])>=75
            height=score["native_pelvis_height"]["median_m"]
            slip=score["requested_axis_contact"]["median_slip_mps"]
            residual=score["median_residual_mps"]
            speed=score["requested_axis_contact"]["speed_mps"]
            assert math.isfinite(height) and math.isfinite(speed)
            valid=score["status"]=="calibration_candidate" and not score["reasons"] and slip is not None and residual is not None and math.isfinite(slip) and math.isfinite(residual)
            assert not valid or slip<=max(.15,.35*speed)+1e-8
            rows.append({"id":id,"frames":frames,"status":score["status"],"reasons":score["reasons"],"source_cycle_sha256":row["sha256"],"retarget_sha256":bake["sha256"],"pelvis_m":height,"axis_slip_mps":slip,"residual_mps":residual,"speed_mps":speed,"eligible":valid})
        passing=[r for r in rows if r["eligible"]]
        # Prioritize measured world slip, then fitted residual, then
        # moderate-crouch consistency. No gate is changed by this ranking.
        selected=min(passing,key=lambda r:(r["axis_slip_mps"],r["residual_mps"],abs(r["pelvis_m"]-.70),r["id"])) if passing else None
        baseline=next(r for r in rows if r["id"]==base)
        directions.append({"direction":direction,"baseline":baseline,"selected":selected,"alternatives_reviewed":len(rows)-1,"candidates":rows,"approval":False})
    assert sum(len(r["candidates"]) for r in directions)==len(src)
    return {"schema":1,"approval":False,"target_sha256":baked["target_sha256"],"directions":directions}
