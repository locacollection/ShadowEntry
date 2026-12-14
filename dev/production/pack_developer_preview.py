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
def verify_arm_alignment(report):
    for row in report["clips"]:
        evidence=row["arm_alignment"]
        assert evidence["approval"] is False and evidence["method"]=="source_segment_direction_v1"
        assert evidence["samples"]==4*row["frames"] and .995<=evidence["minimum_dot"]<=1.000001

def model(folder, name, digest, validation=None):
    verified(f"{folder}/{name}.glb", digest)
    checks = read(f"{folder}/{validation or name+'-validation.json'}")
    if checks["issues"]["numErrors"] != 0:
        raise RuntimeError(f"Invalid GLB: {name}")

for name in ("wood_floor", "plaster_grey_04", "rough_linen", "concrete_pavement"):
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
folder = "interior-review"
interior = read(f"{folder}/interior_report.json")
assert interior["approval"] is False and {r["id"] for r in interior["assets"]}=={"sofa_03","modern_coffee_table_01"}
for asset in interior["assets"]:
    model(folder, asset["id"], asset["sha256"])
for palette in ("navy", "charcoal"):
    folder = "appearance-" + palette
    report = read(f"{folder}/clothed_report.json")
    assert report["approval"] is False
    model(folder, "clothed_candidate", report["sha256"], "validation.json")
folder = "assembly-kit"
kit = read(f"{folder}/kit_report.json")
assert kit["approval"] is False and kit["visual_revision"]=="G3_layered_matte_kit"
for palette in ("navy", "charcoal"):
    for component in ("helmet", "vest"):
        model(folder, component + "_" + palette, kit["variants"][palette][component])
folder = "retarget-review"
motion = read(f"{folder}/retarget_report.json")
verify_arm_alignment(motion)
quality = read(f"{folder}/locomotion_quality_report.json")
assert motion["approval"] is quality["approval"] is False
for name in ("idle", "walk_forward", "crouch_idle", "crouch_walk"):
    row, = (r for r in motion["clips"] if r["id"] == name)
    score, = (r for r in quality["clips"] if r["id"] == name)
    assert score["status"] == "calibration_candidate" and not score["reasons"]
    model(folder, name, row["sha256"])
folder = "directional-retarget"
motion = read(f"{folder}/retarget_report.json")
verify_arm_alignment(motion)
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
verify_arm_alignment(motion)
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
# Moderate crouch is independently qualified; do not package partial libraries.
folder = "crouch-retarget"
inputs = read(f"{folder}/crouch_blend_inputs.json")
review = read(f"{folder}/crouch_blend_report.json")
assert inputs["approval"] is review["approval"] is False
assert inputs["family"] == review["family"] == "moderate_crouch"
assert inputs["schema"] == review["schema"] == 1 and review["passing"] == 8
assert len(inputs["clips"]) == 4 and len(review["profiles"]) == len(review["directions"]) == 8
expected = {"crouch_forward_mocap", "crouch_back_mocap_alt_1", "crouch_left_mocap_alt_2", "crouch_right_mocap_alt_1"}
assert {r["id"] for r in inputs["clips"]} == expected
identities = {r["id"]: {"source_id": r["id"], "sha256": r["sha256"]} for r in inputs["clips"]}
assert review["source_clips"] == identities
assert all(r["status"] == "calibration_candidate" for r in review["directions"])
for row in inputs["clips"]:
    assert row["approval"] is False and row["source_license"] == "CC-BY-4.0" and row["source_credit"] == "The 100STYLE Dataset - Ian Mason"
    model(folder, row["id"], row["sha256"])
for profile in review["profiles"]:
    assert profile["approval"] is False and len(profile["replay"]) == 2
    assert {r["actor"] for r in profile["replay"]} == {0,1}
    assert all(r["status"] == "calibration_candidate" for r in profile["replay"])
folder = "moderate-idle-retarget"
idle = read(f"{folder}/moderate_idle_quality.json")
transition = read(f"{folder}/moderate_transition_report.json")
assert idle["approval"] is transition["approval"] is False
assert idle["status"] == "calibration_candidate" and not idle["reasons"]
assert idle["id"] == "crouch_idle_moderate" and idle["source_license"] == "CC0-1.0"
assert inputs["target_sha256"] == idle["target_sha256"]
assert transition["idle_sha256"] == idle["sha256"] and transition["source_clips"] == identities
assert transition["passing"] == len(transition["results"]) == 16
assert len({(r["actor"], r["direction"]) for r in transition["results"]}) == 16
assert all(r["status"] == "calibration_candidate" and r["floor_guard_enabled"] is True for r in transition["results"])
model(folder, idle["id"], idle["sha256"])
print("V2_MODERATE_PREVIEW_SELECTION directions=8 transitions=16 approved=0")
total = sum((work / f).stat().st_size for f in files)
if len(files)>100 or total>350*1024*1024:
    raise RuntimeError("Preview payload exceeds bounded mobile staging budget")
output.parent.mkdir(parents=True, exist_ok=True)
with ZipFile(output, "w", compression=ZIP_DEFLATED, compresslevel=3) as archive:
    for rel in sorted(files):
        archive.write(work / rel, rel)
print(f"V2_PREVIEW_PAYLOAD files={len(files)} raw_bytes={total} zip_bytes={output.stat().st_size}")
