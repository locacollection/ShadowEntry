#!/usr/bin/env python3
"""Quarantine and inspect licensed animation data, never approve gameplay clips."""
import argparse
import hashlib
import json
import math
from pathlib import Path, PurePosixPath
import re
import struct
import urllib.request
import zipfile

REVISION="6a6edb571a1be3441d777298aa0e6eb078228d94"
URL=f"https://huggingface.co/datasets/Kinemiq/free-game-animations/resolve/{REVISION}/KinemIQ_Free_Animations_CC0_GLB.zip"
DIGEST="64ca5ab4a92c9da079c5e88ca509391b0a58a24ccf2a1307b16e2f0fc6b23ffc"
MAX_ARCHIVE=8*1024*1024
MAX_EXPANDED=96*1024*1024

def require(ok, reason):
    if not ok: raise ValueError(reason)

def read_glb(data):
    require(len(data)>=20 and len(data)<=MAX_EXPANDED,"GLB bounds")
    magic,version,length=struct.unpack_from("<4sII",data)
    require(magic==b"glTF" and version==2 and length==len(data),"GLB header")
    cursor=12; chunks={}
    while cursor<len(data):
        require(cursor+8<=len(data),"chunk header")
        size,kind=struct.unpack_from("<I4s",data,cursor);cursor+=8
        require(size%4==0 and cursor+size<=len(data) and kind not in chunks,"chunk bounds")
        chunks[kind]=data[cursor:cursor+size];cursor+=size
    doc=json.loads(chunks[b"JSON"],parse_constant=lambda x: (_ for _ in ()).throw(ValueError(x)))
    return doc,chunks.get(b"BIN\x00",b"")

def floats(doc,blob,index,width):
    a=doc["accessors"][index]
    require(a["componentType"]==5126 and a["type"]=={1:"SCALAR",3:"VEC3",4:"VEC4"}[width],"animation accessor type")
    require("sparse" not in a and a.get("normalized",False)==False,"unsupported sparse animation")
    view=doc["bufferViews"][a["bufferView"]]
    require(view["buffer"]==0,"external animation buffer")
    stride=view.get("byteStride",4*width); offset=a.get("byteOffset",0)
    start=view.get("byteOffset",0)+offset;count=a["count"]
    require(0<count<=100000 and stride>=4*width and offset>=0 and start>=0,"animation accessor bounds")
    end=start+(count-1)*stride+4*width
    require(end<=len(blob) and end<=view.get("byteOffset",0)+view["byteLength"],"animation buffer overflow")
    rows=list(struct.iter_unpack("<"+"f"*width,blob[start:end])) if stride==4*width else [struct.unpack_from("<"+"f"*width,blob,start+i*stride) for i in range(count)]
    require(all(math.isfinite(v) for row in rows for v in row),"nonfinite motion")
    return rows

def inspect(data, *, inventory_static=False):
    doc,blob=read_glb(data)
    require(all("uri" not in b for b in doc.get("buffers",[])),"external buffer")
    require(all("uri" not in b for b in doc.get("images",[])),"external image")
    nodes=doc.get("nodes",[])
    joints={i for skin in doc.get("skins",[]) for i in skin["joints"]}
    clips=[]; rejected=[]
    for anim in doc.get("animations",[]):
        times=[]; moving=set(); rotation_count=0; names=set()
        for channel in anim["channels"]:
            target=channel["target"]; node=target["node"]; path=target["path"]
            require(0<=node<len(nodes),"invalid target")
            require((node,path) not in names,"duplicate channel");names.add((node,path))
            if path not in ("rotation","translation","scale"): continue
            sampler=anim["samplers"][channel["sampler"]]
            ts=[x[0] for x in floats(doc,blob,sampler["input"],1)]
            require(ts[0]>=0 and all(b>a for a,b in zip(ts,ts[1:])),"nonmonotonic keys")
            mode=sampler.get("interpolation","LINEAR")
            require(mode in ("LINEAR","STEP","CUBICSPLINE"),"interpolation")
            rows=floats(doc,blob,sampler["output"],4 if path=="rotation" else 3)
            require(len(rows)==len(ts)*(3 if mode=="CUBICSPLINE" else 1),"key count mismatch")
            if mode=="CUBICSPLINE": rows=rows[1::3]
            times.extend((ts[0],ts[-1]))
            if path=="rotation":
                require(all(abs(sum(v*v for v in q)-1)<.03 for q in rows),"nonunit rotation")
                rotation_count+=1
                if any(abs(sum(x*y for x,y in zip(rows[0],q)))<.9999 for q in rows[1:]): moving.add(node)
        duration=max(times)-min(times) if times else 0.0
        if not (duration>0 and rotation_count>0 and moving):
            require(inventory_static,"no changing skeletal rotation")
            rejected.append({"name":anim.get("name","unnamed"),"duration_s":duration,
                             "rotation_channels":rotation_count,"moving_nodes":len(moving),
                             "reason":"no_changing_skeletal_rotation"})
            continue
        clips.append({"name":anim.get("name","unnamed"),"duration_s":max(times)-min(times),"rotation_channels":rotation_count,"moving_nodes":len(moving),"targets":sorted({nodes[i].get("name",str(i)) for i,p in names})})
    result={"nodes":len(nodes),"skin_joints":len(joints),"clips":clips}
    if inventory_static:
        result["rejected_clips"]=rejected
    return result

def intake(archive,out):
    require(archive.stat().st_size<=MAX_ARCHIVE,"archive size")
    require(hashlib.sha256(archive.read_bytes()).hexdigest()==DIGEST,"publisher archive digest mismatch")
    out.mkdir(parents=True,exist_ok=False);models=out/"models";models.mkdir()
    rows=[]; used=set()
    with zipfile.ZipFile(archive) as z:
        require(len(z.infolist())<=200 and sum(i.file_size for i in z.infolist())<=MAX_EXPANDED,"archive expansion budget")
        for item in z.infolist():
            path=PurePosixPath(item.filename)
            require(not path.is_absolute() and ".." not in path.parts and "\\" not in item.filename,"unsafe archive path")
            if item.is_dir() or path.suffix.lower()!=".glb": continue
            name=path.name
            require(name.casefold() not in used,"duplicate model name");used.add(name.casefold())
            data=z.read(item); report=inspect(data)
            (models/name).write_bytes(data)
            rows.append({"file":name,"sha256":hashlib.sha256(data).hexdigest(),**report})
    count=sum(len(x["clips"]) for x in rows)
    require(count>=30,"expected substantial animation pack")
    labels=" ".join(x["file"]+" "+" ".join(c["name"] for c in x["clips"]) for x in rows if x["clips"]).lower()
    require(all(k in labels for k in ("idle","walk","run","crouch")),"missing baseline motion families")
    report={"schema":1,"license":"CC0-1.0","source":"Quaternius Universal Animation Library; KinemIQ conversion","source_url":URL,"archive_sha256":DIGEST,"status":"quarantine","approval":False,"retargeted":False,"models":rows,"clip_count":count}
    (out/"motion_source_report.json").write_text(json.dumps(report,indent=2,allow_nan=False)+"\n")
    print(f"V2_MOTION_INTAKE PASS models={len(rows)} clips={count} approved=0")

def main():
    p=argparse.ArgumentParser();p.add_argument("archive",type=Path);p.add_argument("out",type=Path);args=p.parse_args()
    if not args.archive.exists():
        args.archive.parent.mkdir(parents=True,exist_ok=True)
        with urllib.request.urlopen(URL,timeout=60) as response:
            data=response.read(MAX_ARCHIVE+1)
        require(len(data)<=MAX_ARCHIVE and hashlib.sha256(data).hexdigest()==DIGEST,"download integrity")
        args.archive.write_bytes(data)
    intake(args.archive,args.out)
if __name__=="__main__": main()
