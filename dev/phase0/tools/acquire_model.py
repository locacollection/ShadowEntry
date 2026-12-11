"""Acquire complete 1K glTF candidate bundles; no production approval."""
import argparse
import hashlib
import json
import pathlib
import urllib.parse
import urllib.request
import tempfile

HOSTS={"dl.polyhaven.org","cdn.polyhaven.com","dl.polyhaven.com"}
MAX_TOTAL=100*1024*1024
def safe_path(value):
    p=pathlib.PurePosixPath(value)
    if not value or p.is_absolute() or ".." in p.parts or any(c in value for c in ("\\",":","?","#","%")) or str(p)==".": raise ValueError("unsafe dependency path")
    return p
def check_url(url):
    p=urllib.parse.urlparse(url)
    if p.scheme!="https" or p.hostname not in HOSTS or p.username or p.password: raise ValueError("untrusted asset URL")
class SafeRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):
        check_url(newurl)
        return super().redirect_request(req,fp,code,msg,headers,newurl)
def acquire(manifest,out):
    data=json.loads(manifest.read_text())
    if data.get("provider")!="Poly Haven" or data.get("license")!="CC0" or data.get("status")!="candidate": raise ValueError("candidate manifest required")
    entry=data["files"]["gltf"]["1k"]["gltf"]
    root=str(safe_path(pathlib.PurePosixPath(urllib.parse.urlparse(entry["url"]).path).name))
    deps=entry.get("include",{})
    if not deps or root in deps: raise ValueError("invalid dependency manifest")
    entries={root:entry,**deps}
    if out.exists(): raise ValueError("destination must be new")
    out.parent.mkdir(parents=True,exist_ok=True)
    opener=urllib.request.build_opener(SafeRedirect())
    records=[];total=0
    with tempfile.TemporaryDirectory(dir=out.parent) as temp:
        stage=pathlib.Path(temp)/"bundle";stage.mkdir()
        for name,item in entries.items():
            rel=safe_path(name);target=stage/rel
            if target.exists(): raise ValueError("duplicate dependency")
            target.parent.mkdir(parents=True,exist_ok=True)
            url=item["url"];check_url(url)
            if not item.get("md5") or not isinstance(item.get("size"),int): raise ValueError("provider size/hash required")
            if item["size"]<=0 or total+item["size"]>MAX_TOTAL: raise ValueError("bundle size limit")
            sha=hashlib.sha256();md5=hashlib.md5();size=0
            with opener.open(urllib.request.Request(url,headers={"User-Agent":"ShadowEntryNative/0.1 (asset evaluation)"}),timeout=60) as r,target.open("wb") as f:
                while chunk:=r.read(1024*1024):
                    size+=len(chunk);total+=len(chunk)
                    if total>MAX_TOTAL or size>item["size"]: raise ValueError("download exceeds declared size")
                    sha.update(chunk);md5.update(chunk);f.write(chunk)
            if size!=item["size"] or md5.hexdigest()!=item["md5"]: raise ValueError("provider integrity mismatch")
            records.append({"path":str(rel),"url":url,"bytes":size,"sha256":sha.hexdigest(),"provider_md5":item["md5"]})
        model=json.loads((stage/root).read_text())
        references={str(safe_path(urllib.parse.unquote(x["uri"]))) for x in model.get("buffers",[])+model.get("images",[]) if "uri" in x and not x["uri"].startswith("data:")}
        if not references or not references.issubset(set(deps)): raise ValueError("missing declared model dependencies")
        if not model.get("images"): raise ValueError("textured model required")
        (stage/"bundle.json").write_text(json.dumps({"status":"candidate","approval":False,"provider":data["provider"],"source":data["source"],"license":data["license"],"license_source":data["license_source"],"authors":data["metadata"].get("authors"),"root":root,"resolution":"1k","bytes":total,"files":records},indent=2))
        stage.rename(out)
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("manifest",type=pathlib.Path);p.add_argument("output",type=pathlib.Path);a=p.parse_args();acquire(a.manifest,a.output)
