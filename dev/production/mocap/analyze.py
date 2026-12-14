"""Analyze authentic root trajectory and hip-relative directions in Blender.
Report candidate windows, not final cycles or gameplay approvals.
"""
import hashlib,json,math,statistics,sys
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"animations"))
from source_hierarchy import SourceHierarchy

FPS=30
WINDOW=40
STRIDE=10
UP=Vector((0,0,1))

def find(names,aliases):
    matched=[i for i,n in enumerate(names) if n.casefold() in aliases]
    if len(matched)!=1:
        raise ValueError("Missing/ambiguous bone "+str(aliases)+"; "+str(names))
    return matched[0]

def sample(src):
    root=find(src.names,{"root"})
    left=find(src.names,{"thigh_l","leftupleg","lefthip"})
    right=find(src.names,{"thigh_r","rightupleg","righthip"})
    lf=find(src.names,{"ball_l","lefttoe","lefttoebase"})
    rf=find(src.names,{"ball_r","righttoe","righttoebase"})
    rows=[]
    count=int((src.end-src.start)*FPS)+1
    if count<WINDOW or count>18000: raise ValueError("Unexpected recording duration")
    for i in range(count):
        w=src.world(src.start+i/FPS)
        p=w[root].translation.copy()
        lateral=w[right].translation-w[left].translation
        lateral.z=0
        if lateral.length<.02: raise ValueError("Degenerate hips")
        lateral.normalize()
        rows.append((p,lateral, w[lf].translation.copy(),w[rf].translation.copy()))
    return rows

def windows(rows):
    result=[]
    for start in range(0,len(rows)-WINDOW,STRIDE):
        chunk=rows[start:start+WINDOW+1]
        side=[];forward=[];speeds=[];turn=[];planted=0
        for a,b in zip(chunk,chunk[1:]):
            delta=(b[0]-a[0])*FPS;delta.z=0
            lateral=a[1];front=UP.cross(lateral)
            side.append(delta.dot(lateral));forward.append(delta.dot(front))
            speeds.append(delta.length)
            turn.append(math.degrees(a[1].angle(b[1])))
            if any(max(x.z,y.z)<.12 and (y-x).length*FPS<.35 for x,y in zip(a[2:],b[2:])):
                planted+=1
        speed=statistics.median(speeds)
        sx=statistics.mean(side);fz=statistics.mean(forward)
        if not .12<=speed<=2.5 or sum(turn)>80 or planted<3: continue
        consistency=math.hypot(sx,fz)/max(.001,statistics.mean(speeds))
        if consistency<.75: continue
        result.append({"start_frame":start,"end_frame":start+WINDOW,"sample_fps":FPS,"speed_mps":speed,"lateral_mps":sx,"raw_forward_mps":fz,"direction_consistency":consistency,"hip_turn_deg":sum(turn),"contact_frames":planted})
    return result

def main(folder):
    report=json.loads((folder/"mocap_report.json").read_text())
    assert report["approval"] is False
    windows_by={}
    for row in report["models"]:
        path=folder/"models"/(row["id"]+".glb")
        assert hashlib.sha256(path.read_bytes()).hexdigest()==row["sha256"]
        src=SourceHierarchy(path,row["clips"][0]["name"])
        windows_by[row["id"]]=windows(sample(src))
    fw=[w for w in windows_by["Neutral_FW"] if abs(w["raw_forward_mps"])>2*abs(w["lateral_mps"])]
    if not fw: raise ValueError("No stable forward reference window")
    sign=1 if statistics.median(w["raw_forward_mps"] for w in fw)>0 else -1
    results={}
    for clip,rows in windows_by.items():
        accepted=[]
        for w in rows:
            f=sign*w["raw_forward_mps"];s=w["lateral_mps"]
            if clip=="Neutral_FW" and f>2*abs(s): direction="forward"
            elif clip=="Neutral_BW" and -f>2*abs(s): direction="backward"
            elif clip=="Neutral_SW" and abs(s)>2*abs(f): direction="right" if s>0 else "left"
            else: continue
            accepted.append({**w,"direction":direction,"forward_mps":f})
        accepted.sort(key=lambda w:(w["direction_consistency"],w["contact_frames"]),reverse=True)
        # Keep representative windows for each measured direction, without mirroring.
        directions=sorted({w["direction"] for w in accepted})
        results[clip]={"windows":len(rows),"directions":directions,"candidates":[w for d in directions for w in [x for x in accepted if x["direction"]==d][:5]]}
        print("V2_MOCAP_WINDOWS",clip,json.dumps(results[clip],allow_nan=False),flush=True)
    if not results["Neutral_BW"]["directions"] or not results["Neutral_SW"]["directions"]:
        raise ValueError("No qualified backward or sidestep evidence")
    (folder/"directional_windows.json").write_text(json.dumps({"schema":1,"approval":False,"source_revision":report["revision"],"sample_fps":FPS,"recordings":results},indent=2,allow_nan=False)+"\n")
    print("V2_MOCAP_WINDOWS PASS approved=0")
if __name__=="__main__": main(Path(sys.argv[sys.argv.index("--")+1]))
