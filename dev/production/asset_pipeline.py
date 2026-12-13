#!/usr/bin/env python3
"""Content-addressed, fail-closed asset intake and review; never publishes."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ID = re.compile(r"[a-z][a-z0-9_-]{0,63}")
HEX = re.compile(r"[0-9a-f]{64}")
LICENSES = {"CC0-1.0", "CC-BY-3.0", "CC-BY-4.0", "MIT", "LicenseRef-Original"}
MAX_GLB = 256 * 1024 * 1024
BUNDLE_FILES = {"model.glb", "inspection.json", "validation.json", "top.png", "angled.png", "spec.json", "family.json"}

def require(ok, reason):
    if not ok:
        raise ValueError(reason)

def sha(path):
    with Path(path).open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8"), parse_constant=lambda x: (_ for _ in ()).throw(ValueError("nonfinite JSON: "+x)))

def write(path, data):
    Path(path).write_text(json.dumps(data, indent=2, sort_keys=True, allow_nan=False)+"\n", encoding="utf-8")

def ident(value):
    return isinstance(value,str) and ID.fullmatch(value) is not None

def number(value, lower, upper):
    return type(value) in (int,float) and math.isfinite(value) and lower <= value <= upper

def nonempty(value):
    return isinstance(value,str) and bool(value.strip()) and len(value) <= 2048

def validate_family(f):
    require(ident(f.get("id")) and type(f.get("version")) is int and f["version"] > 0, "family identity")
    kinds=f.get("required_kinds",[])
    require(isinstance(kinds,list) and kinds and all(ident(x) for x in kinds) and len(set(kinds))==len(kinds), "required kinds")
    roles=f.get("roles",{})
    require(isinstance(roles,dict) and roles and all(ident(x) for x in roles), "material roles")
    for role,limits in roles.items():
        for field in ("roughness","metallic"):
            r=limits[field]
            require(isinstance(r,list) and len(r)==2 and all(number(v,0,1) for v in r) and r[0]<=r[1], "role range")
    for key,maximum in {"triangles":1000000,"texture_edge":8192,"texture_pixels":268435456,"source_bytes":MAX_GLB}.items():
        require(type(f["limits"][key]) is int and 0<f["limits"][key]<=maximum, "family budget "+key)
    palettes=f.get("palettes",{})
    require(isinstance(palettes,dict) and palettes.get("original")=={}, "original palette")
    for key,colors in palettes.items():
        require(ident(key) and isinstance(colors,dict), "palette")
        for role,color in colors.items():
            require(role in roles and isinstance(color,list) and len(color)==3 and all(number(x,0,1) for x in color), "palette role/color")
    clips=f.get("required_character_clips",[])
    require(isinstance(clips,list) and all(ident(x) for x in clips) and len(set(clips))==len(clips), "character clip contract")

def validate_spec(s,f):
    validate_family(f)
    require(ident(s.get("id")) and ident(s.get("kind")) and s.get("family")==f["id"] and s.get("family_version")==f["version"], "asset/family identity")
    require(s.get("kind") in f["required_kinds"], "kind not in family")
    p=s["provenance"]
    require(p.get("license") in LICENSES and all(nonempty(p.get(k)) for k in ("author","source_url","license_url","rights_review")), "missing reviewed provenance")
    require(p["source_url"].startswith("https://") and p["license_url"].startswith("https://"), "HTTPS provenance required")
    require(isinstance(p.get("sha256"),str) and HEX.fullmatch(p["sha256"]), "source hash")
    require(s.get("palette") in f["palettes"], "unknown palette")
    dims=s["dimensions_m"]
    require(isinstance(dims,list) and len(dims)==3 and all(number(x,.005,100) for x in dims), "physical dimensions [width,depth,height]")
    require(number(s.get("dimension_tolerance",.08),.001,.25), "dimension tolerance")
    require(number(s.get("unit_scale",1),.0001,1000) and number(s.get("yaw_deg",0),-360,360), "explicit import transform")
    require(type(s.get("allow_uniform_fit",False)) is bool, "fit flag")
    require(s.get("pivot") in ("ground_center","authored"), "pivot policy")
    roles=s["material_roles"]
    require(isinstance(roles,dict) and roles and all(nonempty(k) and v in f["roles"] for k,v in roles.items()), "explicit source material roles")
    clips=s.get("animation_clips",{})
    require(isinstance(clips,dict) and all(ident(k) and nonempty(v) for k,v in clips.items()) and len(set(clips.values()))==len(clips), "unique source clip map")
    if s["kind"]=="operator":
        require(set(f["required_character_clips"]).issubset(clips), "incomplete character animation family")
        require(s["pivot"]=="ground_center", "character pivot must be grounded")

def glb_document(path):
    path=Path(path)
    size=path.stat().st_size
    require(20<=size<=MAX_GLB, "GLB size")
    with path.open("rb") as f:
        magic,version,total=struct.unpack("<4sII",f.read(12))
        require(magic==b"glTF" and version==2 and total==size, "GLB header")
        n,kind=struct.unpack("<I4s",f.read(8))
        require(kind==b"JSON" and 0<n<=min(16*1024*1024,size-20) and n%4==0, "GLB JSON chunk")
        doc=json.loads(f.read(n),parse_constant=lambda x: (_ for _ in ()).throw(ValueError("nonfinite glTF JSON")))
        remaining=size-20-n
        if remaining:
            require(remaining>=8, "truncated binary chunk")
            length,chunk=struct.unpack("<I4s",f.read(8))
            require(chunk==b"BIN\x00" and length==remaining-8 and length%4==0, "GLB binary chunk")
    require(doc.get("asset",{}).get("version")=="2.0" and doc.get("meshes"), "empty or unsupported glTF")
    for item in doc.get("buffers",[])+doc.get("images",[]):
        require("uri" not in item, "external or inline URI forbidden; use self-contained GLB")
    require(not doc.get("extensionsRequired"), "required extensions not yet supported")
    return doc

def validate_output(doc,inspection,s,f):
    require(inspection.get("source_sha256")==s["provenance"]["sha256"], "inspection source mismatch")
    dims=inspection["dimensions_m"]
    require(isinstance(dims,list) and len(dims)==3 and all(number(v,.001,100) for v in dims), "measured dimensions")
    for actual,expected in zip(dims,s["dimensions_m"]):
        require(abs(actual-expected)<=expected*s.get("dimension_tolerance",.08)+.0001, "dimension mismatch")
    require(type(inspection["triangles"]) is int and 0<inspection["triangles"]<=f["limits"]["triangles"], "triangle budget")
    require(type(inspection["texture_pixels"]) is int and 0<=inspection["texture_pixels"]<=f["limits"]["texture_pixels"], "texture budget")
    require(number(inspection["max_texture_edge"],0,f["limits"]["texture_edge"]), "texture edge budget")
    require(inspection["palette"]==s["palette"] and set(inspection["materials"])==set(s["material_roles"]), "material mapping incomplete")
    if s["kind"]=="operator":
        require(bool(doc.get("skins")), "character has no skin")
        names={a.get("name") for a in doc.get("animations",[])}
        require(set(s["animation_clips"].values()).issubset(names), "export missing source animation names")
    if s["pivot"]=="ground_center":
        require(abs(inspection["bounds_min"][2])<=.002 and all(abs((inspection["bounds_min"][i]+inspection["bounds_max"][i])/2)<=.002 for i in (0,1)), "pivot not grounded/centered")

def run(args,timeout):
    subprocess.run([str(x) for x in args],check=True,timeout=timeout)

def build(args):
    family=read(args.family); spec=read(args.spec); validate_spec(spec,family)
    source=Path(args.source).resolve()
    require(source.is_file() and source.stat().st_size<=family["limits"]["source_bytes"], "source size or missing")
    require(sha(source)==spec["provenance"]["sha256"], "source hash mismatch")
    glb_document(source)
    out=Path(args.out).resolve()
    require(not out.exists(), "output exists; verify/reuse or choose new staging directory")
    out.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".candidate-",dir=out.parent) as temp:
        stage=Path(temp)/"bundle"; stage.mkdir()
        shutil.copyfile(args.family,stage/"family.json"); shutil.copyfile(args.spec,stage/"spec.json")
        run([args.blender,"--background","--factory-startup","--python-exit-code","1","--python",HERE/"blender_identity.py","--",source,stage],300)
        require(sha(source)==spec["provenance"]["sha256"], "source changed during processing")
        doc=glb_document(stage/"model.glb")
        validate_output(doc,read(stage/"inspection.json"),spec,family)
        run(["node",args.validator,stage/"model.glb",stage/"validation.json"],90)
        require(read(stage/"validation.json")["issues"]["numErrors"]==0, "Khronos validation failed")
        for name in ("top.png","angled.png"):
            require((stage/name).read_bytes()[:8]==b"\x89PNG\r\n\x1a\n", "missing preview")
        manifest={"schema":1,"status":"candidate","id":spec["id"],"family":family["id"],"family_version":family["version"],"kind":spec["kind"],"files":{p:sha(stage/p) for p in sorted(BUNDLE_FILES)},"processor_sha256":sha(HERE/"blender_identity.py"),"pipeline_sha256":sha(Path(__file__)),"validator_sha256":sha(args.validator)}
        write(stage/"manifest.json",manifest)
        verify(stage)
        stage.rename(out)
    print("ASSET_CANDIDATE",out,sha(out/"manifest.json"))

def verify(bundle):
    bundle=Path(bundle)
    require(bundle.is_dir() and not bundle.is_symlink(), "invalid bundle")
    require({p.name for p in bundle.iterdir()}==BUNDLE_FILES|{"manifest.json"}, "unexpected/missing candidate files")
    require(all(p.is_file() and not p.is_symlink() for p in bundle.iterdir()), "nonregular bundle member")
    manifest=read(bundle/"manifest.json")
    require(manifest.get("schema")==1 and manifest.get("status")=="candidate" and set(manifest["files"])==BUNDLE_FILES, "manifest contract")
    for name,digest in manifest["files"].items():
        require(sha(bundle/name)==digest,"bundle tampered: "+name)
    spec=read(bundle/"spec.json"); family=read(bundle/"family.json"); validate_spec(spec,family)
    require(all(manifest[k]==v for k,v in {"id":spec["id"],"kind":spec["kind"],"family":family["id"],"family_version":family["version"]}.items()), "manifest identity mismatch")
    validate_output(glb_document(bundle/"model.glb"),read(bundle/"inspection.json"),spec,family)
    require(read(bundle/"validation.json")["issues"]["numErrors"]==0,"validator error")
    return manifest

def review(args):
    family=read(args.family); validate_family(family)
    require(nonempty(args.reviewer) and Path(args.evidence).is_file() and Path(args.evidence).stat().st_size>0, "human review and evidence required")
    require(args.decision in ("approved","rejected"),"explicit decision")
    candidates={}
    kinds=set()
    for bundle in args.bundle:
        manifest=verify(bundle)
        require(sha(Path(bundle)/"family.json")==sha(args.family),"family file mismatch")
        require(manifest["id"] not in candidates,"duplicate candidate")
        candidates[manifest["id"]]={"manifest_sha256":sha(Path(bundle)/"manifest.json"),"kind":manifest["kind"]}
        kinds.add(manifest["kind"])
    require(set(family["required_kinds"])<=kinds,"incomplete room family")
    require(not Path(args.out).exists(),"review output already exists")
    write(args.out,{"schema":1,"decision":args.decision,"reviewer":args.reviewer,"family_sha256":sha(args.family),"evidence_sha256":sha(args.evidence),"candidates":candidates,"device_approval":False})
    print("ROOM_REVIEW_RECORDED",args.out)

def main():
    p=argparse.ArgumentParser(); sub=p.add_subparsers(dest="command",required=True)
    b=sub.add_parser("build")
    for key in ("family","spec","source","out","blender","validator"): b.add_argument("--"+key,required=True)
    v=sub.add_parser("verify"); v.add_argument("--bundle",required=True)
    r=sub.add_parser("review")
    for key in ("family","evidence","reviewer","out"): r.add_argument("--"+key,required=True)
    r.add_argument("--bundle",action="append",required=True); r.add_argument("--decision",choices=("approved","rejected"),required=True)
    a=p.parse_args()
    if a.command=="build": build(a)
    elif a.command=="verify": print("ASSET_VERIFY_PASS",verify(a.bundle)["id"])
    else: review(a)

if __name__=="__main__":
    main()
