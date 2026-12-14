"""Search the pinned genuine backward recording for independent source cycles.
Keep the existing four clips and their reports unchanged.
"""
import hashlib,json,math,statistics,sys
from pathlib import Path
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
sys.path.insert(0,str(HERE.parent/"animations"))
from mathutils import Vector
from analyze import sample,windows,FPS,UP
from extract_cycles import choose,export_cycle,LOCK
from source_hierarchy import SourceHierarchy

def score_window(rows,start,end):
    chunk=rows[start:end+1]
    right=sum((row[1] for row in chunk),Vector()).normalized()
    forward=UP.cross(right)
    axis=-forward
    travel=chunk[-1][0]-chunk[0][0]
    travel.z=0
    speed=travel.dot(axis)*FPS/(end-start)
    cross=abs(travel.dot(right))*FPS/(end-start)
    if not .12<=speed<=2.5 or cross>speed*.25:
        return None
    slips=[]; counts=[]
    for toe in (2,3):
        low=min(row[toe].z for row in chunk)
        contact=[]
        for a,b in zip(chunk,chunk[1:]):
            pa,pb=a[toe]-a[0],b[toe]-b[0]
            if max(a[toe].z,b[toe].z)<=low+.035 and abs(pb.z-pa.z)*FPS<=.35:
                velocity=(pb-pa)*FPS+axis*speed
                velocity.z=0
                contact.append(velocity.length)
        counts.append(len(contact));slips.extend(contact)
    if min(counts)<3:return None
    return {"source_world_slip_mps":statistics.median(slips),"source_contact_samples":counts,"source_expected_speed_mps":speed,"source_cross_speed_mps":cross}

def main(folder,baseline,out):
    report=json.loads((folder/"mocap_report.json").read_text())
    existing=json.loads((baseline/"cycle_report.json").read_text())
    assert report["approval"] is existing["approval"] is False and report["revision"]==existing["source_revision"]
    row=next(r for r in report["models"] if r["id"]=="Neutral_BW")
    source=folder/"models/Neutral_BW.glb"
    assert hashlib.sha256(source.read_bytes()).hexdigest()==row["sha256"]==LOCK["Neutral_BW"]
    src=SourceHierarchy(source,row["clips"][0]["name"])
    rows=sample(src)
    old=next(r for r in existing["clips"] if r["id"]=="walk_back")
    original=score_window(rows,old["start_frame"],old["end_frame"])
    print("V2_BACKWARD_SOURCE_BASELINE",json.dumps(original),flush=True)
    ranked=[]
    for seed in windows(rows):
        a,b=seed["start_frame"],seed["end_frame"]
        if abs(a-old["start_frame"])<90:continue
        score=score_window(rows,a,b)
        if score:ranked.append((score["source_world_slip_mps"]+.35*score["source_cross_speed_mps"],seed))
    ranked.sort(key=lambda v:v[0])
    candidates=[]
    # Search independent recording sections; adjacent windows do not count
    # as alternative performances. Keep original seam and motion gates.
    used=[]
    for _,seed in ranked:
        if any(abs(seed["start_frame"]-s)<100 for s in used):continue
        used.append(seed["start_frame"])
        result=choose(src,[seed],"backward")
        if result and result["status"]=="cycle_candidate":
            score=score_window(rows,result["start_frame"],result["end_frame"])
            if score:
                result.update(score)
                candidates.append(result)
        if len(used)>=20:break
    candidates.sort(key=lambda v:v["source_world_slip_mps"]+.35*v["source_cross_speed_mps"]+.15*v["score"])
    out.mkdir(parents=True,exist_ok=False)
    result=[]
    for i,cycle in enumerate(candidates[:4],1):
        record={**cycle,"id":f"walk_back_alt_{i}","direction":"backward","source_recording":"Neutral_BW","source_sha256":LOCK["Neutral_BW"],"approval":False}
        record.update(export_cycle(src,record,out/(record["id"]+".glb")))
        result.append(record)
        print("V2_BACKWARD_ALTERNATIVE",json.dumps(record,allow_nan=False),flush=True)
    if not result:raise ValueError("No independent qualified backward cycles")
    (out/"cycle_report.json").write_text(json.dumps({"schema":1,"approval":False,"license":report["license"],"credit":report["credit"],"source_revision":report["revision"],"clips":result,"baseline":original,"selection":"source_world_contact_alternatives"},indent=2,allow_nan=False)+"\n")
    print("V2_BACKWARD_ALTERNATIVES PASS candidates="+str(len(result))+" approved=0")

if __name__=="__main__":main(*map(Path,sys.argv[sys.argv.index("--")+1:]))
