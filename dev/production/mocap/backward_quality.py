"""Classify alternate backward bakes without changing the cardinal report."""
import json,math,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"animations"))
import locomotion_quality as quality
from phase_alignment import align

def main(folder,baseline):
    report=json.loads((folder/"retarget_report.json").read_text())
    assert report["approval"] is False and report["source_family"]=="100STYLE_backward_review"
    reference=json.loads((baseline/"walk_forward_mocap-native-trace.json").read_text())["feet"]
    results=[]
    for row in report["clips"]:
        id=row["id"]
        quality.LIMITS[id]=(.35,.12,2.)
        bake=json.loads((folder/(id+"-bake-trace.json")).read_text())
        native=json.loads((folder/(id+"-native-trace.json")).read_text())
        assert bake["id"]==native["id"]==id and bake["fps"]==native["fps"]==30
        r=quality.analyze(id,bake["source_feet"],bake["baked_feet"],native["feet"])
        axis=row["expected_direction_xz"]
        v=r["direction_xz"]
        dot=sum(x*y for x,y in zip(axis,v)) if v else None
        speed=r["estimated_speed_mps"]
        expected_speed=row["source_major_speed_mps"]*row["leg_ratio"]
        if dot is None or dot<math.cos(math.radians(30)):r["reasons"].append("native_direction_mismatch")
        if speed is None or abs(speed-expected_speed)>max(.20,.45*expected_speed):r["reasons"].append("source_native_speed_divergence")
        error=max(abs(min(bake["source_feet"][f][i][1] for f in quality.FEET)-min(native["feet"][f][i][1] for f in quality.FEET)) for i in range(len(native["feet"]["ball_l"])))
        if error>.06:r["reasons"].append("source_native_ground_height_divergence")
        r.update(status="blocked" if r["reasons"] else "calibration_candidate",expected_direction_xz=axis,direction_dot=dot,source_native_low_toe_error_m=error,phase_alignment=align(reference,native["feet"]),source_window_frames=row["source_window_frames"],source_license=row["source_license"],source_credit=row["source_credit"])
        results.append(r)
        print("V2_BACKWARD_NATIVE_QUALITY",json.dumps(r,allow_nan=False),flush=True)
    (folder/"backward_quality_report.json").write_text(json.dumps({"schema":1,"approval":False,"clips":results},indent=2,allow_nan=False)+"\n")
    print("V2_BACKWARD_NATIVE_QUALITY PASS reviewed="+str(len(results))+" approved=0")

if __name__=="__main__":main(*map(Path,sys.argv[1:]))
