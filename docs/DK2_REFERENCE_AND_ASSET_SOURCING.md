# DK2 research and V2 asset sourcing — 2026-12-13

## Directly inspected private reference evidence
Source: user-supplied extracted text in Dropbox, Termux-ChatGPT/results/DK2-Readable-References-V2. Exact files reopened:
- entities/interior.xml.part001.txt: entity definitions associate reusable model files and separate diffuse textures, editor categories, placement height, movement-blocking flags, material breakability references, reflections and specular parameters. Some alternate appearances reuse the same geometry with different textures. These are observations of declarations, not recovered native implementation.
- entities/interior.xml.part003.txt: distinct kitchen and living-room entities and chair variants. The editor tags identify useful semantic groupings.
- material_properties/materials.xml.part001.txt: surface/material categories associate footstep sounds, damage effects/sounds and debris sounds. Rendering material and simulation/audio semantics therefore warrant separate data contracts in V2.
- Archived docs/REFERENCE_AUDIT_2026-12-09.md and docs/ART_DIRECTION.md reopened for prior context. Their earlier observations are historical evidence, not proof of current engine algorithms.

V2 design decision: separate asset geometry ID, appearance variant ID, placement/pivot, approved physical dimensions, movement/vision/cover channels, surface material and audio/effect references. Reuse geometry for explicitly approved compatible material variants; never duplicate objects solely for color. Keep gameplay and visual flags independent. No DK2 source XML, mesh, texture, audio or exact settings imported. Exact internal lighting, shadow rendering, skeletal interpolation and native behavior still unknown. Continue reference research alongside development; record file, observation, inference, uncertainty and applicable V2 design choice. Research is for the user's private reference, not copying proprietary content.

## Sourcing policy
Use actual artist-authored models where available, custom architecture and gap-filling models from Blender, and photogrammetric PBR textures. No low-quality generated fallback promoted as final artwork. Prefer coherent asset sets and actual source dimensions, not arbitrary scaling. Source candidates below are not visually approved.
- Poly Haven source/license: https://polyhaven.com/license ; API: https://polyhaven.com/our-api (free for commercial use per July 18 2026 notice, required distinctive User-Agent and clear Poly Haven credit for live API usage). Intake outputs credit and per-file digests.
- Bedroom surface candidates: https://polyhaven.com/a/wood_floor (provider physical width 1.7 m), https://polyhaven.com/a/plaster_grey_04 (candidate clean plaster; use provider physical dimensions, not guessed repeats).
- Small furniture candidate: https://polyhaven.com/a/painted_wooden_nightstand . Inspect dimensions, source texture maps, style and wear before selection. https://polyhaven.com/a/alarm_clock_01 is optional dressing. The vintage daybed previously had a narrow footprint and is not a substitute for a proper double bed.
- A modern double bed, matching wardrobe, door/window modules and operator family still need actual selection and review. Candidate packs from other providers require independent source/license/quality checks. Do not use the ornate Gothic bed as a modern bedroom placeholder.

## Operational commands (from repo root)
```sh
python dev/production/tools/polyhaven_intake.py wood_floor material .work/sources/wood_floor
python dev/production/tools/polyhaven_intake.py plaster_grey_04 material .work/sources/plaster_grey_04
python dev/production/tools/polyhaven_intake.py painted_wooden_nightstand model .work/sources/painted_wooden_nightstand
```
Intake validates provider type where supplied, source identity, required material maps or glTF dependency declarations, file byte limits, provider MD5 and local SHA-256. Outputs immutable candidate manifests in quarantine. Originals are untouched. Material data remains outside runtime. Subsequent source GLB conversion, semantic role assignment, Identity Maker processing, actual visual review, catalog registration and scene composition are separate explicit gates. Do not assert quality or approval from source download.
