"""Remove only provably redundant scale channels from baked candidate GLBs."""
import json
import math
import struct
from motion_source import read_glb, floats, require

def strip_redundant_scale(path):
    doc,blob=read_glb(path.read_bytes())
    removed=0
    for anim in doc.get("animations",[]):
        keep=[]
        for ch in anim["channels"]:
            if ch["target"]["path"]!="scale":
                keep.append(ch)
                continue
            node=doc["nodes"][ch["target"]["node"]]
            require("matrix" not in node,"animated matrix node cannot be verified")
            rest=node.get("scale",[1.0,1.0,1.0])
            sampler=anim["samplers"][ch["sampler"]]
            rows=floats(doc,blob,sampler["output"],3)
            mode=sampler.get("interpolation","LINEAR")
            require(mode in ("LINEAR","STEP","CUBICSPLINE"),"unsupported scale interpolation")
            for i,row in enumerate(rows):
                expected=(0.,0.,0.) if mode=="CUBICSPLINE" and i%3!=1 else rest
                require(all(math.isclose(v,w,abs_tol=1e-5,rel_tol=1e-5) for v,w in zip(row,expected)),
                        "Actual animated scale on "+node.get("name","unnamed")+": "+str((row,expected)))
            removed+=1
        require(bool(keep),"animation has no non-scale channels")
        indices=sorted({ch["sampler"] for ch in keep})
        remap={old:new for new,old in enumerate(indices)}
        anim["samplers"]=[anim["samplers"][i] for i in indices]
        for ch in keep: ch["sampler"]=remap[ch["sampler"]]
        anim["channels"]=keep
    if removed:
        raw=json.dumps(doc,separators=(",",":"),allow_nan=False).encode()
        raw+=b" "*((-len(raw))%4)
        chunks=struct.pack("<I4s",len(raw),b"JSON")+raw
        if blob: chunks+=struct.pack("<I4s",len(blob),b"BIN\x00")+blob
        path.write_bytes(struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks)
    print("V2_REDUNDANT_SCALE",path.name,"removed",removed,flush=True)
    return removed
