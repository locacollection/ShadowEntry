# P0 — verified baseline and reference-informed development plan

Baseline inspected: 12 December 2026 (Bahrain).
Main commit: `5e0b7bf14cf0be51cc0fe1bc4c97554c17d83e75`.

## Verified baseline

- Godot CI run 267: success (run 48787460292).
- Phase 0 Android fixture run 25: success (48787460399).
- Phase 0 asset lab run 25: success (48787460458).
- Signed Android artifact 16523678328: 201589015 bytes, not expired when checked.
- OTA artifact 16524267478: 142766197 bytes, not expired when checked.
- Existing Classic, Blender/Sage and Blender/Slate environment modes remain supported.
- PR 109 merged; PR 104 remains open and is outside this change.

The repository uses Godot 4.7.2, GL Compatibility, a Node2D main scene and a shared scale of 80 world units per meter. The existing standard wall width is 0.35 m; the body radius is 0.25 m. WorldScale also distinguishes the visual character size from collision clearance. The floor scene uses StaticBody2D collision; floor.gd draws wall faces and caps. Blender runtime furniture is already present in the CI pipeline, but does not imply a fully 3D game world.

scripts/tactical/route_validator.gd already provides swept circle checks, contact clamping and pointer-directed local sliding; scripts/tactical/route_editor.gd handles route composition and action index preservation. Do not replace these with speculative navigation changes. tests/movement_regression.gd and tests/ota_manifest.gd already run in CI; the movement suite also includes asset library checks. Preserve these tests and add targeted regression fixtures before changing behavior.

## Migration policy

Maintain the established 2D gameplay coordinate system as the source of truth until a separately tested conversion layer exists. A 3D visual pilot may map 80 gameplay units to 1 visual meter; do not globally change gameplay units, body radius, input transforms or collision masks. Keep Classic selectable and retain existing mission functionality. The pilot must use independently authored or licensed assets and must not include reference-game code, binaries, disassembly, models, textures, or animations. The reference research is static evidence from a modified package; it does not establish complete official runtime parity.

## Milestones

| Phase | Deliverable | Gate |
|---|---|---|
| P0 | Baseline record and regression inventory | Existing green CI and reproducible build recorded; physical-device metrics still required |
| P1 | Isolated visual-world pilot | Meter mapping, joined wall top/side surfaces, correct depth, collision/spawn consistency, independent Classic mode |
| P2 | Route editor improvements | Existing regression suite plus continuous-angle, wall tangent, blocked crossing, saved-path selection and undo cases |
| P3 | Simulation and original animation | Pause preserves simulation state; independent facing and movement; no visual scaling to bypass collision |
| P4 | Art and lighting | Cohesive licensed/original room sets, material reuse, layered terrain and bounded lighting cost |
| P5 | Audio and optimization | Spatial ambience, resource lifecycle, measured device frame time and memory |
| P6 | Integration | Green tests and signed APK; separate OTA/install verification; rollback artifact retained |

## Device baseline protocol

Use the existing DEV 267 build and record the actual installed commit/build identifier. Use the same device, graphics settings and room for each comparison. Capture Classic and one Blender environment at the same zoom, record character/furniture overlap and wall corners, and test route drawing along a wall and cancellation. Record frame-time/FPS and memory from a suitable profiler if available; leave unavailable values blank rather than inventing them. Compare future P1 results against this baseline, not against an assumed frame rate.

## Next implementation

P1 should start with an isolated meter-space mapping and original wall/depth test fixture, not a wholesale renderer migration. Determine feasibility on GL Compatibility before selecting any advanced rendering feature. Existing simulation, route editing, UI, environment modes and APK/OTA workflow must remain functional.

## Outstanding

Physical-device frame-time, memory, screenshot baseline and installed OTA state are unverified. CI success confirms only the tested build, not visual parity or device installation. Proposed dimensions and phase sequence are engineering choices subject to tests. No gameplay or renderer change is included in this baseline document.
