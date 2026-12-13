"""Measure actual OTA delta savings against authenticated previous releases.

Optionally stage verified smaller deltas for the verified release workflow.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import tempfile
import time
import zipfile
from pathlib import Path

import ota_delta

ASSET = "ShadowEntry-OTA-v1.zip"
TAG = re.compile(r"dev-v1-([1-9][0-9]*)-([1-9][0-9]*)-([1-9][0-9]*)-([0-9a-f]{40})")
HASH = re.compile(r"[0-9a-f]{64}")


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", path], timeout=30))


def candidates(releases, target_run):
    found = []
    for release in releases:
        if release.get("draft", True) or not release.get("prerelease", False):
            continue
        tag = release.get("tag_name", "")
        match = TAG.fullmatch(tag)
        if not match:
            continue
        run, workflow, attempt = map(int, match.groups()[:3])
        commit = match.group(4)
        if run >= target_run or release.get("target_commitish") != commit:
            continue
        for asset in release.get("assets", []):
            digest = asset.get("digest") or ""
            size = asset.get("size", 0)
            if (asset.get("name") == ASSET and asset.get("state") == "uploaded"
                    and isinstance(size, int) and 0 < size <= ota_delta.LIMIT
                    and re.fullmatch(r"sha256:[0-9a-f]{64}", digest)):
                found.append(dict(run=run, workflow=workflow, attempt=attempt,
                                  commit=commit, tag=tag, size=size, digest=digest[7:]))
                break
    return sorted(found, key=lambda item: (item["run"], item["attempt"]), reverse=True)


def verified(item, run):
    return (run.get("name") == "Godot CI" and run.get("conclusion") == "success"
            and run.get("head_branch") == "main" and run.get("head_sha") == item["commit"]
            and run.get("id") == item["workflow"] and run.get("run_number") == item["run"]
            and run.get("run_attempt") == item["attempt"])


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read_pack(bundle, item):
    if bundle.stat().st_size != item["size"] or bundle.stat().st_size > ota_delta.LIMIT:
        raise ValueError("archive size mismatch")
    with bundle.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != item["digest"]:
            raise ValueError("archive digest mismatch")
    with zipfile.ZipFile(bundle) as archive:
        if sorted(archive.namelist()) != ["manifest.json", "update.pck"]:
            raise ValueError("unexpected archive entries")
        if not 0 < archive.getinfo("manifest.json").file_size <= 8192:
            raise ValueError("manifest size invalid")
        if not 0 < archive.getinfo("update.pck").file_size <= ota_delta.LIMIT:
            raise ValueError("pack size invalid")
        meta = json.loads(archive.read("manifest.json"))
        if (meta.get("run") != item["run"] or meta.get("commit") != item["commit"]
                or meta.get("abi") != 1 or meta.get("engine") != "4.7.2"
                or not HASH.fullmatch(str(meta.get("sha256", "")))):
            raise ValueError("manifest identity mismatch")
        pack = archive.read("update.pck")
        if sha(pack) != meta["sha256"]:
            raise ValueError("base pack digest mismatch")
        return pack


def patch_name(base_run, base_digest, target_digest):
    if base_run <= 0 or not HASH.fullmatch(base_digest) or not HASH.fullmatch(target_digest):
        raise ValueError("invalid patch identity")
    return f"ShadowEntry-delta-v1-a1-e4.7.2-{base_run}-{base_digest}-{target_digest}.bin"


def benchmark(repo, target_path, manifest_path, full_zip, output, count, delta_dir=None):
    meta = json.loads(manifest_path.read_text())
    target = ota_delta.read_bounded(target_path)
    if (meta.get("abi") != 1 or meta.get("engine") != "4.7.2"
            or meta.get("sha256") != sha(target)):
        raise ValueError("target manifest mismatch")
    full_size = full_zip.stat().st_size
    if not 0 < full_size <= ota_delta.LIMIT:
        raise ValueError("invalid full bundle size")
    if delta_dir is not None:
        delta_dir.mkdir(parents=True, exist_ok=True)
    report = dict(target_run=meta["run"], target_commit=meta["commit"],
                  target_sha256=sha(target), full_zip_bytes=full_size, comparisons=[], errors=[])
    if repo != "locacollection/ShadowEntry":
        raise ValueError("refuse unexpected OTA repository")
    if api(f"repos/{repo}").get("full_name") != repo:
        raise ValueError("OTA repository identity mismatch")
    releases = api(f"repos/{repo}/releases?per_page=30")
    seen = set()
    for item in candidates(releases, meta["run"]):
        if len(seen) >= count:
            break
        if item["run"] in seen:
            continue
        try:
            if not verified(item, api(f"repos/{repo}/actions/runs/{item['workflow']}")):
                continue
            seen.add(item["run"])
            with tempfile.TemporaryDirectory() as temp:
                subprocess.run(["gh", "release", "download", item["tag"], "--repo", repo,
                                "--pattern", ASSET, "--dir", temp], check=True, timeout=180)
                base = read_pack(Path(temp) / ASSET, item)
                start = time.monotonic()
                patch = ota_delta.make_delta(base, target)
                encode_seconds = time.monotonic() - start
                start = time.monotonic()
                if ota_delta.apply_delta(base, patch) != target:
                    raise ValueError("round-trip failed")
                decode_seconds = time.monotonic() - start
                row = dict(base_run=item["run"], base_commit=item["commit"],
                           base_sha256=sha(base), delta_bytes=len(patch),
                           full_zip_bytes=full_size, savings_pct=round(100 * (1 - len(patch) / full_size), 2),
                           encode_seconds=round(encode_seconds, 3), decode_seconds=round(decode_seconds, 3),
                           smaller_than_full=len(patch) < full_size, verified=True)
                # Only stage a patch if it saves at least 10% of transfer.
                # Raw patch avoids extra decompression memory on Android.
                if delta_dir is not None and len(patch) * 10 <= full_size * 9:
                    name = patch_name(item["run"], row["base_sha256"], report["target_sha256"])
                    dest = delta_dir / name
                    temp_path = dest.with_suffix(".tmp")
                    temp_path.write_bytes(patch)
                    temp_path.replace(dest)
                    row["staged_asset"] = name
                report["comparisons"].append(row)
                print(f"OTA benchmark DEV #{item['run']} -> #{meta['run']}: "
                      f"{len(patch)} delta bytes vs {full_size} full ZIP bytes; "
                      f"savings {row['savings_pct']}%; verified exact reconstruction", flush=True)
        except (ValueError, OSError, subprocess.SubprocessError, zipfile.BadZipFile) as exc:
            # No credentials or signed URLs in the persisted report.
            report["errors"].append(dict(base_run=item["run"], error=type(exc).__name__))
            print(f"OTA benchmark skipped base #{item['run']}: {type(exc).__name__}", flush=True)
    output.write_text(json.dumps(report, indent=2) + "\n")
    if not report["comparisons"]:
        print("OTA benchmark unavailable: no verified comparison completed")
    return report


def self_test():
    commit = "a" * 40
    asset = dict(name=ASSET, state="uploaded", size=42, digest="sha256:" + "b" * 64)
    release = dict(draft=False, prerelease=True, tag_name=f"dev-v1-12-42-1-{commit}",
                   target_commitish=commit, assets=[asset])
    items = candidates([release], 13)
    assert len(items) == 1 and items[0]["run"] == 12
    assert not candidates([release], 12)
    assert not candidates([dict(release, draft=True)], 13)
    assert not candidates([dict(release, target_commitish="main")], 13)
    assert not candidates([dict(release, assets=[dict(asset, digest=None)])], 13)
    run = dict(name="Godot CI", conclusion="success", head_branch="main", head_sha=commit,
               id=42, run_number=12, run_attempt=1)
    assert verified(items[0], run)
    assert not verified(items[0], dict(run, run_attempt=2))
    assert not verified(items[0], dict(run, conclusion="failure"))
    with tempfile.TemporaryDirectory() as temp:
        bundle = Path(temp) / ASSET
        pack = b"test pack"
        meta = dict(run=12, commit=commit, abi=1, engine="4.7.2", sha256=sha(pack))
        with zipfile.ZipFile(bundle, "w") as archive:
            archive.writestr("manifest.json", json.dumps(meta))
            archive.writestr("update.pck", pack)
        item = dict(items[0], size=bundle.stat().st_size, digest=sha(bundle.read_bytes()))
        assert read_pack(bundle, item) == pack
        for bad in (dict(item, digest="0" * 64), dict(item, run=13), dict(item, size=1)):
            try:
                read_pack(bundle, bad)
            except ValueError:
                continue
            raise AssertionError("invalid base accepted")
    assert patch_name(12, "b" * 64, "c" * 64) == "ShadowEntry-delta-v1-a1-e4.7.2-12-" + "b" * 64 + "-" + "c" * 64 + ".bin"
    print("OTA benchmark identity and archive tests passed")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--target", type=Path)
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--full-zip", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--delta-dir", type=Path)
    parser.add_argument("--count", type=int, choices=(1, 2, 3), default=2)
    args = parser.parse_args()
    if args.self_test:
        self_test()
    else:
        benchmark(os.environ["GITHUB_REPOSITORY"], args.target, args.manifest,
                  args.full_zip, args.output, args.count, args.delta_dir)


if __name__ == "__main__":
    main()
