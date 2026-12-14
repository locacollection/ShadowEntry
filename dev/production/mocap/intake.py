#!/usr/bin/env python3
"""Acquire three specific neutral mocap recordings for quarantine, never runtime."""
import hashlib
import json
import re
import sys
import urllib.request
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"animations"))
from motion_source import inspect, read_glb

REPO="rxr1/100style-glb"
REV="2afae61ddd67cdf2d6476beb49128b2044752801"
BASE="https://huggingface.co"
MAX_BYTES=32*1024*1024
CREDIT="The 100STYLE Dataset - Ian Mason"
LICENSE="CC-BY-4.0"
CLIPS={"Neutral_FW":"forward","Neutral_BW":"backward","Neutral_SW":"sidestep"}

def download(url,limit):
    req=urllib.request.Request(url,headers={"User-Agent":"ShadowEntry-source-audit/2"})
    with urllib.request.urlopen(req,timeout=120) as response:
        data=response.read(limit+1)
    if not data or len(data)>limit:
        raise ValueError("Download size outside bound: "+url)
    return data

def validate_entry(entries,path):
    matches=[e for e in entries if e.get("path")==path and e.get("type")=="file"]
    if len(matches)!=1:
        raise ValueError("Missing exact pinned file: "+path)
    entry=matches[0]; lfs=entry.get("lfs") or {}
    digest=lfs.get("oid") or lfs.get("sha256")
    size=lfs.get("size",entry.get("size"))
    if not isinstance(digest,str) or not re.fullmatch(r"[0-9a-f]{64}",digest) or not isinstance(size,int) or not 0<size<=MAX_BYTES:
        raise ValueError("Missing bounded LFS identity: "+path)
    if entry.get("size")!=size:
        raise ValueError("File size metadata disagrees: "+path)
    return digest,size

CROUCH_CLIPS={"Crouched_FW":"forward","Crouched_BW":"backward","Crouched_SW":"sidestep"}

def main(out,clips=CLIPS):
    out.mkdir(parents=True,exist_ok=False)
    models=out/"models";models.mkdir()
    rows=[]
    for clip,direction in clips.items():
        folder=f"engine/{clip}"
        path=f"{folder}/{clip}.glb"
        tree=json.loads(download(f"{BASE}/api/datasets/{REPO}/tree/{REV}/{folder}",512*1024))
        digest,size=validate_entry(tree,path)
        url=f"{BASE}/datasets/{REPO}/resolve/{REV}/{path}"
        data=download(url,size)
        if len(data)!=size or hashlib.sha256(data).hexdigest()!=digest:
            raise ValueError("Pinned GLB identity mismatch: "+clip)
        evidence=inspect(data)
        doc,_=read_glb(data)
        if len(evidence["clips"])!=1 or evidence["skin_joints"]<20 or evidence["clips"][0]["moving_nodes"]<10:
            raise ValueError("Unexpected skeletal motion: "+clip)
        actual=evidence["clips"][0]["name"]
        if actual!=clip:
            raise ValueError("Unexpected clip identity: "+actual)
        roots=[n for n in doc["nodes"] if n.get("name","").casefold()=="root"]
        if len(roots)!=1:
            raise ValueError("Missing unique source root: "+clip)
        (models/(clip+".glb")).write_bytes(data)
        rows.append({"id":clip,"direction_label":direction,"path":path,"url":url,"sha256":digest,"bytes":size,**evidence})
        print("V2_MOCAP_SOURCE",json.dumps({"id":clip,"sha256":digest,"bytes":size,"duration_s":evidence["clips"][0]["duration_s"],"joints":evidence["skin_joints"],"moving_nodes":evidence["clips"][0]["moving_nodes"]}),flush=True)
    report={"schema":1,"approval":False,"status":"quarantine","dataset":REPO,"revision":REV,"license":LICENSE,"credit":CREDIT,"original_source":"https://www.ianxmason.com/100style/","source_license":"https://creativecommons.org/licenses/by/4.0/","conversion":"CodePawl glTF conversion with CC0 Quaternius mannequin; engine variant; motion only","models":rows,"style":"crouched" if clips==CROUCH_CLIPS else "neutral"}
    (out/"mocap_report.json").write_text(json.dumps(report,indent=2,allow_nan=False)+"\n")
    print("V2_MOCAP_INTAKE PASS recordings=3 approved=0")

if __name__=="__main__":
    if len(sys.argv)==2:
        main(Path(sys.argv[1]))
    elif len(sys.argv)==3 and sys.argv[2]=="--crouch":
        main(Path(sys.argv[1]),CROUCH_CLIPS)
    else:
        raise SystemExit("usage: intake.py OUT [--crouch]")
