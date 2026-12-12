#!/usr/bin/env python3
"""Hash the generated asset files before import; reject incomplete/corrupt restores."""
import argparse
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
GROUPS = {
    "downloads": ("assets/environment/realistic", "assets/characters/licensed"),
    "bedroom": ("assets/environment/blender_runtime", "ci-logs/blender-runtime/runtime-pack.json"),
}

def inventory(root, paths):
    result = {}
    for rel in paths:
        path = root / rel
        if path.is_symlink() or not path.exists():
            raise ValueError(f"Missing or linked asset path: {rel}")
        candidates = sorted(path.rglob("*")) if path.is_dir() else [path]
        count = 0
        for item in candidates:
            if item.is_symlink():
                raise ValueError(f"Unexpected symlink: {item}")
            if not item.is_file():
                continue
            with item.open("rb") as stream:
                digest = hashlib.file_digest(stream, "sha256").hexdigest()
            result[item.relative_to(root).as_posix()] = {"sha256": digest, "bytes": item.stat().st_size}
            count += 1
        if not count:
            raise ValueError(f"Empty asset path: {rel}")
    return result

def seal(root, paths, manifest):
    manifest.parent.mkdir(parents=True, exist_ok=True)
    manifest.write_text(json.dumps(inventory(root, paths), sort_keys=True, indent=2) + "\n")

def verify(root, paths, manifest):
    if json.loads(manifest.read_text()) != inventory(root, paths):
        raise ValueError("Asset cache differs from verified inventory; regenerate using a new cache epoch")

class CacheTests(unittest.TestCase):
    def test_inventory_detects_changes(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            data = root / "assets"
            data.mkdir()
            item = data / "test.bin"
            item.write_bytes(b"original")
            manifest = root / "manifest.json"
            seal(root, ("assets",), manifest)
            verify(root, ("assets",), manifest)
            item.write_bytes(b"modified")
            with self.assertRaises(ValueError):
                verify(root, ("assets",), manifest)
            item.write_bytes(b"original")
            extra = data / "extra.bin"
            extra.write_bytes(b"extra")
            with self.assertRaises(ValueError):
                verify(root, ("assets",), manifest)
            extra.unlink()
            item.unlink()
            with self.assertRaises(ValueError):
                verify(root, ("assets",), manifest)

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["seal", "verify", "test"])
    parser.add_argument("group", nargs="?", choices=GROUPS)
    parser.add_argument("manifest", nargs="?", type=Path)
    args = parser.parse_args()
    if args.command == "test":
        unittest.main(argv=["asset_cache"], exit=True)
    else:
        if args.group is None or args.manifest is None:
            parser.error("group and manifest required")
        (seal if args.command == "seal" else verify)(ROOT, GROUPS[args.group], args.manifest)
        print(f"{args.group}: {args.command} successful")
