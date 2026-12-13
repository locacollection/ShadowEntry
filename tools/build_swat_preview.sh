#!/usr/bin/env bash
# Reproducible, isolated preview packaging. No production operator replacement.
set -euo pipefail
cd "${GITHUB_WORKSPACE:-$(pwd)}"
workspace="$PWD"
work="$(mktemp -d "${RUNNER_TEMP:-/tmp}/swat-preview.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
out="$work/out"
fixture="$work/fixture"
mkdir -p "$out" "$fixture/scripts/rendering" "$work/npm"
python3 -m pip install Pillow==11.3.0
python3 tools/package_free_operator.py --output "$out"
echo 'd1bfb58de1b255e10846e5fd5ad8137e78cf4c7bfa22d26d4ba74cb28a01da1d  swat_candidate.glb' | (cd "$out" && sha256sum -c -)
cp tools/optimize_free_operator.mjs "$work/npm/"
(
  cd "$work/npm"
  npm install --no-audit --no-fund --save-exact @gltf-transform/core@4.1.1 @gltf-transform/extensions@4.1.1 @gltf-transform/functions@4.1.1 meshoptimizer@0.22.0
  node optimize_free_operator.mjs "$out/swat_candidate.glb" "$out"
)
echo '810af788a0053a41a55098dfeca7e1e81c0ee3dc0266b71d44fdb3b3b232ea78  mobile-balanced.glb' | (cd "$out" && sha256sum -c -)
printf 'config_version=5\n[application]\nconfig/name="SWAT library fixture"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n' > "$fixture/project.godot"
cp "$out/mobile-balanced.glb" "$fixture/"
cp assets/characters/licensed/soldier.glb "$fixture/"
cp tools/retarget_swat_candidate.gd "$fixture/"
cp scripts/rendering/{skeletal_compatibility,cpu_skin_diagnostic,skeletal_foot_placement}.gd "$fixture/scripts/rendering/"
timeout 180s godot --headless --path "$fixture" --editor --import > "$work/import.txt" 2>&1 || { tail -n 100 "$work/import.txt"; exit 1; }
timeout 240s godot --headless --path "$fixture" --script res://retarget_swat_candidate.gd 2>&1 | tee "$work/retarget.txt"
grep -F 'SWAT_RETARGET_RESULT failures=0' "$work/retarget.txt"
if grep -nE 'SCRIPT ERROR:|(^|[[:space:]])ERROR:|Parse Error:' "$work/import.txt" "$work/retarget.txt"; then exit 1; fi
dest="$workspace/assets/characters/swat_preview"
mkdir -p "$dest"
cp "$out/mobile-balanced.glb" "$fixture/retargeted_swat_library.res" "$dest/"
cp "$out/source-license.txt" "$dest/CREDITS.txt"
printf '\nShadow Entry modifications: texture resizing, mesh simplification, normalized preview scale and animation retargeting.\n' >> "$dest/CREDITS.txt"
cat "$workspace/assets/characters/licensed/CREDITS.txt" >> "$dest/CREDITS.txt"
test -s "$dest/retargeted_swat_library.res"
echo "SWAT_LIBRARY_ASSETS_READY"
