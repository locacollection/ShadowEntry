"""Acquire and audit immutable CC0 human source data without executing upstream code."""
import argparse,hashlib,json,math,re
from pathlib import Path
import urllib.request

HERE=Path(__file__).resolve().parent
def read(p): return json.loads(Path(p).read_text())
def digest(data): return hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()

def acquire(out):
    source=read(HERE/"source.json")
    out.mkdir(parents=True,exist_ok=False)
    for name,entry in source["files"].items():
        url="https://raw.githubusercontent.com/"+source["repo"]+"/"+source["commit"]+"/"+entry["path"]
        with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":"ShadowEntryV2-CharacterReview"}),timeout=45) as response:
            data=response.read(16*1024*1024+1)
        if len(data)>16*1024*1024 or digest(data)!=entry["blob"]:
            raise ValueError("Upstream blob mismatch: "+name)
        (out/name).write_bytes(data)
    print("HUMAN_SOURCE VERIFIED",source["commit"])

def parse_obj(path):
    vertices=[]; uv=[]; faces=[]; group=""
    for line in path.read_text().splitlines():
        parts=line.split()
        if not parts: continue
        if parts[0]=="v":
            x,y,z=map(float,parts[1:4])
            vertices.append((x*.1,-z*.1,y*.1))
        elif parts[0]=="vt":
            uv.append(tuple(map(float,parts[1:3])))
        elif parts[0]=="g":
            group=parts[1]
        elif parts[0]=="f" and group=="body":
            face=[]
            for item in parts[1:]:
                v,t,*_=item.split("/")
                a,b=int(v)-1,int(t)-1
                if not 0<=a<len(vertices) or not 0<=b<len(uv): raise ValueError("OBJ index")
                face.append((a,b))
            if len(face)<3: raise ValueError("Invalid body face")
            faces.append(face)
    used=sorted({v for face in faces for v,_ in face})
    if not used or not all(math.isfinite(x) for v in vertices for x in v):
        raise ValueError("Invalid body geometry")
    return vertices,uv,faces,used

def audit(source):
    lock=read(HERE/"source.json")
    for name,entry in lock["files"].items():
        if digest((source/name).read_bytes())!=entry["blob"]: raise ValueError("Modified pinned source "+name)
    contract=read(HERE/"rig_contract.json")
    vertices,uv,faces,used=parse_obj(source/"base.obj")
    rig=read(source/"rig.json")
    weights=read(source/"weights.json")
    if weights["license"]!="CC0" or not set(contract["required_bones"])<=set(rig) or len(rig)>contract["limits"]["bones"]:
        raise ValueError("Rig identity or licence")
    if [k for k,b in rig.items() if not b["parent"]]!=[contract["root"]]:
        raise ValueError("Unexpected hierarchy roots")
    for name,bone in rig.items():
        seen={name}; parent=bone["parent"]
        while parent:
            if parent not in rig or parent in seen: raise ValueError("Broken or cyclic hierarchy")
            seen.add(parent); parent=rig[parent]["parent"]
        head=bone["head"]["default_position"]; tail=bone["tail"]["default_position"]
        if not all(len(v)==3 and all(math.isfinite(x) for x in v) for v in (head,tail)) or math.dist(head,tail)<.001:
            raise ValueError("Invalid bone rest pose")
    per={i:[] for i in used}
    for bone,items in weights["weights"].items():
        if bone not in rig:
            if any(i in per and w>0 for i,w in items): raise ValueError("Unknown weighted body bone")
            continue
        for i,w in items:
            if not 0<=i<len(vertices) or not math.isfinite(w) or not 0<=w<=1: raise ValueError("Invalid skin weight")
            if i in per and w>0: per[i].append((bone,w))
    dropped=0.0; normalized={}
    for i,entries in per.items():
        total=sum(w for _,w in entries)
        if abs(total-1)>.001: raise ValueError("Unnormalized body vertex "+str(i))
        entries.sort(key=lambda e:e[1],reverse=True)
        kept=entries[:contract["limits"]["influences"]]
        dropped=max(dropped,sum(w for _,w in entries[len(kept):]))
        s=sum(w for _,w in kept)
        normalized[i]=[(n,w/s) for n,w in kept]
    if dropped>contract["limits"]["max_dropped_weight"]: raise ValueError("Excess skin weight loss")
    height=max(vertices[i][2] for i in used)-min(vertices[i][2] for i in used)
    triangles=sum(len(f)-2 for f in faces)
    if not contract["height_m"][0]<=height<=contract["height_m"][1] or triangles>contract["limits"]["triangles"]:
        raise ValueError("Anatomical height or triangle budget")
    report={"status":"technical_candidate","approval":False,"rig":contract["id"],"source_commit":lock["commit"],"bones":len(rig),"body_vertices":len(used),"triangles":triangles,"height_m":height,"max_dropped_weight":dropped,"influences":contract["limits"]["influences"]}
    print("HUMAN_RIG_AUDIT",json.dumps(report,sort_keys=True))
    return vertices,uv,faces,used,rig,normalized,report

if __name__=="__main__":
    p=argparse.ArgumentParser(); p.add_argument("source",type=Path); a=p.parse_args()
    acquire(a.source); audit(a.source)
