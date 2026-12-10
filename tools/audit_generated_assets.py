#!/usr/bin/env python3
"""Inspect local GLB structure and manifest checksums, without changing models."""
import hashlib, json, pathlib, struct
ROOT = pathlib.Path(__file__).resolve().parents[1] / "assets/environment/generated"
manifest = json.loads((ROOT / "manifest.json").read_text())
for record in manifest:
    path = ROOT / pathlib.Path(record["asset"]).name
    data = path.read_bytes()
    assert len(data) == record["size"], f"{path.name}: size mismatch"
    assert hashlib.sha256(data).hexdigest() == record["sha256"], f"{path.name}: checksum mismatch"
    magic, version, length = struct.unpack_from("<4sII", data)
    assert magic == b"glTF" and version == 2 and length == len(data), f"{path.name}: invalid header"
    chunk_size, chunk_type = struct.unpack_from("<I4s", data, 12)
    assert chunk_type == b"JSON" and 20 + chunk_size <= len(data), f"{path.name}: invalid JSON chunk"
    doc = json.loads(data[20:20+chunk_size])
    accessors = doc.get("accessors", [])
    primitives = [p for m in doc.get("meshes", []) for p in m.get("primitives", [])]
    vertices = sum(accessors[p["attributes"]["POSITION"]]["count"] for p in primitives)
    triangles = sum((accessors[p["indices"]]["count"] if "indices" in p else accessors[p["attributes"]["POSITION"]]["count"])//3 for p in primitives if p.get("mode",4)==4)
    print(json.dumps({"asset": path.name, "bytes": len(data), "vertex_instances": vertices, "triangles": triangles, "materials": len(doc.get("materials", [])), "images": len(doc.get("images", [])), "local_position_bounds": [{"min":accessors[p["attributes"]["POSITION"]].get("min"),"max":accessors[p["attributes"]["POSITION"]].get("max")} for p in primitives]}))
print("All manifest files passed checksum and GLB header checks.")
