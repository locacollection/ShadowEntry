#!/usr/bin/env python3
"""Powered by Poly Haven. Bounded candidate intake; no automatic approval."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import tempfile
from urllib.parse import urlsplit
from urllib.request import Request, build_opener, HTTPRedirectHandler

API = "https://api.polyhaven.com/"
HOSTS = {"dl.polyhaven.org", "dl.polyhaven.com", "cdn.polyhaven.com"}
UA = "ShadowEntryV2/1.0 (private game asset production; Powered by Poly Haven)"
LIMIT = 100 * 1024 * 1024
JSON_LIMIT = 20 * 1024 * 1024
ASSET_ID = re.compile(r"[A-Za-z0-9_-]{1,100}")
MD5 = re.compile(r"[a-fA-F0-9]{32}")

def safe_url(url, hosts):
    p = urlsplit(url)
    if p.scheme != "https" or p.hostname not in hosts or p.username or p.password or p.port not in (None,443):
        raise ValueError("untrusted URL")
    return url

class Redirect(HTTPRedirectHandler):
    def __init__(self, hosts):
        self.hosts = hosts
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        safe_url(newurl, self.hosts)
        return super().redirect_request(req, fp, code, msg, headers, newurl)

def open_url(url, hosts):
    safe_url(url, hosts)
    return build_opener(Redirect(hosts)).open(Request(url, headers={"User-Agent": UA}), timeout=45)

def api(endpoint):
    with open_url(API + endpoint, {"api.polyhaven.com"}) as r:
        body = r.read(JSON_LIMIT+1)
    if len(body)>JSON_LIMIT:
        raise ValueError("API response exceeds limit")
    return json.loads(body)

def safe_path(name):
    if not isinstance(name,str) or not name or any(c in name for c in ("\\",":","?","#","%","\x00")):
        raise ValueError("unsafe dependency path")
    p = PurePosixPath(name)
    if p.is_absolute() or ".." in p.parts or str(p)!=name or str(p)==".":
        raise ValueError("unsafe dependency path")
    return p

def select_files(kind, files, resolution):
    if resolution not in ("1k","2k"):
        raise ValueError("unsupported resolution")
    if kind == "model":
        root = files["gltf"][resolution]["gltf"]
        name = urlsplit(root["url"]).path.rsplit("/",1)[-1]
        safe_path(name)
        deps = root.get("include", root.get("includes", {}))
        if not isinstance(deps,dict) or not deps or name in deps or not name.endswith(".gltf"):
            raise ValueError("missing or ambiguous model dependencies")
        return name, {name: root, **deps}
    if kind == "material":
        # Provider API channel labels differ from image filename suffixes.
        # Preserve semantic roles and require the actual requested resolution.
        normalized = {name.casefold(): value for name, value in files.items()}
        result = {}
        channels = (
            ("albedo", ("diffuse", "diff", "albedo"), True),
            ("normal_gl", ("nor_gl", "normal_gl"), True),
            ("roughness", ("rough", "roughness"), True),
            ("ao", ("ao", "ambient_occlusion", "ambient occlusion"), False),
            ("metallic", ("metal", "metallic", "metalness"), False),
        )
        for semantic, aliases, required in channels:
            record = None
            for alias in aliases:
                entry = normalized.get(alias)
                if not isinstance(entry, dict):
                    continue
                tier = entry.get(resolution)
                if isinstance(tier, dict) and isinstance(tier.get("jpg"), dict):
                    record = tier["jpg"]
                    break
            if record is None:
                if required:
                    raise ValueError(f"Missing required {resolution} JPG channel {semantic}; available API labels: {sorted(files)}")
                continue
            result[semantic+".jpg"] = record
        return None,result
    raise ValueError("unsupported asset kind")

def validate_entries(entries):
    total = 0
    if not entries or len(entries)>64:
        raise ValueError("invalid dependency count")
    for name,row in entries.items():
        safe_path(name)
        if name=="manifest.json":
            raise ValueError("reserved file")
        safe_url(row["url"],HOSTS)
        if type(row.get("size")) is not int or row["size"]<=0 or not MD5.fullmatch(row.get("md5","")):
            raise ValueError("provider size and digest required")
        total += row["size"]
    if total>LIMIT:
        raise ValueError("asset download budget exceeded")
    return total

def transfer(row,path):
    sha=hashlib.sha256()
    md5=hashlib.md5()
    count=0
    path.parent.mkdir(parents=True,exist_ok=True)
    with open_url(row["url"],HOSTS) as r, path.open("xb") as f:
        while chunk:=r.read(1024*1024):
            count+=len(chunk)
            if count>row["size"]:
                raise ValueError("provider size exceeded")
            sha.update(chunk)
            md5.update(chunk)
            f.write(chunk)
    if count!=row["size"] or md5.hexdigest()!=row["md5"].lower():
        raise ValueError("provider integrity mismatch")
    return {"bytes":count,"sha256":sha.hexdigest(),"provider_md5":md5.hexdigest(),"url":row["url"]}

def check_model(path,root,entries):
    doc=json.loads((path/root).read_text())
    if doc.get("asset",{}).get("version")!="2.0" or not doc.get("meshes") or not doc.get("images"):
        raise ValueError("expected textured glTF 2 model")
    for obj in doc.get("buffers",[])+doc["images"]:
        uri=obj.get("uri")
        if uri is None:
            continue
        safe_path(uri)
        if uri not in entries or uri==root:
            raise ValueError("undeclared dependency")

def acquire(asset,kind,resolution,out):
    if not ASSET_ID.fullmatch(asset):
        raise ValueError("invalid asset identifier")
    if out.exists():
        raise ValueError("destination already exists")
    meta=api("info/"+asset)
    if meta.get("type") not in (None, {"model":2,"material":1}[kind]):
        raise ValueError("provider type mismatch")
    if not meta.get("authors"):
        raise ValueError("missing author provenance")
    files=api("files/"+asset)
    try:
        root,entries=select_files(kind,files,resolution)
    except (KeyError, ValueError, TypeError) as exc:
        raise ValueError(f"{asset}: cannot resolve {kind} source files: {exc}") from exc
    total=validate_entries(entries)
    out.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as temp:
        stage=Path(temp)/"bundle"
        stage.mkdir()
        records={name:transfer(row,stage/name) for name,row in entries.items()}
        if root:
            check_model(stage,root,entries)
        manifest={"schema":1,"status":"candidate","approval":False,"provider":"Poly Haven","credit":"Powered by Poly Haven","asset_id":asset,"kind":kind,"license":"CC0-1.0","license_url":"https://polyhaven.com/license","source_url":"https://polyhaven.com/a/"+asset,"authors":meta["authors"],"provider_dimensions_mm":meta.get("dimensions"),"provider_file_version":meta.get("files_hash"),"resolution":resolution,"root":root,"bytes":total,"files":records}
        (stage/"manifest.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
        stage.rename(out)
    print("SOURCE_CANDIDATE",asset,total,out)

def main():
    p=argparse.ArgumentParser()
    p.add_argument("asset")
    p.add_argument("kind",choices=["model","material"])
    p.add_argument("destination",type=Path)
    p.add_argument("--resolution",default="1k",choices=["1k","2k"])
    args=p.parse_args()
    acquire(args.asset,args.kind,args.resolution,args.destination)

if __name__=="__main__":
    main()
