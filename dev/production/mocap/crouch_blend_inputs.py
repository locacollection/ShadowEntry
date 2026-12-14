"""Bind four measured moderate-crouch candidates to a single phase reference."""
import hashlib,json,math,sys
from pathlib import Path
from phase_alignment import align

# Exact source windows selected by the successful PR #242 comparison.
LOCK={
 "forward":("crouch_forward_mocap",[2682,2715],"aaf3903a2e8492ec8a7c9ff03ef869e0192176bd0f34a426d248258179a56d93",[0,1]),
 "backward":("crouch_back_mocap_alt_1",[138,172],"392a3826b09c7ca25dbfeb13d429457783093c34d487b76dc0a9581aae758ec5",[0,-1]),
 "left":("crouch_left_mocap_alt_2",[543,577],"0b9b6af3b088d7e707f06eae42e9990fc089a4ba3c2c9166915b3f2c99986ae1",[1,0]),
 "right":("crouch_right_mocap_alt_1",[192,232],"cbf2dfdbd8383fc970a64f074bbe5e0c275798ec7c88615b2a23068803b5e487",[-1,0]),
}
def read(folder,name):return json.loads((folder/name).read_text())
def main(folder):
    selection=read(folder,"crouch_selection_report.json")
    motion=read(folder,"retarget_report.json")
    quality=read(folder,"crouch_quality_report.json")
    assert selection["approval"] is motion["approval"] is quality["approval"] is False
    assert motion["source_family"]=="100STYLE_crouch_review" and selection["target_sha256"]==motion["target_sha256"]
    assert len(selection["directions"])==4 and {r["direction"] for r in selection["directions"]}==set(LOCK)
    reference=read(folder,LOCK["forward"][0]+"-native-trace.json")["feet"]
    rows=[]
    for direction,(id,frames,source_digest,axis) in LOCK.items():
        chosen=next(r for r in selection["directions"] if r["direction"]==direction)["selected"]
        assert chosen and chosen["eligible"] is True and chosen["id"]==id and chosen["frames"]==frames
        assert chosen["source_cycle_sha256"]==source_digest
        bake,=(r for r in motion["clips"] if r["id"]==id)
        score,=(r for r in quality["clips"] if r["id"]==id)
        assert bake["approval"] is score["approval"] is False and score["status"]=="calibration_candidate" and not score["reasons"]
        assert bake["source_direction"]==direction and bake["source_window_frames"]==frames and bake["source_cycle_sha256"]==source_digest
        assert chosen["retarget_sha256"]==bake["sha256"]==hashlib.sha256((folder/(id+".glb")).read_bytes()).hexdigest()
        assert all(abs(a-b)<1e-5 for a,b in zip(axis,score["expected_direction_xz"]))
        speed=score["requested_axis_contact"]["speed_mps"]
        assert .12<=speed<=1.5 and score["requested_axis_contact"]["median_slip_mps"]<=max(.15,.35*speed)
        assert abs(score["native_pelvis_height"]["median_m"]-.70)<.03
        phase=align(reference,read(folder,id+"-native-trace.json")["feet"])
        assert 0<=phase["phase_offset_cycles"]<1 and math.isfinite(phase["profile_rmse"])
        rows.append({"id":id,"direction":direction,"axis":axis,"speed_mps":speed,"phase_alignment":phase,
                     "source_window_frames":frames,"source_cycle_sha256":source_digest,"sha256":bake["sha256"],
                     "source_credit":score["source_credit"],"source_license":score["source_license"],"approval":False})
    result={"schema":1,"approval":False,"family":"moderate_crouch","target_sha256":motion["target_sha256"],"phase_reference":LOCK["forward"][0],"clips":rows}
    (folder/"crouch_blend_inputs.json").write_text(json.dumps(result,indent=2,allow_nan=False)+"\n")
    print("V2_CROUCH_BLEND_INPUTS PASS clips=4 approved=0")
if __name__=="__main__":main(Path(sys.argv[1]))
