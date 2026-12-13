#!/usr/bin/env bash
set -euo pipefail
output="${1:?output path required}"
archive=blender-4.5.3-linux-x64.tar.xz
# Pinned from the publisher-verified download in V2 Phase 0, PR #194,
# successful workflow run 49127600313 (2026-12-13).
expected=975c58fcb244273838534bba771e64ad87739216b0f9b39a888531a49a72d845
verify_archive() {
  local file="$1"
  [ -s "$file" ] &&
    printf '%s  %s\n' "$expected" "$file" | sha256sum --check --status &&
    xz -t "$file"
}
mkdir -p "$(dirname "$output")"
# A pinned, integrity-checked cache needs no live checksum server.
if verify_archive "$output"; then
  printf '%s  %s\n' "$expected" "$output" > "$output.checksum"
  echo "Reusing verified Blender archive (pinned SHA-256)"
  exit 0
fi
for base in https://download.blender.org/release/Blender4.5 https://mirror.blender.org/release/Blender4.5 https://mirrors.zju.edu.cn/blender/release/Blender4.5; do
  echo "Trying Blender distribution: $base"
  rm -f "$output.part"
  if curl --fail --location --retry 2 --connect-timeout 20 --max-time 300 -o "$output.part" "$base/$archive" && verify_archive "$output.part"; then
    mv "$output.part" "$output"
    sha256sum "$output" | tee "$output.checksum"
    exit 0
  fi
done
rm -f "$output.part"
echo "::error::No Blender archive matches the pinned publisher SHA-256"
exit 1
