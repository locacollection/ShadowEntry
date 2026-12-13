"""Acquire only the ten required original CC0 garment files.

The archived original source remains recorded. A pinned mirror must match
both the independently recorded original-pack SHA-256 and its Git blob.
No third-party code is executed.
"""
import argparse,hashlib,json,subprocess,tempfile,shutil
from pathlib import Path

HERE=Path(__file__).resolve().parent
LIMIT=32*1024*1024
LOCK=json.loads((HERE/"garment_source_lock.json").read_text())

def verify(path,record):
    if not path.is_file() or path.stat().st_size>LIMIT:
        raise ValueError("Missing or oversized source file: "+path.name)
    data=path.read_bytes()
    sha=hashlib.sha256(data).hexdigest()
    blob=hashlib.sha1(b"blob "+str(len(data)).encode()+b"\0"+data).hexdigest()
    if sha!=record["sha256"] or blob!=record["git_blob"]:
        raise ValueError("Source file does not match both integrity locks: "+path.name+" sha256="+sha+" blob="+blob)
    return sha

def acquire(cache,output):
    cache=Path(cache);output=Path(output)
    if output.exists(): raise ValueError("Output already exists")
    cache.mkdir(parents=True,exist_ok=True)
    output.parent.mkdir(parents=True,exist_ok=True)
    mirror=LOCK["mirror"]
    base="https://raw.githubusercontent.com/"+mirror["repo"]+"/"+mirror["commit"]+"/"+mirror["base_path"]
    manifest={"schema":1,"license":LOCK["license"],"source":LOCK["original_source"],"source_listing":"https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html","archive_sha256":LOCK["original_archive_sha256"],"archive_downloaded":False,"retrieval":"pinned_individual_files","mirror_commit":mirror["commit"],"hash_reference":LOCK["hash_reference"],"status":"candidate","approval":False,"assets":{}}
    with tempfile.TemporaryDirectory(dir=output.parent,prefix="garment-staging-") as stage:
        staging=Path(stage)/"sources";staging.mkdir()
        for name,files in LOCK["assets"].items():
            if Path(name).name!=name: raise ValueError("Invalid asset name")
            target=staging/name;target.mkdir()
            cached=cache/name;cached.mkdir(exist_ok=True)
            records={}
            for filename,record in files.items():
                if Path(filename).name!=filename: raise ValueError("Invalid filename")
                file=cached/filename
                if file.exists():
                    try: verify(file,record)
                    except ValueError: file.unlink()
                if not file.exists():
                    tmp=file.with_suffix(file.suffix+".partial")
                    try:
                        print("GARMENT_FILE downloading",name+"/"+filename,flush=True)
                        subprocess.run(["curl","--fail","--location","--proto","=https","--proto-redir","=https","--connect-timeout","10","--max-time","45","--speed-time","15","--speed-limit","1024","--max-filesize",str(LIMIT),"--silent","--show-error","--output",str(tmp),base+"/"+name+"/"+filename],check=True,timeout=50)
                        verify(tmp,record)
                        tmp.replace(file)
                    finally: tmp.unlink(missing_ok=True)
                records[filename]=verify(file,record)
                shutil.copyfile(file,target/filename)
                print("GARMENT_FILE verified",filename,file.stat().st_size,flush=True)
            manifest["assets"][name]=records
        (staging/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
        staging.replace(output)
    print("V2_GARMENT_SOURCES",manifest["archive_sha256"],list(manifest["assets"]), "individual files",flush=True)

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("cache",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args();acquire(a.cache,a.output)
