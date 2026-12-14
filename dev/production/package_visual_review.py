"""Package only genuine CI-rendered PNGs, with bounded size and provenance."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import struct

GROUPS = {
    "gameplay": {
        "gameplay-standing": ".work/android-preview-dist/equipment-review/gameplay-standing.png",
        "gameplay-crouched": ".work/android-preview-dist/equipment-review/gameplay-crouched.png",
        "mission-arrival": ".work/android-preview-dist/equipment-review/mission-arrival.png",
        "oblique-equipped": ".work/android-preview-dist/equipment-review/oblique-equipped.png",
        "furnished-top": ".work/bedroom-review/integrated-top.png",
        "furnished-oblique": ".work/bedroom-review/integrated-angled.png",
        "furnished-night": ".work/bedroom-review/integrated-night.png",
        **{f"walk-forward-pose-{phase}": f".work/directional-retarget/walk_forward_mocap-{phase}.png" for phase in (0, 33, 66)},
    },
    "environment": {
        "architecture": ".work/fixture/architecture-review.png",
        "lighting-day": ".work/fixture/lighting-day.png",
        "lighting-night": ".work/fixture/lighting-night.png",
    },
}
CAP = {"gameplay": 16 * 1024 * 1024, "environment": 8 * 1024 * 1024}

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("group", choices=GROUPS)
    args = parser.parse_args()
    out = Path(".work/visual-review") / args.group
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    total = 0
    for label, name in GROUPS[args.group].items():
        source = Path(name)
        data = source.read_bytes()
        if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
            raise ValueError(f"Invalid PNG: {source}")
        width, height = struct.unpack(">II", data[16:24])
        if not (0 < width <= 4096 and 0 < height <= 4096):
            raise ValueError(f"Unexpected dimensions: {source}")
        total += len(data)
        if total > CAP[args.group]:
            raise ValueError("Review package exceeds storage budget")
        target = out / (label + ".png")
        shutil.copyfile(source, target)
        rows.append({"file": target.name, "source": name, "width": width, "height": height,
                     "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
    manifest = {"schema": 1, "group": args.group, "commit": os.environ.get("GITHUB_SHA", ""),
                "run": os.environ.get("GITHUB_RUN_ID", ""), "approval": False,
                "note": "Native Godot captures; motion poses are sampled diagnostics, not a video. Candidate review only.",
                "images": rows, "image_bytes": total}
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(f"Visual review {args.group}: {len(rows)} original PNGs, {total} bytes; approval pending.")

if __name__ == "__main__":
    main()
