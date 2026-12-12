"""Select a full APK only when required; fail closed to APK on uncertain history."""
import json
import os
import re
import subprocess
import sys
from pathlib import PurePosixPath

NATIVE_PREFIXES = (
    "scripts/update/", "android/", "addons/", "native/", "plugins/",
    "platform/", "tools/android/", ".github/workflows/",
)
NATIVE_FILES = {"project.godot", "export_presets.cfg", "icon.svg"}
NATIVE_SUFFIXES = {".so", ".aar", ".jar", ".gdextension", ".gdap", ".keystore",
                   ".jks", ".java", ".kt", ".gradle", ".kts", ".aab", ".apk",
                   ".dll", ".dylib"}

def requires_apk(paths):
    return any(p in NATIVE_FILES or p.startswith(NATIVE_PREFIXES)
               or PurePosixPath(p).suffix.lower() in NATIVE_SUFFIXES for p in paths)

def cmd(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.PIPE).strip()

def get_json(path):
    return json.loads(cmd("gh", "api", path))

def release_apk_identity(item):
    if item.get("draft", True) or not item.get("prerelease", False):
        return None
    match = re.fullmatch(r"dev-v1-([1-9][0-9]*)-([1-9][0-9]*)-([1-9][0-9]*)-([0-9a-f]{40})", item.get("tag_name", ""))
    if not match:
        return None
    number, run_id, attempt, sha = match.groups()
    if item.get("target_commitish") != sha:
        return None
    assets = {a.get("name"): a for a in item.get("assets", [])
              if a.get("state") == "uploaded" and a.get("size", 0) > 0
              and re.fullmatch(r"sha256:[0-9a-f]{64}", a.get("digest") or "")}
    if not {"ShadowEntry-" + sha[:7] + ".apk", "SHA256SUMS.txt",
            "build-info.txt", "ShadowEntry-OTA-v1.zip"} <= assets.keys():
        return None
    return int(number), int(run_id), int(attempt), sha


def latest_apk_baseline(repo, head):
    # A published verified release replaces the old Actions artifact baseline.
    # If none is usable (including the initial migration), force a fresh APK.
    data = get_json(f"repos/{repo}/releases?per_page=100")
    candidates = sorted(filter(None, map(release_apk_identity, data)), reverse=True)
    for number, run_id, attempt, sha in candidates:
        run = get_json(f"repos/{repo}/actions/runs/{run_id}")
        if (run.get("conclusion") != "success" or run.get("name") != "Godot CI"
                or run.get("head_branch") != "main" or run.get("head_sha") != sha
                or run.get("run_number") != number or run.get("run_attempt") != attempt):
            continue
        if subprocess.run(["git", "merge-base", "--is-ancestor", sha, head],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
            return sha
    return None

def decide():
    if os.environ.get("GITHUB_REF") != "refs/heads/main" or os.environ.get("GITHUB_EVENT_NAME") == "pull_request":
        return False, "PR: validate and export OTA pack only, never publish"
    if os.environ.get("FORCE_APK", "").lower() == "true":
        return True, "Manual full APK request"
    try:
        head = os.environ["GITHUB_SHA"]
        base = latest_apk_baseline(os.environ["GITHUB_REPOSITORY"], head)
        if not base:
            return True, "No usable recent signed APK baseline; build one"
        paths = cmd("git", "diff", "--no-renames", "--name-only", "-z", base, head).split("\0")
        changes = [p for p in paths if p]
        if requires_apk(changes):
            return True, "APK-sensitive change since last successful APK " + base[:7]
        return False, "Resource-only changes since last successful APK " + base[:7]
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError, TypeError):
        return True, "Cannot verify APK history; conservative full build"

def self_test():
    assert not requires_apk(["scripts/main.gd", "scripts/actors/operative.gd", "scenes/main.tscn", "assets/sprite.png"])
    assert not requires_apk(["tests/movement_regression.gd", "docs/README.md"])
    for path in ["scripts/update/developer_updates.gd", "android/build.gradle",
                 "addons/plugin/plugin.gd", "project.godot", "export_presets.cfg",
                 "native/engine.so", "assets/plugin.AAR", ".github/workflows/godot-ci.yml",
                 "icon.svg", "plugins/bridge.gdextension"]:
        assert requires_apk([path]), path
    assert not requires_apk([])
    assert requires_apk(["scripts/main.gd", "scripts/update/developer_updates.gd"])
    sha = "a" * 40
    release = {"draft": False, "prerelease": True, "tag_name": f"dev-v1-307-42-1-{sha}",
               "target_commitish": sha, "assets": [
                   {"name": n, "state": "uploaded", "size": 1, "digest": "sha256:" + "b" * 64}
                   for n in ("ShadowEntry-aaaaaaa.apk", "SHA256SUMS.txt", "build-info.txt", "ShadowEntry-OTA-v1.zip")]}
    assert release_apk_identity(release) == (307, 42, 1, sha)
    assert release_apk_identity(dict(release, draft=True)) is None
    assert release_apk_identity(dict(release, target_commitish="main")) is None
    assert release_apk_identity(dict(release, assets=release["assets"][:-1])) is None
    assert release_apk_identity(dict(release, assets=[dict(a, digest=None) for a in release["assets"]])) is None
    print("APK policy regression checks passed")

if __name__ == "__main__":
    if "--self-test" in sys.argv:
        self_test()
    else:
        build, reason = decide()
        print(("APK + OTA: " if build else "OTA ONLY: ") + reason)
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as f:
            f.write("build_apk=" + str(build).lower() + "\n")
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
            f.write("### Build mode\n" + ("APK + OTA" if build else "OTA only") + ": " + reason + "\n")
