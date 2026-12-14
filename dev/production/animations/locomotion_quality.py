"""Evaluate measured source, bake and native motion; never grant production approval."""
import json
import math
import statistics
import sys
from pathlib import Path

FPS = 30
LIMITS = {
    "idle": (0.09, 0.0, 0.08),
    "walk_forward": (0.40, 0.25, 2.0),
    "run_forward": (0.65, 0.75, 4.0),
    "crouch_idle": (0.09, 0.0, 0.08),
    "crouch_walk": (0.35, 0.15, 1.5),
}
FEET = ("ball_l", "ball_r")
# Native peak-to-peak toe lift measured by PR #212, job 151196243289.
# This is a comparison baseline, not a relaxed approval threshold.
BASELINE_LIFT = {
    "walk_forward": (0.2843859047, 0.3773369864),
    "run_forward": (0.9611626640, 1.4006185941),
    "crouch_walk": (0.9603497498, 0.6646975465),
}
def compare_baseline(result):
    baseline=BASELINE_LIFT.get(result["id"])
    if baseline is None: return None
    current=[result["metrics"]["native"][f]["lift_m"] for f in FEET]
    change=[new-old for new,old in zip(current,baseline)]
    return {"baseline_job":151196243289,"previous_lift_m":list(baseline),
            "current_lift_m":current,"change_m":change,
            "both_improved":all(v<0 for v in change),
            "any_regressed":any(v>0.02 for v in change)}

def median(rows):
    return statistics.median(rows)
def dist(a,b):
    return math.dist(a,b)
def validate(traces,frames):
    if set(traces)!={"foot_l","foot_r","ball_l","ball_r"}:
        raise ValueError("Missing foot trajectories")
    for points in traces.values():
        if len(points)!=frames or any(len(p)!=3 or not all(math.isfinite(v) for v in p) for p in points):
            raise ValueError("Invalid trajectory")
def metrics(points):
    heights=[p[1] for p in points]
    return {"lift_m":max(heights)-min(heights),"minimum_y_m":min(heights),
            "peak_step_m":max(dist(a,b) for a,b in zip(points,points[1:])),
            "seam_m":dist(points[0],points[-1])}
def analyze(id,source,bake,native):
    frames=len(native["ball_l"])
    if frames<3: raise ValueError("Too few frames")
    for stage in (source,bake,native): validate(stage,frames)
    limit,min_speed,max_speed=LIMITS[id]
    rows={stage:{f:metrics(data[f]) for f in FEET} for stage,data in (("source",source),("bake",bake),("native",native))}
    reasons=[]
    for f in FEET:
        a,b,c=(rows[s][f] for s in ("source","bake","native"))
        if c["lift_m"]>limit: reasons.append(f+":excessive_lift")
        if c["peak_step_m"]>0.18: reasons.append(f+":abrupt_motion")
        if c["minimum_y_m"]<-.04: reasons.append(f+":ground_penetration")
        if c["minimum_y_m"]>0.06: reasons.append(f+":floating_above_ground")
        if c["seam_m"]>0.12: reasons.append(f+":loop_discontinuity")
        if abs(a["lift_m"]-b["lift_m"])>0.15: reasons.append(f+":source_bake_lift_divergence")
        if abs(b["lift_m"]-c["lift_m"])>0.08: reasons.append(f+":bake_native_lift_divergence")
    # Detect common vertical drift even if the cycle's relative lift is normal.
    if id in BASELINE_LIFT:
        floor_error=max(abs(min(source[f][i][1] for f in FEET)-min(native[f][i][1] for f in FEET)) for i in range(frames))
        if floor_error>0.06: reasons.append("source_native_ground_height_divergence")
    else: floor_error=None
    # A planted foot should move opposite body translation in an in-place cycle.
    # Use signed vectors, not mean absolute foot speed.
    contact={}
    candidates=[]
    for f in FEET:
        points=native[f]; low=min(p[1] for p in points)
        vectors=[]
        for a,b in zip(points,points[1:]):
            if max(a[1],b[1])<=low+0.035 and abs(b[1]-a[1])*FPS<=0.35:
                vectors.append(((a[0]-b[0])*FPS,(a[2]-b[2])*FPS))
        contact[f]={"samples":len(vectors)}
        if len(vectors)<3: reasons.append(f+":insufficient_contact_samples")
        candidates.extend(vectors)
    speed=None; direction=None; residual=None
    if candidates:
        velocity=(median([v[0] for v in candidates]),median([v[1] for v in candidates]))
        speed=math.hypot(*velocity)
        residual=median([dist(v,velocity) for v in candidates])
        direction=[x/speed for x in velocity] if speed>0.05 else None
        if not min_speed<=speed<=max_speed: reasons.append("speed_out_of_range")
        if residual>max(0.15,speed*0.35): reasons.append("inconsistent_contact_velocity")
    else: reasons.append("no_contact_velocity")
    return {"id":id,"status":"blocked" if reasons else "calibration_candidate",
            "reasons":reasons,"metrics":rows,"contact":contact,
            "estimated_speed_mps":speed,"direction_xz":direction,"median_residual_mps":residual,
            "source_native_low_toe_error_m":floor_error,"runtime_speed_mps":None,"approval":False,"foot_contact_approved":False}
def main(folder):
    folder=Path(folder)
    report=json.loads((folder/"retarget_report.json").read_text())
    assert report["approval"] is False
    results=[]
    for row in report["clips"]:
        id=row["id"]
        bake=json.loads((folder/(id+"-bake-trace.json")).read_text())
        native=json.loads((folder/(id+"-native-trace.json")).read_text())
        assert bake["id"]==native["id"]==id and bake["fps"]==native["fps"]==FPS
        result=analyze(id,bake["source_feet"],bake["baked_feet"],native["feet"])
        result["retarget_method"]=row.get("retarget_method","rest_rotation_v1")
        result["comparison_to_pr212"]=compare_baseline(result)
        result["time_stretch"]=row.get("time_stretch",1.0)
        result["ground_offset_range_m"]=row.get("ground_offset_range_m")
        results.append(result)
        print("V2_LOCOMOTION_QUALITY",json.dumps(result,allow_nan=False,separators=(",",":")))
    assert set(r["id"] for r in results)==set(LIMITS) and len(results)==5
    (folder/"locomotion_quality_report.json").write_text(json.dumps({"schema":1,"approval":False,"clips":results},indent=2,allow_nan=False)+"\n")
    print("V2_LOCOMOTION_QUALITY PASS reviewed=5 approved=0 blocked="+str(sum(r["status"]=="blocked" for r in results)))
if __name__=="__main__": main(sys.argv[1])
