"""Bounded intake of selected CC0 system garment assets. No archive execution."""
import argparse,hashlib,json,stat,urllib.request,zipfile
from pathlib import Path,PurePosixPath
URL="https://files2.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip"
LIMIT=340*1024*1024
SELECT=("male_worksuit01","shoes05")
EXT={".obj",".mhclo",".mhmat",".png",".jpg",".jpeg",".mhw",".txt"}

def acquire(archive,output):
    archive=Path(archive); output=Path(output)
    if not archive.exists():
        archive.parent.mkdir(parents=True,exist_ok=True)
        tmp=archive.with_suffix(".partial")
        try:
            with urllib.request.urlopen(urllib.request.Request(URL,headers={"User-Agent":"ShadowEntryV2 garment review"}),timeout=60) as response,tmp.open("wb") as f:
                count=0
                while chunk:=response.read(1024*1024):
                    count+=len(chunk)
                    if count>LIMIT: raise ValueError("System pack exceeds budget")
                    f.write(chunk)
            tmp.rename(archive)
        finally:
            tmp.unlink(missing_ok=True)
    if archive.stat().st_size>LIMIT: raise ValueError("Archive budget")
    # Observed identical source pack digest in both independently completed #204 acquisitions.
    with archive.open("rb") as f:
        digest=hashlib.file_digest(f,"sha256").hexdigest()
    if digest!="b542127a8e25547c7c29c19f2d1d2adb9a664c80396ecd694095dbc8028a0107":
        raise ValueError("System asset pack changed; review and repin before fitting")
    output.mkdir(parents=True,exist_ok=False)
    manifest={"schema":1,"license":"CC0-1.0","source":URL,"source_listing":"https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html","archive_sha256":digest,"status":"candidate","approval":False,"assets":{}}
    with zipfile.ZipFile(archive) as z:
        for name in SELECT:
            target=output/name;target.mkdir()
            records={}; total=0
            for member in z.infolist():
                p=PurePosixPath(member.filename)
                if member.is_dir() or name not in p.parts or p.suffix.lower() not in EXT: continue
                if p.is_absolute() or ".." in p.parts or "\\" in member.filename or stat.S_ISLNK(member.external_attr>>16):
                    raise ValueError("Unsafe source archive member")
                if p.name in records or member.file_size>32*1024*1024:
                    raise ValueError("Ambiguous or oversized garment member")
                total+=member.file_size
                if total>80*1024*1024: raise ValueError("Garment budget")
                data=z.read(member)
                (target/p.name).write_bytes(data)
                records[p.name]=hashlib.sha256(data).hexdigest()
            if len(list(target.glob("*.mhclo")))!=1 or len(list(target.glob("*.obj")))!=1:
                raise ValueError("Missing or ambiguous source garment "+name)
            manifest["assets"][name]=records
    (output/"manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print("V2_GARMENT_SOURCES",manifest["archive_sha256"],list(manifest["assets"]))

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("archive",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args();acquire(a.archive,a.output)
