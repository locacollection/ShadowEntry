"""Extract measured, root-normalized source cycles; do not fabricate loop closure."""
import hashlib,json,math,struct,sys
from pathlib import Path
# Blender's --python entry point does not add the script directory to sys.path.
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
sys.path.insert(0,str(HERE.parent/"animations"))
from mathutils import Matrix,Quaternion,Vector
from analyze import find,FPS,UP
from source_hierarchy import SourceHierarchy,AXIS
from motion_source import inspect

LOCK={
 "Neutral_FW":"d81126f5b46b2e66b579aa3dd624bb5e4e3da579925b16403d380cd3b8129721",
 "Neutral_BW":"2fe5e4e49f152473bba23625bc2b189b70a70870bdf049fe05a7e14525879db6",
 "Neutral_SW":"cec223529e20d6a27624d3e09309e94a78ba3136d675c1f7fe9437ec0278a7d0"}
DIRECTIONS={"forward":"walk_forward_mocap","backward":"walk_back","left":"walk_left","right":"walk_right"}
MIN_FRAMES=24
MAX_FRAMES=64
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def flat(v): return Vector((v.x,v.y,0))
def lateral(w,l,r): return flat(w[r].translation-w[l].translation).normalized()
def angle(a,b): return math.atan2(a.cross(b).z,a.dot(b))
def qdistance(a,b): return 2*math.acos(min(1.0,abs(a.normalized().dot(b.normalized()))))

def choose(src,candidates,direction):
    root=find(src.names,{"root"})
    left=find(src.names,{"thigh_l","leftupleg","lefthip"})
    right=find(src.names,{"thigh_r","rightupleg","righthip"})
    toes=[find(src.names,a) for a in ({"ball_l","lefttoe","lefttoebase"},{"ball_r","righttoe","righttoebase"})]
    animated=sorted({i for i,kind in src.channels if kind=="rotation" and i!=root})
    if len(animated)<10: raise ValueError("Insufficient rotation channels")
    frame_limit=int((src.end-src.start)*FPS)
    cache={}
    def frame(i):
        if i not in cache:
            w=src.world(src.start+i/FPS)
            p=w[root].translation
            heading=lateral(w,left,right)
            if heading.length<.9: raise ValueError("Degenerate heading")
            cache[i]=(w,p,heading,[w[j].translation-p for j in toes],[w[j].to_quaternion() for j in animated])
        return cache[i]
    best=None
    for seed in candidates:
        for start in range(max(0,seed["start_frame"]-12),min(frame_limit-MIN_FRAMES,seed["start_frame"]+12)+1):
            a=frame(start)
            for end in range(max(start+MIN_FRAMES,seed["end_frame"]-18),min(frame_limit-1,start+MAX_FRAMES,seed["end_frame"]+18)+1):
                b=frame(end)
                heading=abs(angle(a[2],b[2]))
                if heading>math.radians(18): continue
                dt=(end-start)/FPS
                d=flat(b[1]-a[1])/dt
                side=d.dot(a[2]); front=d.dot(UP.cross(a[2]))
                major={"forward":front,"backward":-front,"left":-side,"right":side}[direction]
                minor=abs(side if direction in ("forward","backward") else front)
                if not .12<=major<=2.5 or minor>major*.45: continue
                foot=max((x-y).length for x,y in zip(a[3],b[3]))
                rotations=[qdistance(x,y) for x,y in zip(a[4],b[4])]
                mean=sum(rotations)/len(rotations);peak=max(rotations)
                va=[(y-x)*FPS for x,y in zip(a[3],frame(start+1)[3])]
                vb=[(y-x)*FPS for x,y in zip(frame(end-1)[3],b[3])]
                velocity=max((x-y).length for x,y in zip(va,vb))
                # Prefer same-foot phase, comparable velocity, and little heading drift.
                score=foot*3+mean+peak*.15+velocity*.12+heading*.5
                row={"start_frame":start,"end_frame":end,"duration_s":dt,"major_speed_mps":major,
                     "cross_axis_speed_mps":minor,"toe_seam_m":foot,"mean_rotation_seam_rad":mean,
                     "max_rotation_seam_rad":peak,"toe_velocity_seam_mps":velocity,
                     "heading_seam_deg":math.degrees(heading),"score":score}
                seam_ok=foot<=.10 and mean<=.24 and peak<=.85 and velocity<=1.2
                if best is not None and best["status"]=="cycle_candidate" and (not seam_ok or score>=best["score"]):
                    continue
                if best is not None and best["status"]!="cycle_candidate" and not seam_ok and score>=best["score"]:
                    continue
                seq=[frame(i) for i in range(start,end+1)]
                travel=sum(flat(y[1]-x[1]).length for x,y in zip(seq,seq[1:]))
                coherence=flat(b[1]-a[1]).length/max(.001,travel)
                yaw_excursion=max(abs(angle(a[2],x[2])) for x in seq)
                contacts=[]; lifts=[]
                for toe in toes:
                    points=[x[0][toe].translation for x in seq]
                    low=min(p.z for p in points)
                    contacts.append(sum(max(x.z,y.z)<=low+.04 and (y-x).length*FPS<=.35 for x,y in zip(points,points[1:])))
                    lifts.append(max(p.z for p in points)-low)
                motion_ok=coherence>=.8 and yaw_excursion<=math.radians(25) and min(contacts)>=3 and min(lifts)>=.025
                row.update(direction_coherence=coherence,heading_excursion_deg=math.degrees(yaw_excursion),toe_contact_samples=contacts,toe_lift_m=lifts)
                row["status"]="cycle_candidate" if seam_ok and motion_ok else ("blocked_seam" if not seam_ok else "blocked_motion")
                if best is None or (row["status"]=="cycle_candidate" and best["status"]!="cycle_candidate") or ((row["status"]=="cycle_candidate")== (best["status"]=="cycle_candidate") and score<best["score"]):
                    best=row
    # No snapping the last pose to the first or hiding a poor seam.
    return best

def export_cycle(src,row,path):
    root=find(src.names,{"root"})
    left=find(src.names,{"thigh_l","leftupleg","lefthip"})
    right=find(src.names,{"thigh_r","rightupleg","righthip"})
    poses=[src.world(src.start+i/FPS) for i in range(row["start_frame"],row["end_frame"]+1)]
    mean=sum((lateral(w,left,right) for w in poses),Vector())
    if mean.length<.5: raise ValueError("Unstable average heading")
    rotation=Quaternion(UP,angle(mean.normalized(),lateral(src.rest_world,left,right)))
    rot=rotation.to_matrix().to_4x4()
    origin=flat(src.rest_world[root].translation)
    local_frames=[]
    root_travel=[]
    for w in poses:
        offset=origin-flat(rotation@w[root].translation)
        transform=Matrix.Translation(offset)@rot
        normalized={i:transform@m for i,m in w.items()}
        root_travel.append((flat(normalized[root].translation)-origin).length)
        local_frames.append([(normalized[src.parents[i]].inverted()@normalized[i] if i in src.parents else AXIS.inverted()@normalized[i]).decompose() for i in range(len(src.names))])
    nodes=[]
    for i,n in enumerate(src.nodes):
        t,q,s=src.rest[i]
        entry={"name":src.names[i],"translation":list(t),"rotation":[q.x,q.y,q.z,q.w],"scale":list(s)}
        if n.get("children"): entry["children"]=n["children"]
        nodes.append(entry)
    blob=bytearray();views=[];accessors=[]
    def acc(rows,width):
        offset=len(blob)
        for vals in rows: blob.extend(struct.pack("<"+"f"*width,*vals))
        views.append({"buffer":0,"byteOffset":offset,"byteLength":len(blob)-offset})
        a={"bufferView":len(views)-1,"componentType":5126,"count":len(rows),"type":{1:"SCALAR",3:"VEC3",4:"VEC4"}[width]}
        if width==1: a.update(min=[rows[0][0]],max=[rows[-1][0]])
        accessors.append(a);return len(accessors)-1
    times=acc([(i/FPS,) for i in range(len(poses))],1)
    channels=[];samplers=[]
    for i in range(len(nodes)):
        for kind,j,width in (("translation",0,3),("rotation",1,4),("scale",2,3)):
            values=[]
            previous=None
            for frame in local_frames:
                value=frame[i][j]
                if kind=="rotation":
                    value=value.normalized()
                    if previous is not None and value.dot(previous)<0: value.negate()
                    previous=value.copy()
                    values.append((value.x,value.y,value.z,value.w))
                else: values.append(tuple(value))
            # Keep only meaningful keys but retain the first pose even for a
            # constant track differing from rest. No mesh or skin is exported.
            rest=src.rest[i][j]
            if kind=="rotation": unchanged=all(qdistance(Quaternion((v[3],*v[:3])),rest)<1e-6 for v in values)
            else: unchanged=all((Vector(v)-rest).length<1e-6 for v in values)
            if unchanged: continue
            out=acc(values,width)
            channels.append({"sampler":len(samplers),"target":{"node":i,"path":kind}})
            samplers.append({"input":times,"output":out,"interpolation":"LINEAR"})
    doc={"asset":{"version":"2.0","generator":"Shadow Entry candidate cycle extractor"},"scene":0,"scenes":[{"nodes":[i for i in range(len(nodes)) if i not in src.parents]}],"nodes":nodes,"buffers":[{"byteLength":len(blob)}],"bufferViews":views,"accessors":accessors,"animations":[{"name":row["id"],"channels":channels,"samplers":samplers}]}
    data=json.dumps(doc,separators=(",",":"),allow_nan=False).encode()
    data+=b" "*((-len(data))%4)
    body=struct.pack("<I4s",len(data),b"JSON")+data+struct.pack("<I4s",len(blob),b"BIN\x00")+blob
    path.write_bytes(struct.pack("<4sII",b"glTF",2,len(body)+12)+body)
    evidence=inspect(path.read_bytes())
    if len(evidence["clips"])!=1 or evidence["clips"][0]["moving_nodes"]<10: raise ValueError("Extracted motion lost skeletal variation")
    # Re-sample the actual exported GLB rather than trusting only construction.
    extracted=SourceHierarchy(path,row["id"])
    drift=max((flat(extracted.world(extracted.start+i/FPS)[root].translation)-origin).length for i in range(len(poses)))
    if drift>.002 or max(root_travel)>.002: raise ValueError("Horizontal root drift")
    return {"sha256":sha(path),"frames":len(poses),"root_drift_m":drift,"moving_nodes":evidence["clips"][0]["moving_nodes"]}

def main(folder,out):
    report=json.loads((folder/"mocap_report.json").read_text())
    windows=json.loads((folder/"directional_windows.json").read_text())
    assert report["approval"] is False and windows["approval"] is False and report["revision"]==windows["source_revision"]
    out.mkdir(parents=True,exist_ok=False)
    rows=[]
    for recording in report["models"]:
        key=recording["id"];path=folder/"models"/(key+".glb")
        assert sha(path)==LOCK[key]==recording["sha256"]
        src=SourceHierarchy(path,recording["clips"][0]["name"])
        for direction in windows["recordings"][key]["directions"]:
            seeds=[w for w in windows["recordings"][key]["candidates"] if w["direction"]==direction]
            result=choose(src,seeds,direction)
            row={"id":DIRECTIONS[direction],"direction":direction,"source_recording":key,"source_sha256":LOCK[key],"approval":False}
            if result is None: row["status"]="blocked_no_window"
            else:
                row.update(result)
                if row["status"]=="cycle_candidate":
                    row.update(export_cycle(src,row,out/(row["id"]+".glb")))
            rows.append(row)
            print("V2_MOCAP_CYCLE",json.dumps(row,allow_nan=False),flush=True)
    assert {r["direction"] for r in rows}==set(DIRECTIONS)
    (out/"cycle_report.json").write_text(json.dumps({"schema":1,"approval":False,"license":report["license"],"credit":report["credit"],"source_revision":report["revision"],"clips":rows},indent=2,allow_nan=False)+"\n")
    print("V2_MOCAP_CYCLES PASS reviewed=4 candidates="+str(sum(r["status"]=="cycle_candidate" for r in rows))+" approved=0")
if __name__=="__main__": main(*map(Path,sys.argv[sys.argv.index("--")+1:]))
