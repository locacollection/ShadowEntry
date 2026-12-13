# Phase 0 V2 — integrated production foundation

## Decision and audit
The archived Phase 0 (docs/PHASE0_INTEGRATION.md) had 93 copied source files, Blender 4.5.3, Godot 4.5.1 diagnostic fixtures, glTF validation, asset previews, Poly Haven intake and Android smoke tests. Actual game was Godot 4.7.2. Its asset tools were isolated and often reviewed single models; the game accumulated candidate-specific scripts and repeated full builds. V2 keeps the useful checksum/validation discipline, not old gameplay, old assets, or mismatched diagnostic engine. No claims that previous visual assets were approved.

## Asset Identity Maker
"Identical" means a coherent family (shared physical scale, orientation, palette, material-role rules and visual density), not flattening all surfaces, duplicating third-party work or making unrelated assets literally identical. Preserve authored geometry, UVs, skinning, animations, texture detail and relative proportions; refuse ambiguous mappings instead of guessing. Asset spec explicitly maps imported material names to semantic roles. Family definition sets role-appropriate roughness/metallic ranges, budgets, palette variants and style version. Normalize at import with one root transform; never scale characters near walls or stretch one dimension. Preserve textured albedo/roughness maps, and only recolor explicit solid-color materials; textured variants require a separately authored/reviewed texture. Artist review is required for silhouette, detail, UVs, normal maps, style matching and animation quality.

## Operational pipeline
1. Acquire from a verified licensed source (download manually or approved provider adapter); keep originals outside game. Specify author, source/license URL, license, rights-review reference and SHA-256. The tool checks declared provenance and bytes, not the legal truth of a URL.
2. Run asset_pipeline.py build with a family, asset spec, source GLB, local Blender, Khronos validator. Fail closed on mismatched source, missing roles, unsupported variant, invalid transforms, budget, dimensions, skin or missing animation set. Create normalized GLB, report, fixed-light orthographic previews and content-bound manifest in staging. Source remains untouched.
3. Review all required assets for a complete room together. Compare against the style target and gameplay camera. Record evidence and explicit director decision; approval is separate from candidate generation. The review CLI binds each exact manifest digest plus evidence digest to the set, never auto-approves from CI. Approval record alone is not device testing.
4. Verify staged bundles and review again before promotion. Promotion is deliberately not automatic in this first batch: implement a controlled Godot import/registry after real assets and a complete room review. No raw or staging files enter the export.
5. Run game headless checks, Android build and target-phone visual/performance acceptance at meaningful milestones. Keep signing/OTA separate until reviewed; no unverified APK or bypass. Reuse exact input and tool hashes to avoid repeated bakes. CI first validates contracts and a tiny imported fixture; no bulk downloads or APK on every change.

## Toolchain and integration status
Pinned Blender 4.5.3 LTS and game-aligned Godot 4.8 Stable (migration from 4.7.2, 2026-12-13; validation pending), Python 3.12, Node 22 and Khronos gltf-validator 2.0.0-dev.3.10. CI checks real Blender export, official validator and Godot import of the resulting GLB, plus unit regressions. Checksum verification precedes tool execution. Blender, Godot, Android SDK/JDK/ADB, glTF validator, FFmpeg, GitHub, Dropbox and licensed source services remain free-tool choices; only the implemented paths are claimed here. No live provider API adapters, automatic room compositor, external service authorization, animation graph generation, LOD authoring, Android signing or OTA in this batch. Those are planned follow-up components, not invisible completed work.

## Commands
From repo root:
```sh
python -m unittest discover -s dev/production/tests -v
python dev/production/asset_pipeline.py build --family dev/production/families/interior_v1.json --spec /path/asset.json --source /path/original.glb --out .work/staging/chair --blender /path/blender --validator dev/production/validate-glb.cjs
python dev/production/asset_pipeline.py verify --bundle .work/staging/chair
python dev/production/asset_pipeline.py review --family dev/production/families/interior_v1.json --bundle .work/staging/bed --bundle .work/staging/cabinet --bundle .work/staging/door --bundle .work/staging/operator --bundle .work/staging/wall --bundle .work/staging/floor --evidence /path/review-record --reviewer "Director" --decision approved --out .work/review.json
```
The review command records an explicit human decision, not an authenticated signature; never submit approval on behalf of the director. Review requirements come from the selected family. Install validator locally with npm install --prefix .work/validator --no-audit --no-fund gltf-validator@2.0.0-dev.3.10 and set NODE_PATH to its node_modules. For fixture-only checks use the separate fixture family. Keep all work under .work or outside the repository.

## Next milestone
Bring in real licensed cohesive assets, add the room composition review, integrate actual Godot import and data definitions, assemble the first playable environment and complete character animation family. Use a single meaningful development milestone, not separate PRs per material or animation.
