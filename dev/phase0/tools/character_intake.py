"""Quarantine a locally acquired candidate GLB with license provenance; never approve."""
import argparse,hashlib,json,shutil,struct
from pathlib import Path
def main():
    p=argparse.ArgumentParser();p.add_argument("registry",type=Path);p.add_argument("candidate");p.add_argument("glb",type=Path);p.add_argument("output",type=Path);a=p.parse_args()
    candidates=json.loads(a.registry.read_text())["candidates"]
    matches=[c for c in candidates if c["id"]==a.candidate and c["license"]=="CC0-1.0"]
    if len(matches)!=1:raise ValueError("unknown or unapproved source")
    if a.glb.suffix.lower()!=".glb" or not 20<=a.glb.stat().st_size<=100*1024*1024:raise ValueError("expected bounded GLB")
    raw=a.glb.read_bytes();magic,version,length=struct.unpack_from("<4sII",raw)
    if magic!=b"glTF" or version!=2 or length!=len(raw):raise ValueError("invalid GLB")
    n,tag=struct.unpack_from("<I4s",raw,12)
    if tag!=b"JSON" or 20+n>len(raw):raise ValueError("invalid JSON chunk")
    doc=json.loads(raw[20:20+n])
    if any("uri" in b for b in doc.get("buffers",[])) or any("uri" in i for i in doc.get("images",[])):raise ValueError("external dependencies not accepted; bundle locally first")
    a.output.mkdir(parents=True,exist_ok=False);target=a.output/"candidate.glb";target.write_bytes(raw)
    report={**matches[0],"status":"quarantine","approval":False,"original_filename":a.glb.name,"sha256":hashlib.sha256(raw).hexdigest(),"bytes":len(raw),"skins":len(doc.get("skins",[])),"animations":[x.get("name","") for x in doc.get("animations",[])],"note":"Source association asserted by operator, not authenticated by this tool; verify original archive and rights before approval."}
    (a.output/"provenance.json").write_text(json.dumps(report,indent=2))
if __name__=="__main__":main()
