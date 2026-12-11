"""Bounded acquisition of known audio packs into quarantine; no automatic license approval."""
import argparse,hashlib,json,pathlib,re,stat,tempfile,urllib.parse,urllib.request,urllib.error,zipfile
from pathlib import Path
HOSTS={"kenney.nl","www.kenney.nl","opengameart.org","www.opengameart.org"}
MAX_ARCHIVE=32*1024*1024
MAX_EXPANDED=128*1024*1024
MAX_FILE=16*1024*1024
AUDIO={".ogg",".wav",".flac",".mp3"}
NOTES={".txt",".md",".pdf"}
def checked_url(url):
    u=urllib.parse.urlsplit(url)
    mirror=(u.hostname=="github.com" and u.path=="/Calinou/kenney-interface-sounds/archive/master.zip") or (u.hostname=="codeload.github.com" and u.path in {"/Calinou/kenney-interface-sounds/zip/refs/heads/master","/Calinou/kenney-interface-sounds/zip/master"})
    if u.scheme!="https" or (u.hostname not in HOSTS and not mirror) or u.username or u.password or u.port not in (None,443):
        raise ValueError("untrusted download URL")
    return url
class Redirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self,req,fp,code,msg,headers,newurl):
        return super().redirect_request(req,fp,code,msg,headers,checked_url(newurl))
def safe_name(name):
    p=pathlib.PurePosixPath(name)
    if not name or p.is_absolute() or any(c in name for c in ("\\",":","\x00")) or ".." in p.parts or str(p)==".":
        raise ValueError("unsafe archive path")
    return p
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def unpack(archive,root):
    records=[];seen=set();total=0
    with zipfile.ZipFile(archive) as z:
        if len(z.infolist())>2000:raise ValueError("too many archive entries")
        for item in z.infolist():
            rel=safe_name(item.filename)
            if item.is_dir():continue
            mode=(item.external_attr>>16)&0xffff
            if stat.S_ISLNK(mode) or item.flag_bits&1:raise ValueError("symlink or encrypted entry")
            key=str(rel).casefold()
            if key in seen:raise ValueError("duplicate archive path")
            seen.add(key);total+=item.file_size
            if total>MAX_EXPANDED or item.file_size>MAX_FILE:raise ValueError("expanded size exceeded")
            # AppleDouble resource forks are metadata, not playable media.
            # Apply path, symlink and expansion limits above even to ignored entries.
            if "__MACOSX" in rel.parts or rel.name.startswith("._"):
                continue
            ext=rel.suffix.lower()
            if ext not in AUDIO|NOTES:continue
            dest=root.joinpath(*rel.parts);dest.parent.mkdir(parents=True,exist_ok=True)
            count=0;h=hashlib.sha256()
            with z.open(item) as r,dest.open("xb") as w:
                while chunk:=r.read(65536):
                    count+=len(chunk)
                    if count>item.file_size:raise ValueError("entry size mismatch")
                    h.update(chunk);w.write(chunk)
            if count!=item.file_size:raise ValueError("entry truncated")
            records.append({"path":str(rel),"bytes":count,"sha256":h.hexdigest(),"kind":"audio" if ext in AUDIO else "source_note","approval":False})
    if not any(x["kind"]=="audio" for x in records):raise ValueError("no audio files")
    return records
def acquire(registry,asset,out):
    candidates=json.loads(registry.read_text())["candidates"]
    matches=[x for x in candidates if x["id"]==asset]
    if len(matches)!=1 or matches[0]["license"] not in {"CC0-1.0","CC-BY-3.0"}:raise ValueError("unknown source or license")
    source=matches[0]
    if out.exists():raise ValueError("destination must be new")
    out.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        stage=Path(tmp)/"candidate";stage.mkdir();archive=stage/"source.zip"
        attempts=[]
        for url in [source["archive_url"],*source.get("fallback_urls",[])]:
            url=checked_url(url);n=0
            try:
                with urllib.request.build_opener(Redirect()).open(urllib.request.Request(url,headers={"User-Agent":"ShadowEntryNative/0.1 (asset evaluation)","Accept":"application/zip, application/octet-stream, */*"}),timeout=60) as response,archive.open("xb") as f:
                    final_url=checked_url(response.geturl())
                    content_type=response.headers.get("Content-Type","unknown")
                    while chunk:=response.read(65536):
                        n+=len(chunk)
                        if n>MAX_ARCHIVE:raise ValueError("archive size exceeded")
                        f.write(chunk)
                if not zipfile.is_zipfile(archive):raise zipfile.BadZipFile("not a ZIP; content type "+content_type)
            except (urllib.error.URLError,TimeoutError,zipfile.BadZipFile) as exc:
                attempts.append({"url":url,"error":str(exc),"bytes":n})
                print(json.dumps({"candidate":asset,"attempt":attempts[-1]}),flush=True)
                archive.unlink(missing_ok=True)
                continue
            print(json.dumps({"candidate":asset,"resolved_url":final_url,"bytes":n,"content_type":content_type}),flush=True)
            break
        else:raise RuntimeError("no valid provider archive: "+json.dumps(attempts))
        records=unpack(archive,stage/"contents")
        (stage/"provenance.json").write_text(json.dumps({**source,"status":"quarantine","approval":False,"resolved_url":final_url,"selected_download_url":url,"failed_attempts":attempts,"archive_sha256":sha(archive),"archive_bytes":n,"entries":records,"rights_review":"pending; verify included license notes and per-file attribution before use"},indent=2))
        stage.rename(out)
def main():
    p=argparse.ArgumentParser();p.add_argument("registry",type=Path);p.add_argument("asset");p.add_argument("output",type=Path);a=p.parse_args();acquire(a.registry,a.asset,a.output)
if __name__=="__main__":main()
