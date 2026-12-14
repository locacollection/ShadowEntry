"""Select genuine crouched cardinal cycles from pinned 100STYLE recordings.

Source-direction, seam, planted-contact and crouch-posture evidence are
independent gates. Missing directions are explicitly blocked, never mirrored.
"""
import hashlib,json,math,statistics,sys
from pathlib import Path
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
sys.path.insert(0,str(HERE.parent/"animations"))
from mathutils import Vector
from analyze import sample,windows,find,FPS,UP
from extract_cycles import choose,export_cycle
from intake import REV,REPO,LICENSE,CREDIT,CROUCH_CLIPS
from source_hierarchy import SourceHierarchy

IDS={"forward":"crouch_forward_mocap","backward":"crouch_back_mocap","left":"crouch_left_mocap","right":"crouch_right_mocap"}
RECORDINGS={"Crouched_FW":["forward"],"Crouched_BW":["backward"],"Crouched_SW":["left","right"]}

def score(rows,start,end,direction):
    chunk=rows[start:end+1]
    if len(chunk)<2:return None
    lateral=sum((row[1] for row in chunk),Vector())
    if lateral.length<.5:return None
    lateral.normalize()
    forward=UP.cross(lateral)
    axis={"forward":forward,"backward":-forward,"left":-lateral,"right":lateral}[direction]
    travel=chunk[-1][0]-chunk[0][0]
    travel.z=0
    velocity=travel*FPS/(end-start)
    speed=velocity.dot(axis)
    cross=(velocity-axis*speed).length
    if not .12<=speed<=1.5 or cross>speed*.35:return None
    slips=[];counts=[]
    for toe in (2,3):
        low=min(row[toe].z for row in chunk)
        contact=[]
        for a,b in zip(chunk,chunk[1:]):
            pa,pb=a[toe]-a[0],b[toe]-b[0]
            if max(a[toe].z,b[toe].z)<=low+.035 and abs(b[toe].z-a[toe].z)*FPS<=.35:
                v=(pb-pa)*FPS+axis*speed
                v.z=0
                contact.append(v.length)
        counts.append(len(contact))
        slips.extend(contact)
    if min(counts)<3:return None
    return {"source_world_slip_mps":statistics.median(slips),"source_contact_samples":counts,"source_axis_speed_mps":speed,"source_cross_speed_mps":cross}

def posture(src,start,end):
    pelvis=find(src.names,{"pelvis","hips","hip"})
    legs=[]
    for side,word in (("l","left"),("r","right")):
        legs.append([find(src.names,aliases) for aliases in (
            {"thigh_"+side,word+"upleg",word+"hip"},
            {"calf_"+side,word+"leg",word+"lowerleg",word+"shin",word+"knee"},
            {"foot_"+side,word+"foot",word+"ankle"})])
    scale=statistics.mean(src.leg_length(leg) for leg in legs)
    bends=[];height=[]
    for i in range(start,end+1,2):
        w=src.world(src.start+i/FPS)
        flex=[];ankles=[]
        for thigh,calf,foot in legs:
            a,b,c=(w[j].translation for j in (thigh,calf,foot))
            flex.append(math.degrees((b-a).angle(c-b)))
            ankles.append(c.z)
        bends.append(statistics.mean(flex))
        height.append((w[pelvis].translation.z-min(ankles))/scale)
    result={"median_knee_flexion_deg":statistics.median(bends),"median_pelvis_to_ankle_leg_ratio":statistics.median(height),"posture_samples":len(bends)}
    result["posture_candidate"]=result["median_knee_flexion_deg"]>=25 and result["median_pelvis_to_ankle_leg_ratio"]<=.95
    return result

def main(folder,out):
    report=json.loads((folder/"mocap_report.json").read_text())
    assert report["approval"] is False and report["revision"]==REV and report["dataset"]==REPO and report["style"]=="crouched"
    assert report["license"]==LICENSE and report["credit"]==CREDIT and {r["id"] for r in report["models"]}==set(CROUCH_CLIPS)
    out.mkdir(parents=True,exist_ok=False)
    candidates=[];review=[]
    for recording in report["models"]:
        key=recording["id"]
        path=folder/"models"/(key+".glb")
        assert hashlib.sha256(path.read_bytes()).hexdigest()==recording["sha256"]
        src=SourceHierarchy(path,recording["clips"][0]["name"])
        rows=sample(src)
        seeds=windows(rows)
        for direction in RECORDINGS[key]:
            ranked=[]
            for seed in seeds:
                evidence=score(rows,seed["start_frame"],seed["end_frame"],direction)
                if evidence:
                    ranked.append((evidence["source_world_slip_mps"]+.35*evidence["source_cross_speed_mps"],seed))
            ranked.sort(key=lambda x:x[0])
            accepted=[];used=[];rejected_posture=0
            original_sections=8
            search_sections=8 if direction=="forward" else 20
            for _,seed in ranked:
                if any(abs(seed["start_frame"]-i)<100 for i in used):continue
                used.append(seed["start_frame"])
                result=choose(src,[seed],direction)
                if result and result["status"]=="cycle_candidate":
                    evidence=score(rows,result["start_frame"],result["end_frame"],direction)
                    if evidence:
                        pose=posture(src,result["start_frame"],result["end_frame"])
                        if pose["posture_candidate"]:
                            accepted.append({**result,**evidence,**pose,"section_rank":len(used)})
                        else:rejected_posture+=1
                if len(used)>=search_sections:break
            row={"id":IDS[direction],"direction":direction,"source_recording":key,"source_sha256":recording["sha256"],"approval":False,"ranked_windows":len(ranked),"sections_reviewed":len(used),"posture_rejections":rejected_posture}
            def rank(x):
                return x["source_world_slip_mps"]+.35*x["source_cross_speed_mps"]+.15*x["score"]
            original=[x for x in accepted if x["section_rank"]<=original_sections]
            # Preserve the original first-eight-section winner for an exact
            # comparison. Extra candidates must come from distinct sections.
            baseline=min(original,key=rank) if original else None
            alternatives=[]
            if direction!="forward":
                for candidate in sorted(accepted,key=rank):
                    if baseline and abs(candidate["start_frame"]-baseline["start_frame"])<75:continue
                    if any(abs(candidate["start_frame"]-x["start_frame"])<75 for x in alternatives):continue
                    alternatives.append(candidate)
                    if len(alternatives)==3:break
            if baseline:
                row.update(baseline)
                row["variant"]="baseline"
                row.update(export_cycle(src,row,out/(row["id"]+".glb")))
                candidates.append(row)
            else:row["status"]="blocked_no_qualified_cycle"
            review.append(row)
            print("V2_CROUCH_CYCLE",json.dumps(row,allow_nan=False),flush=True)
            for i,cycle in enumerate(alternatives,1):
                alt={**row,**cycle,"id":IDS[direction]+f"_alt_{i}","variant":"alternative","approval":False}
                alt.update(export_cycle(src,alt,out/(alt["id"]+".glb")))
                candidates.append(alt)
                print("V2_CROUCH_CYCLE_ALTERNATIVE",json.dumps(alt,allow_nan=False),flush=True)
    assert {r["direction"] for r in review}==set(IDS)
    assert len(candidates)<=13 and len({r["id"] for r in candidates})==len(candidates)
    (out/"cycle_report.json").write_text(json.dumps({"schema":1,"approval":False,"license":LICENSE,"credit":CREDIT,"source_revision":REV,"selection":"crouched_directional_review","clips":candidates,"review":review},indent=2,allow_nan=False)+"\n")
    print("V2_CROUCH_CYCLES PASS reviewed=4 candidates="+str(len(candidates))+" approved=0")

if __name__=="__main__":main(*map(Path,sys.argv[sys.argv.index("--")+1:]))
