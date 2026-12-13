"""Verify quarantined Poly Haven bundles before Blender loads any file."""
import hashlib
import json
from pathlib import Path

def verify_bundle(directory, asset, kind):
    directory=Path(directory)
    manifest=json.loads((directory/"manifest.json").read_text())
    if any(manifest.get(k)!=v for k,v in {"schema":1,"status":"candidate","approval":False,"provider":"Poly Haven","license":"CC0-1.0","asset_id":asset,"kind":kind}.items()):
        raise ValueError("Source identity or licence mismatch")
    if not manifest.get("authors") or manifest.get("source_url")!="https://polyhaven.com/a/"+asset or manifest.get("license_url")!="https://polyhaven.com/license":
        raise ValueError("Missing provenance")
    files=manifest["files"]
    if not isinstance(files,dict) or not files:
        raise ValueError("Missing source files")
    for name,record in files.items():
        target=directory/name
        if target.is_symlink() or not target.is_file() or not target.resolve().is_relative_to(directory.resolve()):
            raise ValueError("Invalid source path "+name)
        with target.open("rb") as f:
            digest=hashlib.file_digest(f,"sha256").hexdigest()
        if digest!=record["sha256"] or target.stat().st_size!=record["bytes"]:
            raise ValueError("Source file integrity mismatch "+name)
    if {p.relative_to(directory).as_posix() for p in directory.rglob("*") if p.is_file()}!=set(files)|{"manifest.json"}:
        raise ValueError("Undeclared source files")
    if kind=="material" and not {"albedo.jpg","normal_gl.jpg","roughness.jpg"}<=set(files):
        raise ValueError("Missing required material maps")
    if kind=="model" and manifest.get("root") not in files:
        raise ValueError("Missing model root")
    return manifest
