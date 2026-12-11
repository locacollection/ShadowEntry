"""Restricted offline rotation-only retarget for matched rest axes and mapped joint hierarchy."""
import argparse,copy,hashlib,json,math,struct
from pathlib import Path
def read_glb(path):
    b=path.read_bytes();magic,v,l=struct.unpack_from("<4sII",b)
    if magic!=b"glTF" or v!=2 or l!=len(b):raise ValueError("bad GLB")
    n,t=struct.unpack_from("<I4s",b,12)
    if t!=b"JSON":raise ValueError("missing JSON")
    d=json.loads(b[20:20+n]);bn,bt=struct.unpack_from("<I4s",b,20+n)
    if bt!=b"BIN\0" or 28+n+bn!=len(b) or len(d["buffers"])!=1 or "uri" in d["buffers"][0]:raise ValueError("requires one embedded buffer")
    return d,bytearray(b[28+n:28+n+bn])
def write_glb(path,d,b):
    d["buffers"][0]["byteLength"]=len(b)
    j=json.dumps(d,separators=(",",":")).encode();j+=b" "*((-len(j))%4);b+=b"\0"*((-len(b))%4)
    path.write_bytes(struct.pack("<4sII",b"glTF",2,28+len(j)+len(b))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(b),b"BIN\0")+b)
def joints(d):
    if len(d.get("skins",[]))!=1:raise ValueError("requires one skin")
    ns=d["nodes"];ids=d["skins"][0]["joints"];names={ns[i]["name"]:i for i in ids}
    if len(names)!=len(ids):raise ValueError("duplicate joint names")
    parents={c:i for i,n in enumerate(ns) for c in n.get("children",[])}
    return names,parents
def basis(n):
    if "matrix" in n:raise ValueError("matrix rest transforms unsupported")
    q=n.get("rotation",[0,0,0,1]);s=n.get("scale",[1,1,1])
    if any(abs(x-1)>1e-5 for x in s):raise ValueError("nonunit joint scale")
    return q
def accessor(d,b,index,kind):
    a=d["accessors"][index]
    if a["componentType"]!=5126 or a["type"]!=kind or "sparse" in a:raise ValueError("unsupported animation accessor")
    v=d["bufferViews"][a["bufferView"]];n=1 if kind=="SCALAR" else 4;step=v.get("byteStride",n*4);offset=v.get("byteOffset",0)+a.get("byteOffset",0)
    values=[struct.unpack_from("<"+"f"*n,b,offset+i*step) for i in range(a["count"])]
    if not values or not all(math.isfinite(x) for row in values for x in row):raise ValueError("invalid samples")
    return values
def append(d,b,values,kind):
    b+=b"\0"*((-len(b))%4);offset=len(b);flat=[x for row in values for x in row];b.extend(struct.pack("<"+"f"*len(flat),*flat))
    d["bufferViews"].append({"buffer":0,"byteOffset":offset,"byteLength":len(b)-offset})
    a={"bufferView":len(d["bufferViews"])-1,"componentType":5126,"count":len(values),"type":kind}
    if kind=="SCALAR":a.update(min=[values[0][0]],max=[values[-1][0]])
    d["accessors"].append(a);return len(d["accessors"])-1
def main():
    p=argparse.ArgumentParser();p.add_argument("source",type=Path);p.add_argument("target",type=Path);p.add_argument("mapping",type=Path);p.add_argument("output",type=Path);a=p.parse_args()
    src,sb=read_glb(a.source);dst,db=read_glb(a.target);sn,sp=joints(src);dn,dp=joints(dst);mapping=json.loads(a.mapping.read_text())
    if set(mapping)!=set(sn) or set(mapping.values())!=set(dn) or len(mapping)!=len(dn):raise ValueError("complete one-to-one joint map required")
    ids={sn[k]:dn[v] for k,v in mapping.items()}
    for i,j in ids.items():
        if ids.get(sp.get(i))!= (dp.get(j) if dp.get(j) in ids.values() else None):raise ValueError("joint hierarchy differs")
        x,y=basis(src["nodes"][i]),basis(dst["nodes"][j])
        if abs(abs(sum(m*n for m,n in zip(x,y)))-1)>1e-5:raise ValueError("rest axes differ; full retarget required")
    clips=[]
    for anim in src.get("animations",[]):
        out={"name":anim["name"],"channels":[],"samplers":[]}
        for c in anim["channels"]:
            t=c["target"];s=anim["samplers"][c["sampler"]]
            if t["path"]!="rotation" or t["node"] not in ids or s.get("interpolation","LINEAR")!="LINEAR":raise ValueError("only mapped linear rotation channels supported")
            times=accessor(src,sb,s["input"],"SCALAR");rot=accessor(src,sb,s["output"],"VEC4")
            if len(times)!=len(rot) or times[0][0]<0 or any(x[0]>=y[0] for x,y in zip(times,times[1:])) or any(abs(sum(v*v for v in q)-1)>1e-4 for q in rot):raise ValueError("invalid animation stream")
            out["samplers"].append({"input":append(dst,db,times,"SCALAR"),"output":append(dst,db,rot,"VEC4"),"interpolation":"LINEAR"})
            out["channels"].append({"sampler":len(out["samplers"])-1,"target":{"node":ids[t["node"]],"path":"rotation"}})
        clips.append(out)
    if not clips:raise ValueError("source has no clips")
    dst["animations"]=clips;a.output.mkdir(parents=True,exist_ok=True);path=a.output/"character-fixture.glb";write_glb(path,dst,db)
    (a.output/"retarget-report.json").write_text(json.dumps({"status":"candidate","approval":False,"method":"mapped rotation channels, matched hierarchy and rest axes","source_sha256":hashlib.sha256(a.source.read_bytes()).hexdigest(),"target_sha256":hashlib.sha256(a.target.read_bytes()).hexdigest(),"output_sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"joint_map":mapping,"clips":[{"name":c["name"],"channels":len(c["channels"])} for c in clips]},indent=2))
if __name__=="__main__":main()
