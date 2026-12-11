# Shadow Entry development standard
## Reference-first consistency
Door Kickers 2 is the primary reference for gameplay feel and interaction consistency. Shadow Entry remains an original police-themed, top-down, Android-first Godot game. Match verified behavior and usability rather than copying proprietary source, assets, branding, or exact artwork.

## Graphics asset standard
User direction (2026-12-10): prefer professionally made, externally sourced photographic textures and models over generated placeholder artwork. Choose CC0 or other verified game-compatible licenses; record original asset page, license, acquisition source and content hash in docs/ASSET_CREDITS.md before bundling. Keep DK2 as visual/reference material unless specific redistribution and reuse permission is established. Preserve collision and maintain adjustable performance settings. Actual device rendering must be tested separately from headless CI.

For every gameplay, UI, input, animation, camera, AI, or environment feature and bug:
1. Reopen the relevant user-uploaded DK2 configurations, localization, tutorial/gameplay recordings, or logs. Inspect surrounding interactions, not merely the named feature. Prefer direct evidence over earlier summaries. Use official documentation or current public sources where useful, separating community wishes from verified existing behavior.
2. Record evidence and uncertainty in the feature notes: configuration-confirmed, visually observed, user requirement, inferred design decision, or unknown. Do not present guessed native logic or parameters as recovered source.
3. Audit existing Shadow Entry behavior and related dependencies before changing code. Proactively identify adjacent missing controls and feedback needed for a complete interaction. Implement reasonable, supported companion behavior without requiring the user to report every detail individually. Preserve user-approved design differences and scope; document material assumptions.
4. Consider the full interaction lifecycle: available/disabled, selection, tap/hold/drag, multi-touch priority, preview, live/paused behavior, commit, cancel/undo, interruption, completion, active versus pending visual state, other operators, camera/zoom, collision and accessibility. Test normal and boundary cases relevant to that feature.
5. Use consistent visual language, reliable touch ownership and world-space geometry. Keep execution state separate from HUD, planned commands and temporary previews. Maintain existing features and Android responsiveness. Prefer reusable, data-driven systems rather than isolated hard-coded special cases.
6. Add targeted regression tests and run the existing suite. Merge only the exact green PR head. Use the OTA-first workflow for compatible resource changes, APK for native/bootstrap changes. Verify actual main artifact availability before announcing a release. Headless tests are not device validation; disclose that distinction. Do not claim automatic background work or unverified publication.

## Baseline interaction checklist
- Draw paths at free angles, respect obstacles, support continuous wall-edge drawing.
- Editing a route: preserved prefix, red discarded suffix and its actions during draft, commit only on release, restore original plan on second-finger cancellation.
- Selected and unselected operators: distinguish highlight, retain readable routes, endpoints, pending actions and active focus.
- Aim gesture: Look -> Pie -> Fixed cycle on secondary touch, primary finger retains target, release saves. Keep actual heading and desired point distinct.
- Camera: independent pan/pinch, quick zoom, play/pause shortcut, no accidental route changes. Gesture priority must be explicit.
- Moving-operator edit: pause before editing, anchor to actual position, remain paused after commit or cancel, explicit Play. Initial idle live-route behavior retained unless further reference evidence/user direction changes it.
- All operator plans and execution states independent; global pause consistent.
- As new mechanics arrive, extend this checklist and the existing regression suite. Do not introduce speculative exact timings; tune against evidence and device testing.

See docs/SHADOW_ENTRY_FEATURE_ROADMAP.md for larger milestones and docs/REFERENCE_AUDIT_2026-12-09.md for scope of previous source audit. This file establishes the user's standing reference-first requirement; it does not claim complete parity or that all uploaded material has been inspected.

## Director-approved Phase 0 integration (2026-12-11)
Primary repository is locacollection/ShadowEntry. Continue this game's existing architecture, gameplay, assets and OTA rather than the discontinued Native prototype. The isolated dev/phase0 lab contains verified historical development infrastructure; its archived instructions refer to the source project and do not override this file. Read docs/PHASE0_INTEGRATION.md for scope and acceptance. Keep live Godot 4.7.2 and package/OTA identity. Require original Godot CI plus both new lab checks for integration. Preserve DK2-level visual quality target, room-first licensed art, existing controls, no paid services or Codex. Never bundle raw lab assets or replace the game with diagnostic fixtures.
