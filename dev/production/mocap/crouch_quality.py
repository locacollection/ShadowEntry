"""Measure native crouch candidates against the verified CC0 stance controls.

No asset promotion: both the fitted contact velocity and the requested-axis
world slip are reported. A 30 Hz review is not a 60 Hz live route approval.
"""
import json,math,statistics,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"animations"))
import locomotion_quality as quality
from phase_alignment import align

def world_slip(feet,axis,speed):
    values=[]
    per_foot={}
    for f in quality.FEET:
        points=feet[f]
        low=min(p[1] for p in points)
        errors=[]
        for a,b in zip(points,points[1:]):
            if max(a[1],b[1])<=low+.035 and abs(a[1]-b[1])*30<=.35:
                errors.append(math.hypot((b[0]-a[0])*30+axis[0]*speed,(b[2]-a[2])*30+axis[1]*speed))
        per_foot[f]={"samples":len(errors),"median_slip_mps":statistics.median(errors) if errors else None}
        values.extend(errors)
    return {"speed_mps":speed,"median_slip_mps":statistics.median(values) if values else None,"feet":per_foot}

def heights(trace):
    values=trace["pelvis_heights_m"]
    assert len(values)==len(trace["feet"]["ball_l"]) and all(math.isfinite(v) for v in values)
    return {"median_m":statistics.median(values),"minimum_m":min(values),"maximum_m":max(values)}

def main(folder,baseline,source):
    source_report=json.loads((source/"cycle_report.json").read_text())
    assert source_report["approval"] is False and source_report["selection"]=="crouched_directional_review"
    report=json.loads((folder/"retarget_report.json").read_text())
    assert report["approval"] is False and report["source_family"]=="100STYLE_crouch_review"
    assert {row["id"] for row in report["clips"]}=={row["id"] for row in source_report["clips"]}
    stand=heights(json.loads((baseline/"idle-native-trace.json").read_text()))
    crouch=json.loads((baseline/"crouch_walk-native-trace.json").read_text())
    crouch_height=heights(crouch)
    assert stand["median_m"]-crouch_height["median_m"]>=.10
    results=[]
    for row in report["clips"]:
        id=row["id"]
        quality.LIMITS[id]=(.35,.12,1.5)
        baked=json.loads((folder/(id+"-bake-trace.json")).read_text())
        native=json.loads((folder/(id+"-native-trace.json")).read_text())
        assert baked["id"]==native["id"]==id and baked["fps"]==native["fps"]==30
        result=quality.analyze(id,baked["source_feet"],baked["baked_feet"],native["feet"])
        axis=row["expected_direction_xz"]
        v=result["direction_xz"]
        dot=sum(x*y for x,y in zip(axis,v)) if v else None
        speed=result["estimated_speed_mps"]
        source_speed=row["source_major_speed_mps"]*row["leg_ratio"]
        if dot is None or dot<math.cos(math.radians(30)):
            result["reasons"].append("native_direction_mismatch")
        if speed is None or abs(speed-source_speed)>max(.20,.45*source_speed):
            result["reasons"].append("source_native_speed_divergence")
        error=max(abs(min(baked["source_feet"][f][i][1] for f in quality.FEET)-min(native["feet"][f][i][1] for f in quality.FEET)) for i in range(len(native["feet"]["ball_l"])))
        if error>.06:result["reasons"].append("source_native_ground_height_divergence")
        height=heights(native)
        posture=row["posture_adaptation"]
        if posture["applied"]:
            assert posture["source_motion_modified"] is True
            assert 0<=posture["pelvis_drop_m"]<=.20 and 0<=posture["floor_lift_m"]<=.05
            assert posture["max_foot_error_m"]<=.003
            assert posture["median_knee_flexion_deg"]>=35
            if abs(height["median_m"]-posture["adapted_pelvis"]["median_m"])>.005:
                result["reasons"].append("native_adapted_pelvis_divergence")
            if abs(height["maximum_m"]-posture["adapted_pelvis"]["maximum_m"])>.005:
                result["reasons"].append("native_adapted_peak_height_divergence")
        elif posture["source_motion_modified"]:
            raise ValueError("Inconsistent crouch adaptation provenance")
        if height["median_m"]>stand["median_m"]-.10 or height["maximum_m"]>stand["median_m"]-.05:
            result["reasons"].append("native_crouch_posture_not_maintained")
        runtime_speed=max(0.0,(speed or 0.0)*(dot or 0.0))
        slip=world_slip(native["feet"],axis,runtime_speed)
        if slip["median_slip_mps"] is None or min(f["samples"] for f in slip["feet"].values())<3 or slip["median_slip_mps"]>max(.15,.35*runtime_speed):
            result["reasons"].append("requested_axis_world_slip")
        try:
            phase=align(crouch["feet"],native["feet"])
        except ValueError:
            phase=None
            result["reasons"].append("phase_alignment_unavailable")
        result.update(status="blocked" if result["reasons"] else "calibration_candidate",
            expected_direction_xz=axis,direction_dot=dot,source_native_low_toe_error_m=error,
            phase_alignment=phase,source_window_frames=row["source_window_frames"],
            source_license=row["source_license"],source_credit=row["source_credit"],
            native_pelvis_height=height,standing_reference=stand,crouch_reference=crouch_height,
            posture_adaptation=posture,source_motion_modified=posture["source_motion_modified"],
            requested_axis_contact=slip,axis_contact_fit=row.get("axis_contact_fit"))
        results.append(result)
        print("V2_CROUCH_NATIVE_QUALITY",json.dumps(result,allow_nan=False),flush=True)
    (folder/"crouch_quality_report.json").write_text(json.dumps({"schema":1,"approval":False,"clips":results,"standing_reference":stand,"crouch_reference":crouch_height},indent=2,allow_nan=False)+"\n")
    # Selection is deliberately independent of extraction ranking: only
    # actual native passes can enter this candidate shortlist.
    from crouch_selection import select
    selection=select(source_report,report,results)
    (folder/"crouch_selection_report.json").write_text(json.dumps(selection,indent=2,allow_nan=False)+"\n")
    for direction in selection["directions"]:
        print("V2_CROUCH_SELECTION",json.dumps(direction,allow_nan=False),flush=True)
    print("V2_CROUCH_SELECTION PASS directions=4 candidates="+str(sum(r["selected"] is not None for r in selection["directions"]))+" approved=0")
    print("V2_CROUCH_NATIVE_QUALITY PASS reviewed="+str(len(results))+" candidates="+str(sum(r["status"]=="calibration_candidate" for r in results))+" approved=0")

if __name__=="__main__":main(*map(Path,sys.argv[1:]))
