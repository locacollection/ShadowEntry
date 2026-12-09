"""Select a full APK only when required; fail closed to APK on uncertain history."""
import json
import os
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

def latest_apk_baseline(repo, head):
    # Use a successful main APK artifact, NOT the preceding commit. If a
    # native build failed, the next commit still sees its native changes.
    data = get_json(f"repos/{repo}/actions/artifacts?per_page=100")
    for item in data.get("artifacts", []):
        wf = item.get("workflow_run") or {}
        sha = wf.get("head_sha", "")
        if item.get("expired", True) or wf.get("head_branch") != "main":
            continue
        if not sha or item.get("name") != "ShadowEntry-Android-" + sha:
            continue
        run = get_json(f"repos/{repo}/actions/runs/{wf['id']}")
        if (run.get("conclusion") != "success" or run.get("name") != "Godot CI"
                or run.get("head_branch") != "main" or run.get("head_sha") != sha):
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
