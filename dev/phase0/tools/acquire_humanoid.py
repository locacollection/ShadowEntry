"""Pinned candidate archive intake; no production approval or execution of archive content."""
import hashlib,json,math,stat,sys,tempfile,urllib.request,urllib.parse,zipfile
from pathlib import Path,PurePosixPath
URL="https://github.com/WaviestSun/atelier-packs/releases/download/packs-2/Universal-Base-Characters-Standard.zip"
SHA="fdbf1804c90dfc1ea03e992bff7da2dfd1a79318e13270a660180f9308455f40"
MAX_ARCHIVE=256*1024*1024
MAX_EXPANDED=768*1024*1024
MAX_FILE=128*1024*1024
# Explicit, content-pinned repair of a broken exporter reference in the pinned archive.
# Source image was independently recorded in PR #22 acquisition evidence.
NORMAL_ALIAS="Universal Base Characters[Standard]/Base Characters/Godot - UE/T_Hair_1_Normal_png.png"
NORMAL_SOURCE="Universal Base Characters[Standard]/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/T_Hair_1_Normal.png"
NORMAL_SHA="57fd0ad8c96a4d01b38769637e066cecaa285b456f6e48ce00863754a457affb"
# The exact second exporter typo was confirmed by workflow #55 archive inventory.
EYE_ALIAS="Universal Base Characters[Standard]/Base Characters/Godot - UE/T_Eye_Normal_png.png"
EYE_SOURCE="Universal Base Characters[Standard]/Base Characters/Godot - UE/T_Eye_Normal.png"
def safe_rel(raw):
    p=PurePosixPath(raw)
    if not raw or str(p)=="." or p.is_absolute() or ".." in p.parts or any(c in raw for c in ("\\",":","\x00")):
        raise ValueError("unsafe path")
    return p
def checked_url(url):
    u=urllib.parse.urlsplit(url)
    if u.scheme!="https" or u.username or u.password or u.port not in (None,443):raise ValueError("untrusted URL")
    if url!=URL and u.hostname!="release-assets.githubusercontent.com":raise ValueError("untrusted asset host")
    return url
class Redirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):
        return super().redirect_request(req,fp,code,msg,headers,checked_url(newurl))
def inspect_archive(archive,root):
    entries={};seen=set();total=0
    with zipfile.ZipFile(archive) as z:
        if len(z.infolist())>4000:raise ValueError("too many entries")
        for e in z.infolist():
            p=safe_rel(e.filename)
            if e.is_dir():continue
            if stat.S_ISLNK((e.external_attr>>16)&0xffff) or e.flag_bits&1:raise ValueError("symlink or encrypted entry")
            key=str(p).casefold()
            if key in seen:raise ValueError("duplicate path")
            seen.add(key);total+=e.file_size
            if e.file_size>MAX_FILE or total>MAX_EXPANDED:raise ValueError("archive expansion limit")
            if "__MACOSX" in p.parts or p.name.startswith("._"):continue
            entries[str(p)]=e
        notes=[]
        for name,e in entries.items():
            p=PurePosixPath(name)
            if p.suffix.lower() in (".txt",".md") and ("license" in p.name.lower() or "readme" in p.name.lower()):
                if e.file_size>262144:raise ValueError("oversized source note")
                data=z.read(e);notes.append({"path":name,"sha256":hashlib.sha256(data).hexdigest(),"text":data.decode("utf-8",errors="replace")})
        if not any("license" in n["path"].lower() and ("cc0" in n["text"].lower() or "creative commons zero" in n["text"].lower()) for n in notes):
            raise ValueError("CC0 license note not found")
        candidates=[]
        for name,e in entries.items():
            p=PurePosixPath(name)
            if p.suffix.lower()!=".gltf" or "fullbody" not in p.stem.lower() or "Base Characters" not in p.parts[:-1] or not any("godot" in x.lower() for x in p.parts[:-1]):continue
            if e.file_size>16*1024*1024:raise ValueError("oversized glTF metadata")
            d=json.loads(z.read(e))
            if d.get("asset",{}).get("version")!="2.0" or not d.get("skins") or not d.get("meshes"):continue
            rank=(0 if "regular" in p.name.lower() else 1,0 if "male" in p.name.lower() and "female" not in p.name.lower() else 1,0 if "fullbody" in p.name.lower() else 1,name)
            candidates.append((rank,name,d))
        if not candidates:raise ValueError("no skinned full-body Godot character candidate")
        candidates.sort(key=lambda x:x[0]);_,name,doc=candidates[0]
        parent=PurePosixPath(name).parent;selected={name:name};missing=[];aliases=[]
        for obj in doc.get("buffers",[])+doc.get("images",[]):
            uri=obj.get("uri")
            if uri is None or uri.startswith("data:"):continue
            u=urllib.parse.urlsplit(uri)
            if u.scheme or u.netloc or u.query or u.fragment:raise ValueError("external URI")
            rel=safe_rel(urllib.parse.unquote(uri));key=str(parent/rel)
            actual=key
            if key not in entries and key==NORMAL_ALIAS and "byteLength" not in obj and NORMAL_SOURCE in entries:
                if hashlib.sha256(z.read(entries[NORMAL_SOURCE])).hexdigest()!=NORMAL_SHA:raise ValueError("pinned normal-map alias hash differs")
                actual=NORMAL_SOURCE
                aliases.append({"requested":key,"source":actual,"sha256":NORMAL_SHA})
            if key not in entries and key==EYE_ALIAS and "byteLength" not in obj and EYE_SOURCE in entries:
                image=z.read(entries[EYE_SOURCE])
                if not image.startswith(b"\x89PNG\r\n\x1a\n"):raise ValueError("eye normal source is not PNG")
                actual=EYE_SOURCE
                aliases.append({"requested":key,"source":actual,"sha256":hashlib.sha256(image).hexdigest(),"integrity":"pinned source archive SHA-256"})
            if actual not in entries:
                missing.append(key);continue
            if "byteLength" in obj and entries[actual].file_size!=obj["byteLength"]:raise ValueError("buffer length mismatch")
            selected[key]=actual
        if missing:
            names=[k for k in entries if PurePosixPath(k).suffix.lower() in (".png",".jpg",".jpeg",".webp")]
            raise ValueError("missing dependencies: "+json.dumps(sorted(set(missing)))+"; image inventory: "+json.dumps(sorted(names)))
        records=[]
        for key,actual in sorted(selected.items()):
            dest=root.joinpath(*safe_rel(key).parts);dest.parent.mkdir(parents=True,exist_ok=True);h=hashlib.sha256();count=0
            with z.open(entries[actual]) as source,dest.open("xb") as out:
                while chunk:=source.read(65536):
                    count+=len(chunk)
                    if count>entries[actual].file_size:raise ValueError("entry overflow")
                    h.update(chunk);out.write(chunk)
            if count!=entries[actual].file_size:raise ValueError("entry size mismatch")
            records.append({"path":key,"archive_entry":actual,"bytes":count,"sha256":h.hexdigest()})
        return {"selected_gltf":name,"candidates":[x[1] for x in candidates],"files":records,"dependency_aliases":aliases,"source_notes":notes,"nodes":[{"index":i,"name":n.get("name",""),"children":n.get("children",[])} for i,n in enumerate(doc["nodes"])],"skins":[{"joints":s["joints"]} for s in doc["skins"]],"mesh_count":len(doc["meshes"])}
def main(spec,out):
    p=json.loads(spec.read_text())
    if p["archive_url"]!=URL or p["sha256"]!=SHA or p["license"]!="CC0-1.0" or p["approval"]:raise ValueError("source contract mismatch")
    if out.exists():raise ValueError("destination exists")
    out.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        stage=Path(tmp)/"candidate";stage.mkdir();archive=stage/"source.zip";h=hashlib.sha256();count=0
        with urllib.request.build_opener(Redirect()).open(urllib.request.Request(URL,headers={"User-Agent":"ShadowEntryNative/0.1"}),timeout=90) as r,archive.open("xb") as w:
            checked_url(r.geturl())
            while chunk:=r.read(65536):
                count+=len(chunk)
                if count>MAX_ARCHIVE:raise ValueError("archive size limit")
                h.update(chunk);w.write(chunk)
        if h.hexdigest()!=SHA:raise ValueError("archive checksum mismatch")
        report=inspect_archive(archive,stage/"contents")
        (stage/"provenance.json").write_text(json.dumps({**p,**report,"archive_bytes":count,"status":"quarantine","approval":False},indent=2))
        stage.rename(out)
if __name__=="__main__":main(Path(sys.argv[1]),Path(sys.argv[2]))
