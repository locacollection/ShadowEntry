"""Classify a derived moderate crouch idle without changing existing motion gates."""
import hashlib,json,math,statistics,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"animations"))
import locomotion_quality as quality

ID="crouch_idle_moderate"
def read(folder,name):return json.loads((folder/name).read_text())

def main(folder,baseline):
    report=read(folder,"retarget_report.json")
    original=read(baseline,"retarget_report.json")
    original_quality=read(baseline,"locomotion_quality_report.json")
    assert report["approval"] is original["approval"] is original_quality["approval"] is False
    assert report["source_family"]=="CC0_moderate_idle_review" and report["target_sha256"]==original["target_sha256"]
    row,=report["clips"]
    old,=(r for r in original["clips"] if r["id"]=="crouch_idle")
    old_score,=(r for r in original_quality["clips"] if r["id"]=="crouch_idle")
    assert old_score["status"]=="calibration_candidate" and not old_score["reasons"]
    assert row["id"]==ID and row["approval"] is False and row["source_sha256"]==old["source_sha256"]
    assert row["source_clip"]==old["source_clip"]=="Idle_crouching" and row["source_license"]=="CC0-1.0"
    assert row["sha256"]==hashlib.sha256((folder/(ID+".glb")).read_bytes()).hexdigest()
    bake=read(folder,ID+"-bake-trace.json")
    native=read(folder,ID+"-native-trace.json")
    base_native=read(baseline,"crouch_idle-native-trace.json")
    assert bake["id"]==native["id"]==ID and bake["fps"]==native["fps"]==30
    quality.LIMITS[ID]=quality.LIMITS["crouch_idle"]
    result=quality.analyze(ID,bake["source_feet"],bake["baked_feet"],native["feet"])
    heights=native["pelvis_heights_m"]
    assert len(heights)==len(native["feet"]["ball_l"]) and all(math.isfinite(h) for h in heights)
    median=statistics.median(heights)
    posture=row["posture_adaptation"]
    if not posture["applied"]:
        result["reasons"].append("moderate_idle_adaptation_unavailable")
    else:
        assert row["source_motion_modified"] is True and posture["source_motion_modified"] is True
        assert -.34<=posture["pelvis_drop_m"]<=.20 and 0<=posture["floor_lift_m"]<=.05
        assert posture["max_foot_error_m"]<=.003 and posture["median_knee_flexion_deg"]>=35
        if abs(median-posture["adapted_pelvis"]["median_m"])>.005:
            result["reasons"].append("idle_native_posture_divergence")
    if not .65<=median<=.73 or min(heights)<.58 or max(heights)>.79:
        result["reasons"].append("moderate_idle_height")
    drift={}
    for f in native["feet"]:
        points=native["feet"][f]
        base=base_native["feet"][f]
        assert len(points)==len(base)
        drift[f]=max(math.dist((p[0],p[2]),(q[0],q[2])) for p,q in zip(points,base))
        if drift[f]>.005:
            result["reasons"].append(f+":stationary_trajectory_divergence")
    result.update(status="blocked" if result["reasons"] else "calibration_candidate",sha256=row["sha256"],
        target_sha256=report["target_sha256"],source_sha256=row["source_sha256"],source_license=row["source_license"],
        source_motion_modified=row["source_motion_modified"],posture_adaptation=posture,
        native_pelvis={"median_m":median,"minimum_m":min(heights),"maximum_m":max(heights)},
        horizontal_foot_divergence_m=drift)
    (folder/"moderate_idle_quality.json").write_text(json.dumps(result,indent=2,allow_nan=False)+"\n")
    print("V2_MODERATE_IDLE_QUALITY",json.dumps(result,allow_nan=False),flush=True)
    print("V2_MODERATE_IDLE_REVIEW PASS status="+result["status"]+" approved=0")
if __name__=="__main__":main(*map(Path,sys.argv[1:]))
