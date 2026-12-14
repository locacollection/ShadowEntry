#!/usr/bin/env bash
# Only a disposable debug build; no production signing or release publication.
set -euo pipefail
root="$PWD"
work="$root/.work"
stage="$work/android-preview-project"
dist="$work/android-preview-dist"
godot="$work/godot/Godot_v4.8-stable_linux.x86_64"
mkdir -p "$stage/app" "$stage/scenes" "$stage/editor/review" "$dist"
rm -f "$stage/contact_profiles.json" "$dist/contact_profiles.json"
cp project.godot "$stage/"
cp -r game "$stage/"
cp app/developer_preview.gd "$stage/app/"
cp scenes/developer_preview.tscn "$stage/scenes/"
for file in character_assembly.gd bedroom_candidates.gd candidate_materials.gd equipped_room_motion.gd lighting_layout.json lighting_profile.json interior_presentation_profile.json lighting_doors.json lighting_entities.json lighting_mission.json lighting_missions.json lighting_mission_hall.json lighting_mission_assistance.json lighting_mission_arrival.json lighting_entities_arrival.json lighting_mission_deadline.json bedroom_placements.json; do
  cp "editor/review/$file" "$stage/editor/review/"
done
python dev/production/pack_developer_preview.py "$work" "$stage/preview_payload.zip"
python - "$stage/project.godot" <<'PY'
import sys
from pathlib import Path
p=Path(sys.argv[1])
s=p.read_text()
assert 'run/main_scene="res://scenes/main.tscn"' in s
s=s.replace('run/main_scene="res://scenes/main.tscn"', 'run/main_scene="res://scenes/developer_preview.tscn"')
s=s.replace('config/name="Shadow Entry V2"', 'config/name="Shadow Entry V2 Preview"')
p.write_text(s)
PY

# Test the independent equipment contract outside the exported game.
timeout 30s "$godot" --headless --path "$root" --script res://tests/equipment_presentation_test.gd 2>&1 | tee "$dist/equipment-test.log"
grep -F 'V2_EQUIPMENT_PRESENTATION_TEST failures=0' "$dist/equipment-test.log"
if grep -E 'SCRIPT ERROR|ERROR:|Parse Error:' "$dist/equipment-test.log"; then exit 1; fi

# Run the exact staged preview on desktop using the same input assets.
"$godot" --headless --path "$stage" --editor --import 2>&1 | tee "$dist/import.log"
timeout 30s "$godot" --headless --path "$stage" --check-only --script res://app/developer_preview.gd 2>&1 | tee "$dist/check.log"
timeout 180s xvfb-run -a -s "-screen 0 1280x800x24" env LIBGL_ALWAYS_SOFTWARE=1 SE_CONTACT_PROFILE_OUT="$dist/contact_profiles.json" "$godot" --path "$stage" --audio-driver Dummy --rendering-method gl_compatibility -- --preview-smoke 2>&1 | tee "$dist/smoke.log"
grep -F 'V2_ANDROID_PREVIEW_READY actors=2' "$dist/smoke.log"
grep -F 'V2_ANDROID_PREVIEW_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_ROUTE_EDITOR_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_PAUSED_ROUTE_EDIT_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_TACTICAL_POSE_HOLD_SMOKE PASS actors=2' "$dist/smoke.log"
grep -F 'V2_WAYPOINT_ACTION_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_PIE_SWEEP_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_CAMERA_GESTURE_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_POSE_TRANSITION_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_DIRECTIONAL_PREVIEW_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_DIAGONAL_BLEND_SMOKE PASS' "$dist/smoke.log"
grep -F 'V2_BLEND_CONTACT_REVIEW PASS reviewed=8 approved=0' "$dist/smoke.log"
test "$(grep -c '^V2_BLEND_CONTACT {' "$dist/smoke.log")" -eq 8
grep -F 'V2_BACKWARD_PREVIEW_READY walk_back_alt_1 ' "$dist/smoke.log"
grep -F 'V2_WORLD_CONTACT_REVIEW PASS reviewed=8 approved=0 blocked=0' "$dist/smoke.log"
grep -F 'V2_CONTACT_PROFILE_REVIEW PASS directions=8 actors=2 approved=0' "$dist/smoke.log"
test "$(grep -c '^V2_CONTACT_PROFILE_REPLAY ' "$dist/smoke.log")" -eq 8
python - "$dist/contact_profiles.json" <<'PY'
import json,sys,math
from pathlib import Path
report=json.loads(Path(sys.argv[1]).read_text())
assert report["schema"]==1 and report["approval"] is False
assert set(report["source_clips"])=={"walk_forward_mocap","walk_back","walk_left","walk_right"}
assert report["source_clips"]["walk_back"]["source_id"]=="walk_back_alt_1"
assert len(report["profiles"])==len({p["direction"] for p in report["profiles"]})==8
for p in report["profiles"]:
    assert p["approval"] is False and len(p["replay"])==2
    assert {r["actor"] for r in p["replay"]}=={0,1}
    assert all(r["status"]=="calibration_candidate" for r in p["replay"])
    assert 0<=p["lift_m"]<=.04 and .85<=p["stride_scale"]<=1.15
    for key in ("left","right"):
        seq=p[key]
        assert len(seq)==p["samples"] and math.dist(seq[0],seq[-1])<=1e-6
        assert all(math.hypot(*v)<=.065001 for v in seq)
        assert all(math.dist(x,y)<=.009001 for x,y in zip(seq,seq[1:]))
print("V2_CONTACT_PROFILE_CONTRACT PASS")
PY
test "$(grep -c '^V2_WORLD_CONTACT_CORRECTION {' "$dist/smoke.log")" -eq 8
if grep -E 'SCRIPT ERROR|ERROR:|Parse Error:' "$dist/check.log" "$dist/smoke.log"; then exit 1; fi

# The first run generates and verifies the constant-direction profiles.
# Stage that exact file and test normal live playback in a second process.
cp "$dist/contact_profiles.json" "$stage/contact_profiles.json"
timeout 180s xvfb-run -a -s "-screen 0 1280x800x24" env LIBGL_ALWAYS_SOFTWARE=1 "$godot" --path "$stage" --audio-driver Dummy --rendering-method gl_compatibility -- --profile-live-smoke 2>&1 | tee "$dist/live-profile.log"
grep -F 'V2_LIVE_PROFILE_READY directions=8' "$dist/live-profile.log"
grep -F 'V2_LIVE_PROFILE_SMOKE PASS' "$dist/live-profile.log"
grep -F 'V2_STANCE_PAUSE_SMOKE PASS' "$dist/live-profile.log"
grep -F 'V2_CROUCH_DIRECTION_GUARD_SMOKE PASS' "$dist/live-profile.log"
grep -F 'V2_STANCE_SMOKE PASS' "$dist/live-profile.log"
grep -F 'V2_WAYPOINT_STANCE_SMOKE PASS' "$dist/live-profile.log"
grep -F 'V2_TACTICAL_POSE_HOLD_SMOKE PASS actors=2' "$dist/live-profile.log"
grep -F 'V2_ANDROID_PREVIEW_SMOKE PASS' "$dist/live-profile.log"
if grep -E 'SCRIPT ERROR|ERROR:|Parse Error:' "$dist/live-profile.log"; then exit 1; fi

# Review the exact default moderate-crouch playable configuration separately.
# Keep the original forward-only and standing smoke checks above intact.
timeout 240s xvfb-run -a -s "-screen 0 1280x800x24" env LIBGL_ALWAYS_SOFTWARE=1 SE_EQUIPMENT_REVIEW_OUT="$dist/equipment-review" "$godot" --path "$stage" --audio-driver Dummy --rendering-method gl_compatibility -- --moderate-live-smoke 2>&1 | tee "$dist/moderate-live.log"
grep -F 'V2_MODERATE_PREVIEW_READY directions=8 transitions=16' "$dist/moderate-live.log"
grep -F 'V2_LIVE_PROFILE_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_STANCE_PAUSE_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_MODERATE_PAUSE_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_MODERATE_DIRECTIONAL_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_STANCE_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_MODERATE_WAYPOINT_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_DOOR_PLAN_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_VISIBILITY_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_CIVILIAN_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_MISSION_ENTITIES_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_MISSION_OBJECTIVES_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_MISSION_RESTART_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_MISSION_SELECTION_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_CIVILIAN_CHECK_IN_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_ASSISTANCE_MISSION_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_ARRIVAL_MISSION_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_DEADLINE_FAILURE_PREVIEW PASS' "$dist/moderate-live.log"
grep -F 'V2_DEADLINE_RETRY_PREVIEW PASS' "$dist/moderate-live.log"
python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
lines=Path(sys.argv[1]).read_text().splitlines()
def row(prefix):
    rows=[json.loads(line[len(prefix):]) for line in lines if line.startswith(prefix)]
    assert len(rows)==1
    return rows[0]
f=row('V2_DEADLINE_FAILURE_PREVIEW PASS ')
r=row('V2_DEADLINE_RETRY_PREVIEW PASS ')
assert f['frozen'] is True and f['reason']=='time_limit'
assert len(f['history'])==5 and len(r['history'])==6 and r['history'][:5]==f['history']
failed,success=r['history'][-2:]
assert (failed['attempt'],failed['mission_id'],failed['status'],failed['failure_reason'],failed['elapsed_s'],failed['completed'],failed['total'])==(6,'deadline_review','failed','time_limit',5,1,2)
assert (success['attempt'],success['mission_id'],success['status'],success['failure_reason'],success['completed'],success['total'])==(7,'deadline_review','succeeded','',2,2)
assert 0<success['elapsed_s']==r['best_s']<5
print('V2_DEADLINE_RETRY_CONTRACT PASS')
PY
python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
prefix="V2_ARRIVAL_MISSION_PREVIEW PASS "
rows=[json.loads(line[len(prefix):]) for line in Path(sys.argv[1]).read_text().splitlines() if line.startswith(prefix)]
assert len(rows)==1
r=rows[0]
assert r["mission"]["status"]=="succeeded" and r["mission"]["completed"]==r["mission"]["total"]==2
assert r["pause_exact"] is True and r["pose_transitions"]>=2 and r["arrivals"]==1
assert abs(r["travel_m"]-.9)<.005 and r["stationary_travel_m"]==0 and 0<r["mission"]["elapsed_s"]<90
assert [(h["attempt"],h["mission_id"],h["status"],h["completed"],h["total"]) for h in r["history"]]==[(1,"room_inspection","succeeded",4,4),(3,"hall_review","succeeded",2,2),(4,"civilian_assistance","succeeded",3,3),(5,"civilian_arrival_review","succeeded",2,2)]
print("V2_ARRIVAL_MISSION_CONTRACT PASS")
PY
python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
prefix="V2_ASSISTANCE_MISSION_PREVIEW PASS "
rows=[json.loads(line[len(prefix):]) for line in Path(sys.argv[1]).read_text().splitlines() if line.startswith(prefix)]
assert len(rows)==1
r=rows[0]
assert r["mission"]["status"]=="succeeded" and r["mission"]["completed"]==r["mission"]["total"]==3
assert r["checked_in"]==2 and 0<r["mission"]["elapsed_s"]<120
assert [(h["attempt"],h["mission_id"],h["status"],h["completed"],h["total"]) for h in r["history"]]==[(1,"room_inspection","succeeded",4,4),(3,"hall_review","succeeded",2,2),(4,"civilian_assistance","succeeded",3,3)]
print("V2_ASSISTANCE_MISSION_CONTRACT PASS")
PY

python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
prefix="V2_MISSION_SELECTION_PREVIEW PASS "
rows=[json.loads(line[len(prefix):]) for line in Path(sys.argv[1]).read_text().splitlines() if line.startswith(prefix)]
assert len(rows)==1
r=rows[0]
assert r["attempts"]==3 and r["selected"]=="hall_review"
history=r["history"]
assert len(history)==2
assert [(h["attempt"],h["mission_id"],h["status"],h["completed"],h["total"]) for h in history]==[(1,"room_inspection","succeeded",4,4),(3,"hall_review","succeeded",2,2)]
assert 0<history[0]["elapsed_s"]<120 and 0<history[1]["elapsed_s"]<90
print("V2_MISSION_SELECTION_CONTRACT PASS")
PY

python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
lines=Path(sys.argv[1]).read_text().splitlines()
prefix="V2_MISSION_OBJECTIVES_PREVIEW PASS "
rows=[json.loads(line[len(prefix):]) for line in lines if line.startswith(prefix)]
assert len(rows)==1
r=rows[0]
assert r["status"]=="succeeded" and r["completed"]==r["total"]==4
assert 0<r["elapsed_s"]<120 and r["goal"]=={}
assert lines.count("V2_MISSION_RESTART_PREVIEW PASS")==1
print("V2_MISSION_LIFECYCLE_CONTRACT PASS")
PY

python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
prefix="V2_MISSION_ENTITIES_PREVIEW PASS "
rows=[json.loads(line[len(prefix):]) for line in Path(sys.argv[1]).read_text().splitlines() if line.startswith(prefix)]
assert len(rows)==1 and rows[0]["approval"] is False
entities=rows[0]["entities"]
assert set(entities)=={"civilian_a","civilian_b"}
for row in entities.values():
    assert row["approval"] is False and row["pause_exact"] is True
    assert row["travel_m"]>=.5 and row["arrivals"]>=1 and row["pose_transitions"]>=2
    assert row["reveals"]>=1 and row["hides"]>=1
print("V2_MISSION_ENTITIES_PREVIEW_CONTRACT PASS")
PY

python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
prefix="V2_CIVILIAN_PREVIEW PASS "
rows=[json.loads(line[len(prefix):]) for line in Path(sys.argv[1]).read_text().splitlines() if line.startswith(prefix)]
assert len(rows)==1
r=rows[0]
assert r["approval"] is False and r["pause_exact"] is True
assert r["travel_m"]>=.5 and r["arrivals"]>=1 and r["pose_transitions"]>=2
assert r["reveals"]>=1 and r["hides"]>=1
print("V2_CIVILIAN_PREVIEW_CONTRACT PASS")
PY

python - "$dist/moderate-live.log" <<'PY'
import json,sys
from pathlib import Path
prefix="V2_VISIBILITY_PREVIEW PASS "
rows=[json.loads(line[len(prefix):]) for line in Path(sys.argv[1]).read_text().splitlines() if line.startswith(prefix)]
assert len(rows)==1
r=rows[0]
c=r["counts"]
assert r["approval"] is False and r["samples"]>=2
assert c["supported"]==c["visible"]+c["explored"]+c["unknown"]
assert 0<c["visible"]<c["supported"]<=8192 and c["unknown"]>0
assert 0<=r["last_rays"]<=c["supported"]*2
print("V2_VISIBILITY_PREVIEW_CONTRACT PASS")
PY

grep -F 'V2_DOOR_PREVIEW_SMOKE PASS open=true crossed=true closed=true other_unchanged=true' "$dist/moderate-live.log"
grep -F 'V2_EQUIPMENT_SLOT_ISOLATION PASS actors=2' "$dist/moderate-live.log"
grep -F 'V2_EQUIPMENT_LIVE_REVIEW PASS' "$dist/moderate-live.log"
python - "$dist" <<'PY'
import hashlib,json,sys
from pathlib import Path
dist=Path(sys.argv[1])
prefix="V2_EQUIPMENT_LIVE_REVIEW PASS "
rows=[json.loads(s[len(prefix):]) for s in (dist/"moderate-live.log").read_text().splitlines() if s.startswith(prefix)]
assert len(rows)==1
r=rows[0]
assert r["approval"] is False and r["changed_samples"]>=20
assert {a["palette"] for a in r["actors"]}=={"navy","charcoal"}
for actor in r["actors"]:
    e=actor["equipment"]
    assert e["approval"] is False and e["slots"]==["helmet","vest"] and e["samples"]>=20
    assert e["visibility"]=={"helmet":True,"vest":True}
    assert 0<=e["peak_position_error_m"]<=.025 and 0<=e["peak_basis_error"]<=.04
assert set(r["frames"])=={"gameplay-standing","gameplay-crouched","oblique-equipped"}
for name,digest in r["frames"].items():
    file=dist/"equipment-review"/(name+".png")
    assert hashlib.sha256(file.read_bytes()).hexdigest()==digest
print("V2_EQUIPMENT_RENDER_CONTRACT PASS")
PY

grep -F 'V2_WAYPOINT_STANCE_SMOKE PASS' "$dist/moderate-live.log"
grep -F 'V2_ANDROID_PREVIEW_SMOKE PASS' "$dist/moderate-live.log"
if grep -E 'SCRIPT ERROR|ERROR:|Parse Error:' "$dist/moderate-live.log"; then exit 1; fi

# Automated review is the default; only explicit --apk requests export.
if [[ "${1:-}" != "--apk" ]]; then
  echo "V2_PREVIEW_VALIDATION PASS (no APK requested)"
  exit 0
fi

# Godot 4.8 official templates and SDK. Prebuilt APK export, not a custom Gradle build.
export XDG_DATA_HOME="$work/preview-xdg-data"
export XDG_CONFIG_HOME="$work/preview-xdg-config"
mkdir -p "$XDG_DATA_HOME/godot/export_templates/4.8.stable" "$XDG_CONFIG_HOME/godot"
release=https://github.com/godotengine/godot-builds/releases/download/4.8-stable
filename=Godot_v4.8-stable_export_templates.tpz
curl -fL --retry 3 --connect-timeout 20 --max-time 300 -o "$work/preview-template.tpz" "$release/$filename"
curl -fL --retry 3 --connect-timeout 20 --max-time 90 -o "$work/preview-template-checksums.txt" "$release/SHA512-SUMS.txt"
python dev/production/tools/verify_release_checksum.py "$work/preview-template.tpz" "$work/preview-template-checksums.txt" "$filename" sha512
unzip -p "$work/preview-template.tpz" templates/android_debug.apk > "$XDG_DATA_HOME/godot/export_templates/4.8.stable/android_debug.apk"
unzip -p "$work/preview-template.tpz" templates/version.txt > "$XDG_DATA_HOME/godot/export_templates/4.8.stable/version.txt"
test -s "$XDG_DATA_HOME/godot/export_templates/4.8.stable/android_debug.apk"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
test -n "$sdk"
sdkmanager --sdk_root="$sdk" --install "platform-tools" "platforms;android-36" "build-tools;36.1.0"
cat > "$XDG_CONFIG_HOME/godot/editor_settings-4.8.tres" <<EOF
[gd_resource type="EditorSettings" format=3]
[resource]
export/android/android_sdk_path = "$sdk"
export/android/java_sdk_path = "$JAVA_HOME"
EOF
# Debug signing is intentionally ephemeral. Never use this key for production.
keytool -genkeypair -keystore "$work/preview-debug.keystore" -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Shadow Entry Developer Preview"
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$work/preview-debug.keystore"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
cat > "$stage/export_presets.cfg" <<EOF
[preset.0]
name="Android Preview"
platform="Android"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="*.json,preview_payload.zip"
exclude_filter=""
export_path=""
[preset.0.options]
gradle_build/use_gradle_build=false
architectures/armeabi-v7a=true
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
version/code=${GITHUB_RUN_NUMBER:-1}
version/name="0.3.0-dev"
package/unique_name="com.shadowentry.v2.preview"
package/name="Shadow Entry V2 Preview"
package/signed=true
EOF
apk="$dist/ShadowEntry-V2-Preview.apk"
timeout 300s "$godot" --headless --path "$stage" --export-debug "Android Preview" "$apk" 2>&1 | tee "$dist/export.log"
test -s "$apk"
"$sdk/build-tools/36.1.0/apksigner" verify --print-certs "$apk"
"$sdk/build-tools/36.1.0/aapt" dump badging "$apk" > "$dist/apk-info.txt"
grep -F "package: name='com.shadowentry.v2.preview'" "$dist/apk-info.txt"
if grep -E 'SCRIPT ERROR|ERROR:|Parse Error:' "$dist/export.log"; then exit 1; fi
(cd "$dist" && sha256sum ShadowEntry-V2-Preview.apk > SHA256SUMS.txt)
echo "V2_ANDROID_PREVIEW_APK PASS size=$(stat -c%s "$apk")"
