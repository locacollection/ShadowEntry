#!/usr/bin/env python3
"""Quarantine the free Standard animation archive and inventory directional motion.
No clips are promoted or synthesized; the pinned archive hash is mandatory.
"""
import hashlib
import json
import re
import sys
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath
from motion_source import inspect

SOURCE="https://quaternius.itch.io/universal-animation-library-2"
URL="https://media.githubusercontent.com/media/MightyBubble/Ludots-Assets/main/animations/Quaternius-Universal-Animation-Library-2-Standard.zip"
DIGEST="4008ea208a604773a2b2177d965f0f5d3195498b5bf838c3f5785d68e95f2a68"
SIZE=18735003
MAX_EXPANDED=240*1024*1024

def classify(name):
    tokens=re.findall(r"[a-z]+",name.lower())
    if not any(t in tokens for t in ("walk","walking","strafe","step","steps")):
        return None
    backward=any(t in tokens for t in ("bwd","backward","backwards","back"))
    forward=any(t in tokens for t in ("fwd","forward","forwards"))
    left=any(t in tokens for t in ("l","left"))
    right=any(t in tokens for t in ("r","right"))
    if left and right or backward and forward: return None
    side="left" if left else "right" if right else None
    axis="back" if backward else "forward" if forward else None
    return "_".join(t for t in (axis,side) if t) or None

def intake(archive,out):
    if archive.stat().st_size!=SIZE or hashlib.sha256(archive.read_bytes()).hexdigest()!=DIGEST:
        raise ValueError("Directional archive identity mismatch")
    out.mkdir(parents=True,exist_ok=False)
    rows=[]
    with zipfile.ZipFile(archive) as z:
        infos=z.infolist()
        if len(infos)>1000 or sum(i.file_size for i in infos)>MAX_EXPANDED:
            raise ValueError("Expansion limit exceeded")
        seen=set()
        for item in infos:
            path=PurePosixPath(item.filename)
            if path.is_absolute() or ".." in path.parts or "\\" in item.filename or item.filename.casefold() in seen:
                raise ValueError("Unsafe or duplicate archive member")
            seen.add(item.filename.casefold())
            if item.is_dir() or path.suffix.lower()!=".glb":
                continue
            data=z.read(item)
            evidence=inspect(data,inventory_static=True)
            clips=[{"name":c["name"],"direction_hint":classify(c["name"]),"duration_s":c["duration_s"],"moving_nodes":c["moving_nodes"]} for c in evidence["clips"]]
            rows.append({"member":item.filename,"sha256":hashlib.sha256(data).hexdigest(),"skin_joints":evidence["skin_joints"],"clips":clips,"rejected_clips":evidence["rejected_clips"]})
    if not rows or not any(r["clips"] for r in rows):
        raise ValueError("No GLB motion tracks")
    directions=sorted({c["direction_hint"] for r in rows for c in r["clips"] if c["direction_hint"]})
    rejected_count=sum(len(row["rejected_clips"]) for row in rows)
    report={"schema":1,"rejected_clip_count":rejected_count,"status":"quarantine","approval":False,"license":"CC0-1.0","source":SOURCE,"mirror":URL,"archive_sha256":DIGEST,"models":rows,"direction_hints":directions,"missing_cardinal_directions":sorted(set(("forward","back","left","right"))-set(directions))}
    (out/"directional_source_report.json").write_text(json.dumps(report,indent=2,allow_nan=False)+"\n")
    for row in rows:
        print("V2_DIRECTIONAL_MODEL",row["member"],"clips",len(row["clips"]))
        for rejected in row["rejected_clips"]:
            print("V2_DIRECTIONAL_REJECTED",row["member"],rejected["name"],rejected["reason"])
        for clip in row["clips"]:
            if clip["direction_hint"]:
                print("V2_DIRECTIONAL_HINT",clip["name"],clip["direction_hint"])
    print("V2_DIRECTIONAL_INTAKE PASS",json.dumps({"directions":directions,"missing":report["missing_cardinal_directions"],"rejected":rejected_count,"approved":0}))

if __name__=="__main__":
    archive,out=map(Path,sys.argv[1:])
    if not archive.exists():
        archive.parent.mkdir(parents=True,exist_ok=True)
        with urllib.request.urlopen(URL,timeout=90) as response:
            data=response.read(SIZE+1)
        if len(data)!=SIZE or hashlib.sha256(data).hexdigest()!=DIGEST:
            raise ValueError("Download integrity failed")
        archive.write_bytes(data)
    intake(archive,out)
