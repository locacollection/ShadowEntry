# Phase 0 integration into the original Shadow Entry
Director decision, 2026-12-11: continue locacollection/ShadowEntry, not the separate Native game prototype.

## Preserved baseline
Original game main at ab042e83f1b24b03c776ab535b3fe6835da979e5, Godot 4.7.2, package com.shadowentry.dev, existing 2D gameplay/3D projection architecture, existing scripts, scenes, live assets, movement regression suite and OTA ABI. The existing Godot CI workflow and signing cache are unchanged. The only export preset modification excludes the development-only dev folder; package identity and all other export settings stay unchanged. That change may trigger a full APK on main under existing policy.

## Integrated toolchain
Source: locacollection/Shadow_Entry_Native exact Phase 0 signoff commit 617b09064d1c5f09802c649a60c310ea715e9164 (PR #26; original environment and Android fixture #67 passed). 93 source files copied with exact matching Git blob SHAs into dev/phase0. This is an isolated asset and engineering laboratory, not a second game. It includes Blender 4.5.3 LTS, Python processing and tests, Poly Haven/CC0 intake, PBR materials, modular architecture, static mesh LOD/texture tiers, full-body rig and five-clip retargeting diagnostics, audio conversion and licensed candidates, glTF validation, publisher checksum checks, historical evidence and reference notes. The Godot 4.5.1 engine remains pinned **only for the laboratory and disposable Android fixture**; it does not downgrade or replace the live game's 4.7.2 engine. Actual integration to the game requires reviewing compatibility and testing its runtime.

Two adapted workflows run in dev/phase0, using separate artifact paths and the original pinned diagnostic tools. All previous game regression/OTA checks remain in Godot CI. The old Native automatic merge controller and its controller-specific tests are deliberately not installed: its workflow IDs and repository assumptions are incompatible. Existing scheduled development and verified PR merges continue; port a reviewed repo-specific controller separately if needed. Codex remains deferred. No paid service or proprietary reference assets are included.

## Acceptance
- Source-copy integrity: compare blob IDs with the exact source tree.
- Preserve original game files: scripts/, scenes/, assets/, project.godot, tests/, tools/, original Godot CI; keep signing/package/OTA identity.
- Exclude dev/ via .gdignore and export exclusion. Never ship laboratory candidates or raw inputs automatically.
- Require successful exact-head Godot CI, Phase 0 asset lab and Phase 0 Android fixture before merge. Verify main OTA/APK artifact separately if the old workflow publishes one.
- Existing Phase 0 results are historical evidence, not a new verification of this repository. Integration is pending CI and merge.
- After integration, follow docs/ART_DIRECTION.md: complete artist-authored, coherent bedroom benchmark with operator, architecture, furniture, materials and lighting; compare actual device captures to DK2. Do not restart gameplay, import the Native diagnostic game, or approve isolated props on CI alone.
