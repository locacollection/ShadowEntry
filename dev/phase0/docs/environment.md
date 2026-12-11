# Phase 0 environment gate
Status: technical environment gate satisfied on PR #25 merge e751b04023a01c901b4c197cba9665ff91b7f24f, subject to merge of this signoff record. Game director explicitly deferred Codex on 2026-12-11. Phase 1 may begin after signoff merge.
Pinned candidate toolchain: Godot 4.5.1 stable (matching export templates), Blender 4.5.3 LTS, Java 17, Android SDK platform 35/build tools 35.0.0, Khronos validator 2.0.0-dev.3.10. Versions selected for reproducibility, not asserted latest. Review patch/security upgrades before production. Hosted Ubuntu runner; free allowance only; no paid runners. FFmpeg and Python runner dependencies report versions.

## Verified gates
- [x] GitHub repository access and clean restart; private Dropbox reference access.
- [x] Context7 Godot documentation access.
- [x] Reproducible environment and Android CI for verified main through PR #11 (runs 48700986645 and 48700986626).
- [x] Godot headless 3D import and signed disposable Android debug APK with signature/integrity checks; PR #3 runs 48678371977 and 48678371961.
- [x] Blender headless export, geometry inspection and Khronos GLB validation. See PRs #2–#8 and #11. Negative joint-map test also passed in #11.
- [x] Basic FFmpeg conversion fixture passed in prior environment runs. Diagnostic event library verified separately in PR #12.
- [x] Poly Haven CC0 source discovery, actual candidate acquisition and dependency/hash validation; PR #5 runs 48680262723 and 48680262674. PBR candidate acquisition in #7.
- [x] Automated previews without optional denoising; shared scene fixture and metric modular geometry validated in PRs #6–#8. Not visual approval.
- [x] Static geometry LOD and texture tier processing, import checks, preview generation; PR #9 runs 48697317488 and 48697317533. Not measured GPU compression or FPS.
- [x] Diagnostic character rig, skin and animation import checks; PR #10 runs 48699818960 and 48699818923.
- [x] Restricted animation transfer across matched axes/hierarchy with different names/scale; PR #11 runs 48700986645 and 48700986626.

## Outstanding
- [x] Diagnostic audio event library and stream/bus checks: PR #12 corrected head 8d36eb774d6e4f92a81425ea427573a116abede3 passed environment run 48702934972 and Android run 48702934790; merged f697be2c857e3c6c78028403ad2b7173deded90d.
- [x] Download and technically inspect quarantined Kenney interface and OpenGameArt footstep candidates; PR #13 runs 48705194585 and 48705194606 passed. Evidence artifact 16483357077; metadata and hashes recorded, not production approval.
- Phase 4 acceptance: inspect per-file rights and listen to candidate audio; existing evidence includes 100 Kenney and 78 OpenGameArt clips. No approved production sounds.
- [x] Event-driven verification controller code and policy tests: PR #14 runs 48704110119 and 48704110159 passed; merged 880e505c7704a7b325cc116397bfb660feea2723.
- [x] Live controller merged exact-head PR #15 and #17 via github-actions[bot]. Automatic coding trigger remains unverified; workflow-changing PRs require independent review.
- [x] Actual licensed animation and full-body character candidates downloaded and technically verified: PR #23 runs 48719122511 and 48719122575. Explicit 53-joint mapping onto 65-joint rig, five source-authored rotation/pelvis motion clips, full-body import, sampled playback, and deformation. General-purpose retargeting, directional coverage, rights and production review remain future work.
- [x] Evaluate remaining provider documentation and document justified scope deferrals: docs/provider-scope.md. Actual connectivity/authentication not verified for deferred sources.
- Deferred by game director: authenticated Codex execution is optional and unverified. Existing ChatGPT/GitHub coding workflow verified.
- Phase 4/5 acceptance: approve production asset family, audio, character movement and visual quality in actual authored environment. Technical pipeline validation is separate; candidate catalog remains unapproved.
- Phase 2 acceptance: device runtime/renderer performance; user confirmed installation of earlier disposable APK, not gameplay or FPS.
- [x] Publisher-checksum hardening verified by PR #25 environment run 48722529971 (53 tests passed) and Android run 48722530025, exact head f38833c9079c3fe4be2419d8f4db0d6ee5f27fec; merged e751b04023a01c901b4c197cba9665ff91b7f24f. Security and retention review in docs/toolchain-security.md; durable evidence in docs/evidence/phase0-verification.json.

## Direct visual evidence review (PR #23)
Inspected all 11 actual PNGs in artifact 16490280767, environment run 48719122511, after the full-body and pelvis fixes. Rest model height 1.8195868 m; three skin meshes; 65 bones; five clips; 125 sampled poses, no skeletal failures. Standing idle pelvis Y 0.898–0.907 m; crouch idle 0.470–0.479 m. Blender mesh minimum relative to rest ground: idle -0.005 to -0.003 m; walk -0.006 to +0.003 m; crouch idle +0.009 to +0.010 m; crouch forward +0.008 to +0.026 m; jog +0.064 to +0.164 m at five sampled fractions (not continuous contact analysis). Still images show a complete artist-made base character and distinct poses. This demonstrates the technical pipeline; style is not final police art, continuous motion and foot contact unapproved. Do not spend Phase 0 polishing individual clips or making production assets. Preserve these metrics and review source assets during the appropriate production gate.

## Remaining environment-specific gates
No remaining mandatory environment execution gate except merging this signoff record after CI. Codex is explicitly deferred, not verified; do not imply a deployed coding agent. Residual security and production risks are tracked at later acceptance gates. Consolidate related changes per PR, use fast local/unit preflight where available, keep required full environment and Android workflows for merges. Do not skip or weaken verification to save time.

## Sources and evidence
https://docs.godotengine.org/en/4.5/tutorials/export/exporting_for_android.html
https://docs.godotengine.org/en/4.5/tutorials/editor/command_line_tutorial.html
https://godotengine.org/download/archive/4.5.1-stable/
https://download.blender.org/release/Blender4.5/
https://github.com/KhronosGroup/glTF-Validator/blob/main/node/README.md
https://polyhaven.com/our-api
https://github.com/Poly-Haven/Public-API/blob/master/ToS.md
GitHub Actions run IDs above can be opened at https://github.com/locacollection/Shadow_Entry_Native/actions/runs/<id> .
