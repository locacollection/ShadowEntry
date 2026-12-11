"""Inspect candidate audio archive without assigning production approval."""
import argparse,hashlib,json,math,subprocess
from pathlib import Path
def main():
    p=argparse.ArgumentParser()
    p.add_argument("candidate",type=Path)
    p.add_argument("report",type=Path)
    a=p.parse_args()
    root=(a.candidate/"contents").resolve()
    manifest=json.loads((a.candidate/"provenance.json").read_text())
    if manifest["approval"] or manifest["status"]!="quarantine":
        raise ValueError("expected quarantined candidate")
    if hashlib.sha256((a.candidate/"source.zip").read_bytes()).hexdigest()!=manifest["archive_sha256"]:
        raise ValueError("archive hash mismatch")
    records=[];notes=[]
    for entry in manifest["entries"]:
        path=(root/entry["path"]).resolve()
        if not path.is_relative_to(root) or not path.is_file() or path.stat().st_size!=entry["bytes"]:
            raise ValueError("missing or unsafe entry")
        if hashlib.sha256(path.read_bytes()).hexdigest()!=entry["sha256"] or entry["approval"]:
            raise ValueError("entry hash or approval mismatch")
        if entry["kind"]=="source_note":
            notes.append(entry["path"]);continue
        raw=subprocess.run(["ffprobe","-v","error","-show_streams","-show_format","-of","json",str(path)],capture_output=True,text=True,check=True,timeout=20)
        data=json.loads(raw.stdout);streams=data["streams"]
        if len(streams)!=1 or streams[0]["codec_type"]!="audio":
            raise ValueError("expected one audio stream: "+entry["path"])
        s=streams[0];duration=float(data["format"]["duration"])
        if not math.isfinite(duration) or not 0<duration<=120 or not 1<=int(s["channels"])<=2 or not 8000<=int(s["sample_rate"])<=192000:
            raise ValueError("unsupported audio metadata: "+entry["path"])
        records.append({"path":entry["path"],"sha256":entry["sha256"],"codec":s["codec_name"],"duration_s":duration,"sample_rate_hz":int(s["sample_rate"]),"channels":int(s["channels"]),"approval":False})
    if not records:raise ValueError("no audio candidates")
    if manifest.get("requires_per_file_attribution") and not notes:
        raise ValueError("required attribution notes missing")
    a.report.write_text(json.dumps({"id":manifest["id"],"license":manifest["license"],"archive_sha256":manifest["archive_sha256"],"status":"candidate","approval":False,"audio_count":len(records),"source_notes":notes,"audio":records,"rights_review":"pending manual per-file license and source note inspection","listening_review":"pending"},indent=2))
if __name__=="__main__":main()
