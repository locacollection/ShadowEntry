"""Build only a bounded, verified developer-preview payload from current CI candidates."""
import hashlib
import json
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

work, output = map(Path, sys.argv[1:])
files = set()
def add(rel):
    p = work / rel
    if not p.is_file() or not p.stat().st_size:
        raise RuntimeError(f"Missing preview input: {rel}")
    files.add(rel)
def read(rel):
    add(rel)
    return json.loads((work / rel).read_text())
def verified(rel, digest):
    add(rel)
    if hashlib.sha256((work / rel).read_bytes()).hexdigest() != digest:
        raise RuntimeError(f"Digest mismatch: {rel}")
def model(folder, name, digest, validation=None):
    verified(f"{folder}/{name}.glb", digest)
    checks = read(f"{folder}/{validation or name+'-validation.json'}")
    if checks["issues"]["numErrors"] != 0:
        raise RuntimeError(f"Invalid GLB: {name}")

for name in ("wood_floor", "plaster_grey_04"):
    folder = f"bedroom-sources/{name}"
    report = read(f"{folder}/manifest.json")
    assert report["license"] == "CC0-1.0" and report["approval"] is False
    for filename in ("albedo.jpg", "normal_gl.jpg", "roughness.jpg", "ao.jpg", "metallic.jpg"):
        if filename in report["files"]:
            verified(f"{folder}/{filename}", report["files"][filename]["sha256"])
        elif filename in ("albedo.jpg", "normal_gl.jpg", "roughness.jpg"):
            raise RuntimeError(f"Missing material texture: {filename}")
folder = "bedroom-review"
room = read(f"{folder}/room_report.json")
assert room["approval"] is False
for asset in room["assets"]:
    model(folder, asset["id"], asset["sha256"])
for palette in ("navy", "charcoal"):
    folder = "appearance-" + palette
    report = read(f"{folder}/clothed_report.json")
    assert report["approval"] is False
    model(folder, "clothed_candidate", report["sha256"], "validation.json")
folder = "assembly-kit"
kit = read(f"{folder}/kit_report.json")
assert kit["approval"] is False
for palette in ("navy", "charcoal"):
    for component in ("helmet", "vest"):
        model(folder, component + "_" + palette, kit["variants"][palette][component])
folder = "retarget-review"
motion = read(f"{folder}/retarget_report.json")
quality = read(f"{folder}/locomotion_quality_report.json")
assert motion["approval"] is quality["approval"] is False
for name in ("idle", "walk_forward", "crouch_idle", "crouch_walk"):
    row, = (r for r in motion["clips"] if r["id"] == name)
    score, = (r for r in quality["clips"] if r["id"] == name)
    assert score["status"] == "calibration_candidate" and not score["reasons"]
    model(folder, name, row["sha256"])
folder = "directional-retarget"
motion = read(f"{folder}/retarget_report.json")
quality = read(f"{folder}/directional_quality_report.json")
assert motion["approval"] is quality["approval"] is False and motion["source_family"] == "100STYLE"
for name in ("walk_forward_mocap", "walk_left", "walk_right"):
    row, = (r for r in motion["clips"] if r["id"] == name)
    score, = (r for r in quality["clips"] if r["id"] == name)
    assert score["status"] == "calibration_candidate" and not score["reasons"]
    assert row["source_license"] == "CC-BY-4.0" and row["source_credit"] == "The 100STYLE Dataset - Ian Mason"
    model(folder, name, row["sha256"])
# Pinned genuine source alternative, independently selected by PR #234.
folder = "backward-retarget"
motion = read(f"{folder}/retarget_report.json")
quality = read(f"{folder}/backward_quality_report.json")
comparison = read(f"{folder}/backward_contact_report.json")
assert motion["approval"] is quality["approval"] is comparison["approval"] is False
assert motion["source_family"] == "100STYLE_backward_review"
name = "walk_back_alt_1"
row, = (r for r in motion["clips"] if r["id"] == name)
score, = (r for r in quality["clips"] if r["id"] == name)
review, = (r for r in comparison["candidates"] if r["id"] == name)
assert row["source_window_frames"] == [3075,3112] and row["source_recording"] == "Neutral_BW"
assert row["source_license"] == "CC-BY-4.0" and row["source_credit"] == "The 100STYLE Dataset - Ian Mason"
assert score["status"] == "calibration_candidate" and not score["reasons"]
assert review["approval"] is False and review["passing"] == 3 and len(review["directions"]) == 3
assert all(v["corrected"]["status"]=="calibration_candidate" and not v["corrected"]["reasons"] for v in review["directions"].values())
model(folder, name, row["sha256"])
print("V2_BACKWARD_PREVIEW_SELECTION", name, row["source_window_frames"], row["sha256"])
total = sum((work / f).stat().st_size for f in files)
if len(files)>100 or total>350*1024*1024:
    raise RuntimeError("Preview payload exceeds bounded mobile staging budget")
output.parent.mkdir(parents=True, exist_ok=True)
with ZipFile(output, "w", compression=ZIP_DEFLATED, compresslevel=3) as archive:
    for rel in sorted(files):
        archive.write(work / rel, rel)
print(f"V2_PREVIEW_PAYLOAD files={len(files)} raw_bytes={total} zip_bytes={output.stat().st_size}")
