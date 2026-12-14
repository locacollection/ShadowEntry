"""Classify native retargeted cardinal motion using actual foot traces."""
import json, math, sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"animations"))
import locomotion_quality as quality
from phase_alignment import align

IDS={"walk_forward_mocap","walk_back","walk_left","walk_right"}
# Actual native measurements from PR #225, job 151374636591.
BASELINE={"walk_forward_mocap":.1568929159213944,"walk_back":.21708481175371214,"walk_left":.17005434842647543,"walk_right":.1807835444818518}

def main(folder):
    report=json.loads((folder/"retarget_report.json").read_text())
    assert report["approval"] is False and report["source_family"]=="100STYLE"
    assert len(report["clips"])==4 and {r["id"] for r in report["clips"]}==IDS
    reference=json.loads((folder/"walk_forward_mocap-native-trace.json").read_text())["feet"]
    results=[]
    for row in report["clips"]:
        id=row["id"]
        quality.LIMITS[id]=(.35,.12,2.0)
        bake=json.loads((folder/(id+"-bake-trace.json")).read_text())
        native=json.loads((folder/(id+"-native-trace.json")).read_text())
        assert bake["id"]==native["id"]==id and bake["fps"]==native["fps"]==30
        r=quality.analyze(id,bake["source_feet"],bake["baked_feet"],native["feet"])
        expected=row["expected_direction_xz"]
        measured=r["direction_xz"]
        dot=sum(x*y for x,y in zip(expected,measured)) if measured is not None else None
        if dot is None or dot<math.cos(math.radians(30)):
            r["reasons"].append("native_direction_mismatch")
        speed=r["estimated_speed_mps"]
        source_speed=row["source_major_speed_mps"]*row["leg_ratio"]
        if speed is None or abs(speed-source_speed)>max(.20,.45*source_speed):
            r["reasons"].append("source_native_speed_divergence")
        frames=len(native["feet"]["ball_l"])
        error=max(abs(min(bake["source_feet"][f][i][1] for f in quality.FEET)-min(native["feet"][f][i][1] for f in quality.FEET)) for i in range(frames))
        if error>.06:
            r["reasons"].append("source_native_ground_height_divergence")
        r.update({"status":"blocked" if r["reasons"] else "calibration_candidate","expected_direction_xz":expected,"direction_dot":dot,"scaled_source_speed_mps":source_speed,"source_native_low_toe_error_m":error,"source_license":row["source_license"],"source_credit":row["source_credit"],"retarget_method":row["retarget_method"]})
        residual=r["median_residual_mps"]
        r["comparison_to_pr225"]={"previous_residual_mps":BASELINE[id],"change_mps":None if residual is None else residual-BASELINE[id]}
        r["contact_correction"]=row.get("contact_correction")
        r["leg_contact_ik"]=row.get("leg_contact_ik")
        r["phase_alignment"]=align(reference,native["feet"])
        results.append(r)
        print("V2_DIRECTIONAL_NATIVE_QUALITY",json.dumps(r,allow_nan=False,separators=(",",":")))
    (folder/"directional_quality_report.json").write_text(json.dumps({"schema":1,"approval":False,"clips":results},indent=2,allow_nan=False)+"\n")
    print("V2_DIRECTIONAL_NATIVE_QUALITY PASS reviewed=4 candidates="+str(sum(r["status"]=="calibration_candidate" for r in results))+" approved=0")

if __name__=="__main__": main(Path(sys.argv[1]))
