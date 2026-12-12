"""Normalize the pinned soldier GLB's centimetre armature to metre space.
Preserves glTF world skin matrices and animation keys; no mesh rescaling.
"""
import copy
import json
import math
import struct

I = [1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]

def mul(a,b):
    return [sum(a[i%4+4*k]*b[k+4*(i//4)] for k in range(4)) for i in range(16)]

def qmul(a,b):
    x,y,z,w=a; X,Y,Z,W=b
    return [w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z]

def matrix(n):
    if "matrix" in n:
        return n["matrix"]
    x,y,z,w=n.get("rotation",[0,0,0,1])
    s=n.get("scale",[1,1,1]); t=n.get("translation",[0,0,0])
    return [(1-2*y*y-2*z*z)*s[0],(2*x*y+2*z*w)*s[0],(2*x*z-2*y*w)*s[0],0,
            (2*x*y-2*z*w)*s[1],(1-2*x*x-2*z*z)*s[1],(2*y*z+2*x*w)*s[1],0,
            (2*x*z+2*y*w)*s[2],(2*y*z-2*x*w)*s[2],(1-2*x*x-2*y*y)*s[2],0,*t,1]

def rotate(q,v):
    m=matrix({"rotation":q})
    return [sum(m[d+4*k]*v[k] for k in range(3)) for d in range(3)]

def globals_for(g, overrides=None):
    result={}
    def visit(i,parent):
        node=dict(g["nodes"][i])
        node.update((overrides or {}).get(i,{}))
        result[i]=mul(parent,matrix(node))
        for child in node.get("children",[]): visit(child,result[i])
    for i in g["scenes"][g.get("scene",0)]["nodes"]: visit(i,I)
    return result

def slots(g,index):
    a=g["accessors"][index]; b=g["bufferViews"][a["bufferView"]]
    if a["componentType"]!=5126 or a.get("sparse") or b.get("buffer",0)!=0:
        raise ValueError("Unsupported float accessor")
    n={"VEC3":3,"VEC4":4,"MAT4":16}[a["type"]]
    start=b.get("byteOffset",0)+a.get("byteOffset",0)
    stride=b.get("byteStride",4*n)
    return n,[start+k*stride for k in range(a["count"])]

def read(g,blob,index,k):
    n,offsets=slots(g,index)
    return list(struct.unpack_from("<"+"f"*n,blob,offsets[k]))

def normalize(data):
    magic,version,size,jlen,jtype=struct.unpack_from("<4sIIII",data)
    if (magic,version,size,jtype)!=(b"glTF",2,len(data),0x4e4f534a):
        raise ValueError("Invalid GLB")
    g=json.loads(data[20:20+jlen])
    blen,btype=struct.unpack_from("<II",data,20+jlen)
    if btype!=0x004e4942 or 28+jlen+blen!=len(data):
        raise ValueError("Unexpected GLB chunks")
    raw=data[28+jlen:]
    out=bytearray(raw)
    old=copy.deepcopy(g)
    nodes=g["nodes"]
    if len(g["skins"])!=1: raise ValueError("Expected one pinned skin")
    skin=g["skins"][0]; joints=set(skin["joints"])
    arm=next(i for i,n in enumerate(nodes) if n.get("name")=="BamenMilitarySoldierRig")
    hip=skin["joints"][0]
    mesh=next(i for i,n in enumerate(nodes) if n.get("skin")==0)
    if set(nodes[arm]["children"])!={hip,mesh} or nodes[hip]["name"]!="mixamorig:Hips":
        raise ValueError("Unexpected armature hierarchy")
    f=nodes[arm]["scale"][0]; q=nodes[arm]["rotation"]
    if not math.isclose(f,0.01,abs_tol=1e-7) or any(abs(s-f)>1e-7 for s in nodes[arm]["scale"]):
        raise ValueError("Unexpected armature units")
    if nodes[arm].get("translation",[0,0,0])!=[0,0,0] or "matrix" in nodes[arm]:
        raise ValueError("Unexpected armature transform")
    descendants=set()
    def collect(i):
        descendants.add(i)
        for c in nodes[i].get("children",[]): collect(c)
    collect(hip)
    if not joints<=descendants or any("matrix" in nodes[i] for i in descendants):
        raise ValueError("Unexpected joint hierarchy")
    # Root armature becomes identity. Its rotation moves into the hip;
    # all descendant translations change to metres. Nonjoint sockets
    # retain their original world scale.
    nodes[arm].pop("scale"); nodes[arm].pop("rotation")
    for i in descendants:
        n=nodes[i]
        t=[f*x for x in n.get("translation",[0,0,0])]
        n["translation"]=rotate(q,t) if i==hip else t
        if i==hip: n["rotation"]=qmul(q,n.get("rotation",[0,0,0,1]))
        if i not in joints: n["scale"]=[f*x for x in n.get("scale",[1,1,1])]
    # glTF world-space skinned output is jointWorld * inverseBind * vertex;
    # mesh node transform cancels. An identity mesh avoids importer ambiguity.
    for key in ("matrix","translation","rotation","scale"): nodes[mesh].pop(key,None)
    rules={}
    for a in g["animations"]:
        for c in a["channels"]:
            i=c["target"]["node"]; path=c["target"]["path"]
            if i not in descendants: raise ValueError("Unexpected animation target")
            sampler=a["samplers"][c["sampler"]]
            if sampler.get("interpolation","LINEAR") not in ("LINEAR","STEP"):
                raise ValueError("Unexpected interpolation")
            rule=("hip_t" if i==hip else "t") if path=="translation" else ("hip_q" if i==hip else "none") if path=="rotation" else ("t" if i not in joints else "none") if path=="scale" else "none"
            idx=sampler["output"]
            if idx in rules and rules[idx]!=rule: raise ValueError("Shared accessor has incompatible transforms")
            rules[idx]=rule
    rules[skin["inverseBindMatrices"]]="ibm"
    written=set()
    for idx,rule in rules.items():
        if rule=="none": continue
        n,offsets=slots(g,idx)
        low=[math.inf]*n; high=[-math.inf]*n
        for offset in offsets:
            if any(o in written for o in range(offset,offset+n*4,4)):
                raise ValueError("Overlapping rewritten accessors")
            written.update(range(offset,offset+n*4,4))
            v=list(struct.unpack_from("<"+"f"*n,raw,offset))
            if rule=="t": v=[f*x for x in v]
            elif rule=="hip_t": v=rotate(q,[f*x for x in v])
            elif rule=="hip_q": v=qmul(q,v)
            elif rule=="ibm": v=[x*f if k%4!=3 else x for k,x in enumerate(v)]
            struct.pack_into("<"+"f"*n,out,offset,*v)
            actual=struct.unpack_from("<"+"f"*n,out,offset)
            low=[min(a,b) for a,b in zip(low,actual)]
            high=[max(a,b) for a,b in zip(high,actual)]
        a=g["accessors"][idx]
        if "min" in a: a["min"]=low
        if "max" in a: a["max"]=high
    # Compare every joint skin matrix in rest and three key-index
    # samples from each clip. Key-index samples are not time playback tests.
    idx=skin["inverseBindMatrices"]
    old_b=[read(old,raw,idx,k) for k in range(len(skin["joints"]))]
    new_b=[read(g,out,idx,k) for k in range(len(skin["joints"]))]
    def compare(a,b):
        error=0.0
        for k,i in enumerate(skin["joints"]):
            error=max(error,max(abs(x-y) for x,y in zip(mul(a[i],old_b[k]),mul(b[i],new_b[k]))))
        return error
    err=compare(globals_for(old),globals_for(g))
    for a in g["animations"]:
        for fraction in (0,0.5,1):
            before={}; after={}
            for c in a["channels"]:
                i=c["target"]["node"]; path=c["target"]["path"]
                idx=a["samplers"][c["sampler"]]["output"]
                k=round((g["accessors"][idx]["count"]-1)*fraction)
                before.setdefault(i,{})[path]=read(old,raw,idx,k)
                after.setdefault(i,{})[path]=read(g,out,idx,k)
            err=max(err,compare(globals_for(old,before),globals_for(g,after)))
    if not math.isfinite(err) or err>0.005:
        raise ValueError(f"Skin matrix equivalence failed: {err}")
    g.setdefault("extras",{})["shadow_entry_meter_rig"]={"factor":f,"max_matrix_error":err,"samples":1+3*len(g["animations"])}
    encoded=json.dumps(g,separators=(",",":"),ensure_ascii=True).encode()
    encoded+=b" "*((-len(encoded))%4)
    result=struct.pack("<4sIIII",b"glTF",2,28+len(encoded)+len(out),len(encoded),0x4e4f534a)+encoded+struct.pack("<II",len(out),0x004e4942)+out
    print(f"Meter rig: {len(joints)} joints, {len(g['animations'])} clips, max skin matrix error {err:.8g}")
    return result
