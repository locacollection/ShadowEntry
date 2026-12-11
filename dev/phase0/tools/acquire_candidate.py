"""Download a selected Poly Haven API file into quarantine; never approve it."""
import argparse, hashlib, json, pathlib, urllib.request, urllib.parse
MAX=100*1024*1024
def acquire(manifest, key, out):
    data=json.loads(manifest.read_text())
    if data.get("provider")!="Poly Haven" or data.get("status")!="candidate": raise ValueError("candidate manifest required")
    entry=data["files"]
    for part in key.split("/"): entry=entry[part]
    url=entry["url"]
    def allowed(u):
        p=urllib.parse.urlparse(u)
        return p.scheme=="https" and p.hostname in {"dl.polyhaven.org","cdn.polyhaven.com","dl.polyhaven.com"}
    if not allowed(url): raise ValueError("untrusted download host")
    out.mkdir(parents=True,exist_ok=True)
    target=out/pathlib.Path(urllib.parse.urlparse(url).path).name
    temp=target.with_suffix(target.suffix+".part")
    h=hashlib.sha256(); md5=hashlib.md5(); size=0
    try:
        with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":"ShadowEntryNative/0.1"}),timeout=60) as r, temp.open("wb") as f:
            if not allowed(r.geturl()): raise ValueError("untrusted redirect")
            while chunk:=r.read(1024*1024):
                size+=len(chunk)
                if size>MAX: raise ValueError("size limit exceeded")
                h.update(chunk); md5.update(chunk); f.write(chunk)
        if entry.get("size") is not None and size!=entry["size"]: raise ValueError("size mismatch")
        if entry.get("md5") and md5.hexdigest()!=entry["md5"]: raise ValueError("provider hash mismatch")
        temp.replace(target)
    finally:
        temp.unlink(missing_ok=True)
    record={"status":"candidate","source":data["source"],"provider":"Poly Haven","license":data["license"],"license_source":data["license_source"],"author_metadata":data["metadata"].get("authors"),"download_url":url,"sha256":h.hexdigest(),"bytes":size,"file":target.name,"approval":False}
    (out/"candidate.json").write_text(json.dumps(record,indent=2))
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("manifest",type=pathlib.Path);p.add_argument("key");p.add_argument("output",type=pathlib.Path);a=p.parse_args();acquire(a.manifest,a.key,a.output)
