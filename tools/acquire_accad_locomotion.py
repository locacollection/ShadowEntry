#!/usr/bin/env python3
"""Acquire and inspect independent human mocap takes for a replacement gait.

Do not install into gameplay. Source archives are downloaded from the
university's own published links, never from DK2 or the previous donor rig.
"""
import argparse
import hashlib
import io
import json
import math
from pathlib import Path, PurePosixPath
import re
import urllib.request
import zipfile

SOURCE = "https://accad.osu.edu/research/motion-lab/mocap-system-and-data"
ARCHIVES = {
    "male1": "https://accad.osu.edu/sites/accad.osu.edu/files/Male1_bvh.zip",
    "male2": "https://accad.osu.edu/sites/accad.osu.edu/files/Male2_bvh.zip",
}
CREDIT = "Open Motion Project by ACCAD / The Ohio State University"
LICENSE = "https://creativecommons.org/licenses/by/3.0/"
LIMIT = 192 * 1024 * 1024
TAKE_LIMIT = 32 * 1024 * 1024


def sha(data):
    return hashlib.sha256(data).hexdigest()


def download(url, maximum):
    request = urllib.request.Request(url, headers={"User-Agent": "ShadowEntry-mocap-acquisition/1.0"})
    with urllib.request.urlopen(request, timeout=90) as response:
        data = response.read(maximum + 1)
    if len(data) > maximum:
        raise ValueError("Download exceeds size budget")
    return data


def classify(name):
    """Candidate labels only, not verified loop boundaries or gait quality."""
    stem = PurePosixPath(name).stem.lower()
    stem = re.sub(r"[^a-z0-9]+", " ", stem)
    if re.search(r"\b(run|running|jog|jump|leap|hop|skip|box|dance|kick|punch)\b", stem):
        return None
    if re.search(r"\b(side\s*step|sidestep|strafe|sidewalk|sideways)\b", stem):
        if "left" in stem:
            return "strafe_l"
        if "right" in stem:
            return "strafe_r"
        return "side_unspecified"
    if not re.search(r"walk", stem):
        return None
    if re.search(r"\b(turn|turnaround|stop|stand|crouch|start|change)\b", stem):
        return "transition"
    if re.search(r"backward|backwards|walk\s*back|back\s*walk", stem):
        return "walk_b"
    return "walk"


def parse_take(data):
    # Strict frame and channel inventory. BVH stores per-joint rotation
    # channel order; preserve it instead of assuming XYZ Euler rotation.
    source = data.decode("utf-8-sig", errors="strict")
    hierarchy, separator, motion = source.partition("MOTION")
    if not separator or not hierarchy.lstrip().startswith("HIERARCHY"):
        raise ValueError("Missing BVH hierarchy or motion section")
    joint_names = re.findall(r"\b(?:ROOT|JOINT)\s+([^\s{}]+)", hierarchy)
    groups = re.findall(r"\bCHANNELS\s+(\d+)\s+([^\r\n{}]+)", hierarchy)
    channels = []
    for count, names in groups:
        values = names.split()
        if int(count) != len(values) or not all(re.fullmatch(r"[XYZ](position|rotation)", n, re.I) for n in values):
            raise ValueError("Malformed BVH channel definition")
        channels.append(values)
    if not joint_names or len(joint_names) != len(channels):
        raise ValueError("Inconsistent BVH hierarchy")
    header = re.match(r"\s*Frames:\s*(\d+)\s*Frame\s+Time:\s*([0-9.eE+-]+)\s*", motion)
    if not header:
        raise ValueError("Missing BVH frame metadata")
    count, dt = int(header.group(1)), float(header.group(2))
    stride = sum(map(len, channels))
    if not 2 <= count <= 200000 or not 0.0001 <= dt <= 0.1 or stride <= 0:
        raise ValueError("Unreasonable capture size or sample interval")
    frames = [line.split() for line in motion[header.end():].splitlines() if line.strip()]
    if len(frames) != count:
        raise ValueError(f"Frame count mismatch: {len(frames)} != {count}")
    root_axes = {channel[0].upper(): i for i, channel in enumerate(channels[0]) if channel.lower().endswith("position")}
    if set(root_axes) != {"X", "Y", "Z"}:
        raise ValueError("Root translation channels missing")
    low = [math.inf] * 3
    high = [-math.inf] * 3
    first = last = None
    for row in frames:
        if len(row) != stride:
            raise ValueError("Incorrect BVH frame width")
        values = list(map(float, row))
        if not all(map(math.isfinite, values)):
            raise ValueError("Nonfinite motion channel")
        root = [values[root_axes[axis]] for axis in "XYZ"]
        if first is None:
            first = root
        last = root
        low = [min(a, b) for a, b in zip(low, root)]
        high = [max(a, b) for a, b in zip(high, root)]
    return {
        "frames": count, "frame_time": dt, "fps": 1 / dt,
        "duration_seconds": (count - 1) * dt,
        "joints": joint_names, "channel_order": dict(zip(joint_names, channels)),
        "root_span_source_units": [b - a for a, b in zip(low, high)],
        "root_displacement_source_units": [b - a for a, b in zip(first, last)],
    }


def main(output):
    output.mkdir(parents=True, exist_ok=True)
    page = download(SOURCE, 4 * 1024 * 1024).decode("utf-8", errors="replace")
    if "Open Motion Project" not in page or "creativecommons.org/licenses/by/3.0" not in page:
        raise ValueError("University attribution/license page could not be verified")
    manifest = {"source": SOURCE, "credit": CREDIT, "license": LICENSE,
                "archives": {}, "inventory": [], "candidates": [],
                "status": "source acquisition only; labels provisional; no retarget or loop approval"}
    selected = {}
    for subject, url in ARCHIVES.items():
        data = download(url, LIMIT)
        manifest["archives"][subject] = {"url": url, "bytes": len(data), "sha256": sha(data)}
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            for entry in sorted(archive.infolist(), key=lambda item: item.filename):
                if not entry.filename.lower().endswith(".bvh") or entry.is_dir():
                    continue
                kind = classify(entry.filename)
                manifest["inventory"].append({"subject": subject, "file": entry.filename,
                                              "bytes": entry.file_size, "label": kind})
                if kind is None or entry.file_size > TAKE_LIMIT:
                    continue
                # Keep the first two matching takes per category per subject,
                # retaining the full archive inventory for manual selection.
                key = (subject, kind)
                if selected.get(key, 0) >= 2:
                    continue
                selected[key] = selected.get(key, 0) + 1
                raw = archive.read(entry)
                label = subject + "_" + kind + "_" + str(selected[key]) + ".bvh"
                try:
                    report = parse_take(raw)
                except (ValueError, UnicodeError) as error:
                    manifest["candidates"].append({"file": entry.filename, "subject": subject,
                                                   "label": kind, "parse_error": str(error)})
                    continue
                (output / label).write_bytes(raw)
                manifest["candidates"].append({
                    "subject": subject, "original_file": entry.filename, "preview_file": label,
                    "label": kind, "sha256": sha(raw), "bytes": len(raw), **report,
                })
    (output / "CREDITS.txt").write_text(f"{CREDIT}\n{SOURCE}\n{LICENSE}\nOriginal source BVH files; no animation changes.\n")
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2))
    valid = [item for item in manifest["candidates"] if "preview_file" in item]
    labels = sorted({item["label"] for item in valid})
    print("ACCAD_INVENTORY", len(manifest["inventory"]))
    for item in valid:
        print("ACCAD_TAKE", json.dumps({k: v for k, v in item.items() if k != "channel_order"}))
    print("ACCAD_LABELS", json.dumps(labels))
    if "walk" not in labels or "walk_b" not in labels:
        raise ValueError("Forward/backward take discovery incomplete; inspect archive inventory before retargeting")
    print("ACCAD_ACQUISITION_PASS", len(valid), "parsed candidate takes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    main(parser.parse_args().output)
