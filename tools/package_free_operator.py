#!/usr/bin/env python3
"""Acquire all dependencies of the audited SWAT candidate and package a preview GLB.
This does not modify the production asset or game. Preserve skin, mesh and animation.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import struct
from urllib.parse import quote, unquote
from PIL import Image
from audit_free_operator import fetch, inspect_document

REVISION = "544ea9d7459ce0279a01eb76cea4cdc680efb276"
ROOT = ("https://huggingface.co/datasets/fernandotonon/QtMeshEditor-motion-corpus/"
        "resolve/" + REVISION + "/raw/sketchfab/S.W.A.T._Operator_9e82fabf/")
SCENE_HASH = "891e246a7a399a1cdc62e8fd837dfc4eb026f583140712bcc2ab974f00a67df2"
LIMIT = 384 * 1024 * 1024
TEXTURE_EDGE = 1024


def sha(data):
    return hashlib.sha256(data).hexdigest()


def package(output):
    output.mkdir(parents=True, exist_ok=True)
    sources = {}
    total = 0

    def get(uri):
        nonlocal total
        name = unquote(uri)
        path = PurePosixPath(name)
        if path.is_absolute() or ".." in path.parts or not name or any(c in name for c in ":?#\\"):
            raise ValueError("Unsafe or unsupported dependency URI: " + uri)
        if name not in sources:
            data = fetch(ROOT + quote(name, safe="/"))
            total += len(data)
            if total > LIMIT:
                raise ValueError("Total source budget exceeded")
            sources[name] = {"sha256": sha(data), "bytes": len(data)}
            return data
        raise ValueError("Repeated external dependency needs explicit deduplication: " + name)

    source = get("scene.gltf")
    if sha(source) != SCENE_HASH:
        raise ValueError("Audited scene checksum mismatch")
    doc = json.loads(source)
    metadata = doc["asset"]["extras"]
    if "CC-BY-4.0" not in metadata.get("license", "") or "9e82fabf26194896b5ad4a364d864eab" not in metadata.get("source", ""):
        raise ValueError("Unexpected embedded asset attribution")
    license_bytes = get("license.txt")
    (output / "source-license.txt").write_bytes(license_bytes)
    binary = bytearray()

    def append(data):
        binary.extend(b"\0" * (-len(binary) % 4))
        offset = len(binary)
        binary.extend(data)
        return offset

    # Merge all external geometry buffers; retain original accessor offsets.
    offsets = []
    for buffer in doc.get("buffers", []):
        raw = get(buffer["uri"])
        if len(raw) < buffer["byteLength"]:
            raise ValueError("Truncated geometry buffer")
        offsets.append(append(raw[:buffer["byteLength"]]))
    for view in doc.get("bufferViews", []):
        view["byteOffset"] = offsets[view["buffer"]] + view.get("byteOffset", 0)
        view["buffer"] = 0
    texture_report = []
    image_cache = {}
    for image in doc.get("images", []):
        uri = image.get("uri")
        if not uri:
            raise ValueError("Unexpected embedded source image")
        if uri in image_cache:
            view, mime = image_cache[uri]
        else:
            raw = get(uri)
            with Image.open(io.BytesIO(raw)) as picture:
                before = picture.size
                fmt = picture.format
                if fmt not in ("JPEG", "PNG"):
                    raise ValueError("Unsupported image format: " + str(fmt))
                picture.load()
                picture.thumbnail((TEXTURE_EDGE, TEXTURE_EDGE), Image.Resampling.LANCZOS)
                if picture.size == before:
                    encoded = raw
                else:
                    stream = io.BytesIO()
                    if fmt == "JPEG":
                        picture.convert("RGB").save(stream, format="JPEG", quality=92, subsampling=0)
                    else:
                        picture.save(stream, format="PNG")
                    encoded = stream.getvalue()
                texture_report.append({"uri": uri, "original": list(before), "preview": list(picture.size),
                                       "original_bytes": len(raw), "preview_bytes": len(encoded)})
            mime = "image/jpeg" if fmt == "JPEG" else "image/png"
            view = len(doc.setdefault("bufferViews", []))
            doc["bufferViews"].append({"buffer": 0, "byteOffset": append(encoded), "byteLength": len(encoded)})
            image_cache[uri] = (view, mime)
        image.pop("uri")
        image["bufferView"], image["mimeType"] = view, mime
    doc["buffers"] = [{"byteLength": len(binary)}]
    # Verify every view fits the packed binary.
    for view in doc["bufferViews"]:
        if view["buffer"] != 0 or view.get("byteOffset", 0) + view["byteLength"] > len(binary):
            raise ValueError("Packed buffer view out of bounds")
    original_metadata = dict(metadata)
    metadata["modifications"] = "Shadow Entry candidate preview: external resources packed into GLB; textures capped at 1024 px; original geometry, skin and animation retained."
    payload = json.dumps(doc, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    payload += b" " * (-len(payload) % 4)
    binary.extend(b"\0" * (-len(binary) % 4))
    glb = (struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(payload) + 8 + len(binary))
           + struct.pack("<II", len(payload), 0x4E4F534A) + payload
           + struct.pack("<II", len(binary), 0x004E4942) + binary)
    result = inspect_document(glb, "swat_candidate.glb")
    if result["requires_external_resources"] or not result["rig_candidate"] or result["triangles"] != 106711:
        raise ValueError("Packaged candidate failed identity/rig/resource checks")
    (output / "swat_candidate.glb").write_bytes(glb)
    (output / "manifest.json").write_text(json.dumps({
        "source_revision": REVISION, "source_metadata": original_metadata,
        "corpus_credit": "SpatialNeglect (S.W.A.T. Operator), CC BY 4.0",
        "modifications": metadata["modifications"], "source_files": sources,
        "source_bytes": total, "preview_bytes": len(glb), "preview_sha256": sha(glb),
        "textures": texture_report, "model": result,
        "status": "preview only; not approved for gameplay"
    }, indent=2, ensure_ascii=False), encoding="utf-8")
    print("COMPLETE_CANDIDATE", "source_bytes", total, "preview_bytes", len(glb),
          "images", len(texture_report), "sha256", sha(glb))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    package(parser.parse_args().output)
