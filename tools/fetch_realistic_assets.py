#!/usr/bin/env python3
"""Fetch original CC0 glTF assets for Shadow Entry before Godot import.
Powered by Poly Haven. Offline at game runtime; no generated model geometry.
"""
import hashlib
import json
import pathlib
import tempfile
import shutil
import urllib.request
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/environment/realistic"
ASSETS = {
    "sofa": "Sofa_01",
    "dining_table": "wooden_table_02",
    "coffee_table": "modern_coffee_table_02",
    "chair": "dining_chair_02",
    "cabinet": "drawer_cabinet",
    "outdoor_shrub": "shrub_02",
    "outdoor_tree": "quiver_tree_01",
    "outdoor_bench": "painted_wooden_bench",
    "bed": "vintage_day_bed",
    "electric_stove": "electric_stove",
    "nightstand": "painted_wooden_nightstand",
    "cutting_board": "wooden_cutting_board",
    "television": "television_02",
    "alarm_clock": "alarm_clock_01",
    "tea_set": "tea_set_01",
}
TERRAIN = {"asphalt": "asphalt_01", "grass": "sparse_grass",
           "interior_wood": "wood_floor", "interior_tile": "floor_tiles_06",
           "interior_plaster": "grey_plaster_03", "interior_carpet": "dirty_carpet",
           "furniture_cotton": "cotton_jersey", "furniture_linen": "rough_linen"}
ROOM_TRIAL_ROOT_SHA256 = {
    "bed": "fb255992b6e651de9709b17c083a14b405e99cbc26774b31bf252e38cf9287fb",
    "cabinet": "899581e6a041644139a138f909c6ba001684cc55b5d1702e08f01094e20d0617",
    "nightstand": "fbdc51ee41f2ee2dc7c455cd6f8321ff14e80c7a7d1e7736b194ca0b3e48b304",
    "alarm_clock": "ca16e83e334e28f8eaf2bf1fbf8ce043b7e4fe5d0e171d01a264b12f5f42a78c"
}
AGENT = "ShadowEntry-AssetBuild/1.5"
MAX_FILE = 64 * 1024 * 1024

def request(url):
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme != "https" or parsed.hostname not in {"api.polyhaven.com", "dl.polyhaven.org", "dl.polyhaven.com"}:
        raise ValueError("Unexpected asset host: " + url)
    req = urllib.request.Request(url, headers={"User-Agent": AGENT})
    with urllib.request.urlopen(req, timeout=90) as response:
        data = response.read(MAX_FILE + 1)
    if len(data) > MAX_FILE:
        raise ValueError("Asset exceeds per-file budget: " + url)
    return data

def fetch(record):
    data = request(record["url"])
    expected = record.get("md5")
    size = record.get("size")
    if isinstance(size, int) and len(data) != size:
        raise ValueError("Asset size mismatch: " + record["url"])
    if expected and hashlib.md5(data).hexdigest().lower() != expected.lower():
        raise ValueError("Asset hash mismatch: " + record["url"])
    return data

def target_path(root, relative):
    p = pathlib.PurePosixPath(urllib.parse.unquote(relative))
    if p.is_absolute() or ".." in p.parts or "\\" in relative or not p.parts or ":" in relative:
        raise ValueError("Unsafe asset path: " + relative)
    return root.joinpath(*p.parts)

def download_asset(key, asset_id, directory):
    files = json.loads(request("https://api.polyhaven.com/files/" + urllib.parse.quote(asset_id, safe="")))
    record = files["gltf"]["1k"]["gltf"]
    data = fetch(record)
    if key in ROOM_TRIAL_ROOT_SHA256 and hashlib.sha256(data).hexdigest() != ROOM_TRIAL_ROOT_SHA256[key]:
        raise ValueError("Reviewed bedroom source changed: " + key)
    gltf = json.loads(data)
    (directory / "model.gltf").write_bytes(data)
    includes = record.get("include", record.get("includes", {}))
    references = [x["uri"] for section in ("buffers", "images") for x in gltf.get(section, []) if "uri" in x and not x["uri"].startswith("data:")]
    for name in sorted(set(references)):
        source = includes.get(name) or includes.get(urllib.parse.unquote(name))
        if not isinstance(source, dict):
            raise ValueError(f"{asset_id}: missing dependency metadata for {name}")
        path = target_path(directory, name)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(fetch(source))
    if not gltf.get("meshes"):
        raise ValueError(asset_id + ": no meshes")
    return {"id": key, "source": "https://polyhaven.com/a/" + asset_id, "license": "CC0-1.0", "resolution": "1k", "sha256": hashlib.sha256(data).hexdigest()}

def download_terrain(directory):
    records = []
    directory.mkdir()
    for key, asset_id in TERRAIN.items():
        files = json.loads(request("https://api.polyhaven.com/files/" + urllib.parse.quote(asset_id, safe="")))
        # API map labels differ from the downloaded filename suffixes.
        for channel, api_names in {"diff": ("Diffuse", "diff", "diffuse"), "nor_gl": ("nor_gl",), "rough": ("Rough", "rough", "roughness")}.items():
            normalized = {name.casefold(): value for name, value in files.items()}
            record = next((normalized[name.casefold()].get("1k", {}).get("jpg") for name in api_names if isinstance(normalized.get(name.casefold()), dict) and normalized[name.casefold()].get("1k", {}).get("jpg")), None)
            if not isinstance(record, dict) or "url" not in record:
                raise ValueError(f"{asset_id}: missing 1k JPG {channel}; available API labels: {sorted(files)}")
            if not isinstance(record.get("size"), int) or not record.get("md5"):
                raise ValueError(f"{asset_id}: missing provider size/hash for {channel}")
            data = fetch(record)
            (directory / f"{key}_{channel}.jpg").write_bytes(data)
            records.append({"id": key, "channel": channel, "source": "https://polyhaven.com/a/" + asset_id, "license": "CC0-1.0", "sha256": hashlib.sha256(data).hexdigest()})
        print("Downloaded terrain:", key, flush=True)
    return records

def main():
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="shadow-entry-art-", dir=OUT.parent) as temp:
        stage = pathlib.Path(temp)
        records = []
        for key, asset_id in ASSETS.items():
            directory = stage / key
            directory.mkdir()
            records.append(download_asset(key, asset_id, directory))
            print("Downloaded and validated:", key, flush=True)
        records.extend(download_terrain(stage / "terrain"))
        (stage / "SOURCES.json").write_text(json.dumps(records, indent=2) + "\n")
        OUT.mkdir(exist_ok=True)
        for key in [*ASSETS, "terrain"]:
            if (OUT / key).exists():
                shutil.rmtree(OUT / key)
            shutil.move(str(stage / key), str(OUT / key))
        shutil.copyfile(stage / "SOURCES.json", OUT / "SOURCES.json")
    print("Powered by Poly Haven; original CC0 assets prepared.")

if __name__ == "__main__":
    main()
