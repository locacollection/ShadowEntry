#!/usr/bin/env python3
"""Read-only acquisition audit for a specific CC-BY character candidate.

No downloaded file is executed, imported into the production game, or
published as an OTA. Review the report before retargeting or promotion.
"""
import hashlib
import io
import json
import struct
import urllib.parse
import urllib.request
import zipfile

DATASET = "fernandotonon/QtMeshEditor-motion-corpus"
REVISION = "544ea9d"
MODEL_ID = "9e82fabf26194896b5ad4a364d864eab"
AUTHOR = "SpatialNeglect"
LIMIT = 100 * 1024 * 1024


def fetch(url, limit=LIMIT):
    request = urllib.request.Request(url, headers={"User-Agent": "ShadowEntry-asset-audit/1.0"})
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Asset exceeds audit budget")
    return data


def inspect_document(data, label):
    if data[:4] == b"glTF":
        if len(data) < 20:
            raise ValueError("Truncated GLB")
        magic, version, length, json_size, chunk_type = struct.unpack_from("<4sIIII", data)
        if version != 2 or length != len(data) or chunk_type != 0x4E4F534A or 20 + json_size > length:
            raise ValueError("Invalid GLB header or JSON chunk")
        document = json.loads(data[20:20 + json_size])
    else:
        document = json.loads(data)
    if document.get("asset", {}).get("version") != "2.0":
        raise ValueError("Expected glTF 2.0")
    nodes = document.get("nodes", [])
    accessors = document.get("accessors", [])
    skins = document.get("skins", [])
    primitives = [p for mesh in document.get("meshes", []) for p in mesh.get("primitives", [])]
    skinned = [p for p in primitives if {"JOINTS_0", "WEIGHTS_0"} <= p.get("attributes", {}).keys()]
    triangles = 0
    for p in primitives:
        if p.get("mode", 4) == 4:
            index = p.get("indices", p.get("attributes", {}).get("POSITION"))
            if index is not None:
                triangles += accessors[index]["count"] // 3
    animations = [{"name": a.get("name", ""), "channels": len(a.get("channels", []))} for a in document.get("animations", [])]
    report = {
        "file": label, "triangles": triangles, "meshes": len(document.get("meshes", [])),
        "materials": len(document.get("materials", [])), "images": len(document.get("images", [])),
        "skins": len(skins), "skinned_primitives": len(skinned),
        "joints": sorted({nodes[j].get("name", str(j)) for skin in skins for j in skin.get("joints", [])}),
        "animations": animations,
        "requires_external_resources": any("uri" in v and not v["uri"].startswith("data:") for v in document.get("buffers", []) + document.get("images", [])),
        "asset_metadata": document.get("asset", {}),
    }
    report["rig_candidate"] = bool(skins and skinned and report["joints"])
    print(json.dumps(report, indent=2))
    return report


def main():
    api = f"https://huggingface.co/api/datasets/{DATASET}/revision/{REVISION}"
    info = json.loads(fetch(api, 16 * 1024 * 1024))
    revision = info["sha"]
    base = f"https://huggingface.co/datasets/{DATASET}/resolve/{revision}/"
    attribution = fetch(base + "ATTRIBUTION.md", 2 * 1024 * 1024).decode("utf-8")
    credit = [line for line in attribution.splitlines() if MODEL_ID in line]
    if not credit or not any(AUTHOR.lower() in line.lower() and "CC-BY" in line.upper() for line in credit):
        raise ValueError("Could not independently verify matching per-asset credit")
    print("PINNED_REVISION", revision)
    print("CREDIT", "\n".join(credit))
    files = [s["rfilename"] for s in info.get("siblings", []) if MODEL_ID[:8] in s["rfilename"].lower()]
    print("MATCHING_FILES", json.dumps(files))
    candidates = sorted([f for f in files if f.lower().endswith((".glb", ".gltf", ".zip"))],
                        key=lambda f: (not f.lower().endswith(".glb"), not f.lower().endswith(".gltf"), f))
    if not candidates:
        raise ValueError("No supported candidate archive or model was found")
    reports = []
    for path in candidates[:4]:
        data = fetch(base + urllib.parse.quote(path, safe="/"))
        print("SOURCE", path, "SHA256", hashlib.sha256(data).hexdigest(), "BYTES", len(data))
        if path.lower().endswith(".zip"):
            with zipfile.ZipFile(io.BytesIO(data)) as archive:
                entries = [f for f in archive.infolist() if f.filename.lower().endswith((".glb", ".gltf")) and f.file_size <= LIMIT]
                for entry in entries[:4]:
                    reports.append(inspect_document(archive.read(entry), path + ":" + entry.filename))
        else:
            reports.append(inspect_document(data, path))
    if not any(r["rig_candidate"] for r in reports):
        raise ValueError("No inspected glTF asset contains a skinned rig")
    print("AUDIT PASS: rig candidate found. Retargeting, visual and license provenance review remain required.")


if __name__ == "__main__":
    main()
