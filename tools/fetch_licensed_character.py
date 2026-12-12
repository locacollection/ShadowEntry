#!/usr/bin/env python3
"""Download independently licensed, pinned artist-authored character resources."""
import hashlib
import importlib.util
import json
import pathlib
import struct
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/characters/licensed"
PIN = "130ac2a5c856401ec36e7d35afcfefe40c5801f4"
BASE = f"https://raw.githubusercontent.com/cktang88/3d-fps/{PIN}/public/assets/models/characters/"
SOURCE = "https://github.com/cktang88/3d-fps/blob/" + PIN + "/README.md"
MODEL = ("soldier.glb", "b00ed33108f2579880c82cd27d10f9237ff3a219")
CREDITS = """Character: FREE [Military Soldier] RIGGED by BAMEN, CC BY 4.0.
https://sketchfab.com/3d-models/free-military-soldier-rigged-e9c56308a67d4a3db62e914fafa4d198
Animation: Quaternius Universal Animation Library 1 and 2, CC0.
https://quaternius.com/
Motion capture: 100STYLE by Ian Mason, Sebastian Starke and Taku Komura, CC BY 4.0.
https://zenodo.org/records/8127870
Retargeted and processed asset via 3d-fps, source revision:
""" + SOURCE + """
License: https://creativecommons.org/licenses/by/4.0/
Shadow Entry normalizes the mixed-unit armature, inverse bind matrices and animation tracks, and adapts scale, orientation, shading and playback.
"""

def normalize(data):
    # The Phase 0 bedroom lab loads this file by absolute path, without
    # putting the game's tools directory on sys.path. Resolve its sibling
    # explicitly so standalone and embedded use the same implementation.
    path = pathlib.Path(__file__).resolve().with_name("normalize_soldier_rig.py")
    spec = importlib.util.spec_from_file_location("shadow_entry_meter_normalizer", path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load rig normalizer: {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.normalize(data)

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    name, expected = MODEL
    req = urllib.request.Request(BASE + name, headers={"User-Agent": "ShadowEntry-AssetBuild/1.1"})
    with urllib.request.urlopen(req, timeout=90) as response:
        data = response.read(16 * 1024 * 1024 + 1)
    if len(data) > 16 * 1024 * 1024:
        raise ValueError("Character asset exceeds download budget")
    git_hash = hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()
    if git_hash != expected:
        raise ValueError("Pinned character blob hash mismatch")
    magic, version, size, json_size, kind = struct.unpack_from("<4sIIII", data)
    if magic != b"glTF" or version != 2 or size != len(data) or kind != 0x4e4f534a:
        raise ValueError("Invalid GLB")
    gltf = json.loads(data[20:20+json_size])
    names = [a.get("name", "") for a in gltf.get("animations", [])]
    if not gltf.get("skins") or not all(any(n.startswith(prefix) for n in names) for prefix in ("ready_idle", "mocap_walk_F", "mocap_walk_B", "mocap_walk_L", "mocap_walk_R")):
        raise ValueError("Character is missing skeletal locomotion")
    (OUT / name).write_bytes(normalize(data))
    (OUT / "CREDITS.txt").write_text(CREDITS, encoding="utf-8")
    print(f"Validated licensed rig: {len(data)} bytes, {len(names)} clips")

if __name__ == "__main__":
    main()
