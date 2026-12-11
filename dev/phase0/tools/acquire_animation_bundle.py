"""Acquire a narrowly scoped, quarantined CC0 animation candidate; never execute mirror code."""
import hashlib,json,math,struct,sys,tempfile,urllib.request,urllib.parse
from pathlib import Path
BASE="https://raw.githubusercontent.com/J-Ponzo/gltf-universal-animation-library/main/"
NAMES={"LICENSE":"LICENSE.txt","README.md":"SOURCE.md","glTF/AnimationLibrary_Godot_Standard.gltf":"AnimationLibrary_Godot_Standard.gltf","glTF/AnimationLibrary_Godot_Standard.bin":"AnimationLibrary_Godot_Standard.bin"}
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,*args,**kwargs):raise ValueError("redirect rejected")
def acquire(spec,out):
    p=json.loads(spec.read_text())
    if p["base_url"]!=BASE or p["license"]!="CC0-1.0" or p["approval"] or {f["remote"]:f["local"] for f in p["files"]}!=NAMES or len(p["files"])!=len(NAMES):raise ValueError("unexpected source contract")
    if out.exists():raise ValueError("destination already exists")
    out.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        stage=Path(tmp)/"candidate";stage.mkdir();records=[]
        for f in p["files"]:
            url=BASE+f["remote"];limit=f["max_bytes"]
            if not 0<limit<=67108864:raise ValueError("invalid download bound")
            h=hashlib.sha256();count=0
            with urllib.request.build_opener(NoRedirect()).open(urllib.request.Request(url,headers={"User-Agent":"ShadowEntryNative/0.1"}),timeout=60) as response,(stage/f["local"]).open("xb") as dest:
                if response.geturl()!=url:raise ValueError("unexpected resolved URL")
                while chunk:=response.read(65536):
                    count+=len(chunk)
                    if count>limit:raise ValueError("download limit exceeded")
                    h.update(chunk);dest.write(chunk)
            if not count:raise ValueError("empty source file")
            records.append({"file":f["local"],"url":url,"bytes":count,"sha256":h.hexdigest()})
        license=(stage/"LICENSE.txt").read_text().lower()
        if not ("cc0" in license or "creative commons zero" in license):raise ValueError("CC0 license notice absent")
        doc=json.loads((stage/"AnimationLibrary_Godot_Standard.gltf").read_text())
        if doc["asset"]["version"]!="2.0":raise ValueError("unsupported glTF version")
        buffers=doc.get("buffers",[])
        if len(buffers)!=1 or buffers[0].get("uri")!="AnimationLibrary_Godot_Standard.bin":raise ValueError("unexpected buffer dependency")
        if (stage/buffers[0]["uri"]).stat().st_size!=buffers[0]["byteLength"]:raise ValueError("buffer byte count differs")
        if any("uri" in image for image in doc.get("images",[])):raise ValueError("unexpected external images")
        nodes=doc["nodes"];clips=[];seen=set()
        for a in doc.get("animations",[]):
            name=a.get("name","")
            if not name or name in seen or not a["channels"]:raise ValueError("invalid or duplicate clip")
            seen.add(name);targets=set();paths=set();duration=0
            for c in a["channels"]:
                target=c["target"];n=target["node"];kind=target["path"]
                if not 0<=n<len(nodes) or kind not in ("translation","rotation","scale","weights"):raise ValueError("invalid target")
                targets.add(n);paths.add(kind)
                sampler=a["samplers"][c["sampler"]];acc=doc["accessors"][sampler["input"]]
                if acc["type"]!="SCALAR" or acc["componentType"]!=5126 or acc["count"]<1:raise ValueError("invalid time accessor")
                if "max" in acc:duration=max(duration,float(acc["max"][0]))
            clips.append({"name":name,"channels":len(a["channels"]),"target_nodes":len(targets),"paths":sorted(paths),"duration_s_from_accessor":duration})
        if not clips:raise ValueError("no animations")
        report={**p,"status":"quarantine","approval":False,"files":records,"nodes":[{"index":i,"name":n.get("name",""),"children":n.get("children",[])} for i,n in enumerate(nodes)],"skins":[{"joints":s["joints"]} for s in doc.get("skins",[])],"animations":clips,"limitations":"Mutable mirror ref; downloaded hashes recorded, not authenticated against original archive. Khronos validation and import are separate checks."}
        (stage/"provenance.json").write_text(json.dumps(report,indent=2));stage.rename(out)
if __name__=="__main__":acquire(Path(sys.argv[1]),Path(sys.argv[2]))
