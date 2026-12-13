#!/usr/bin/env bash
set -euo pipefail
output="${1:?output path required}"
archive=blender-4.5.3-linux-x64.tar.xz
# Fetch the publisher manifest from official Blender domains only.
manifest="$output.publisher.sha256"
rm -f "$manifest"
for publisher in https://download.blender.org/release/Blender4.5 https://mirror.blender.org/release/Blender4.5; do
  if curl --fail --location --retry 1 --connect-timeout 15 --max-time 45 -o "$manifest.part" "$publisher/blender-4.5.3.sha256"; then
    mv "$manifest.part" "$manifest"
    break
  fi
done
test -s "$manifest"
# Reuse a cached archive only after checking the official publisher manifest.
if [ -s "$output" ] && python3 tools/verify_release_checksum.py "$output" "$manifest" "$archive" sha256 > "$output.checksum" && xz -t "$output"; then
  echo "Reusing verified Blender archive"
  exit 0
fi
for base in https://mirror.blender.org/release/Blender4.5 https://download.blender.org/release/Blender4.5 https://mirrors.zju.edu.cn/blender/release/Blender4.5; do
  echo "Trying Blender distribution: $base"
  rm -f "$output.part"
  if curl --fail --location --retry 2 --connect-timeout 20 --max-time 300 -o "$output.part" "$base/$archive" && python3 tools/verify_release_checksum.py "$output.part" "$manifest" "$archive" sha256 > "$output.checksum" && xz -t "$output.part"; then
    mv "$output.part" "$output"
    sha256sum "$output"
    exit 0
  fi
done
rm -f "$output.part"
echo "::error::All Blender distribution endpoints failed"
exit 1
