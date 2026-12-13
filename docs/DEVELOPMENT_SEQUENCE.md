# V2 development sequence and quality gates

Director decision, 2026-12-13: develop step by step, with no abnormal animations, inconsistent assets, incorrect lighting or shadows. A step is a coherent deliverable, not a tiny experimental PR. Do not copy V1 gameplay or art. Do not advance the milestone simply because CI passes.

## 0. Engineering foundation
Complete the new asset Identity Maker and game architecture. Pin tools, validate source integrity, keep raw inputs and fixtures outside production. Require current green CI. Define reference evidence, physical scale, asset family, performance targets and review criteria before art production. Phase 0 PR #194 passed; PR #195 app/map foundation is still under verification.

## 1. Visual benchmark and map authoring
Create an original connected interior plan at metre scale, with correct walls, corners, openings, floors and ceilings. Build one canonical map format and editor/runtime path. Establish the gameplay camera and physical scene scale first. Select coherent, professionally authored, licensed architecture and furniture with compatible proportions, detail density and PBR maps. No exaggerated geometry, random material recoloring, stretched models, inconsistent pivots, clipping, or art substitutes presented as finished assets. Reuse the approved asset-family workflow, not isolated prop experiments. Keep technical fixtures out of the mission catalog.

Lighting gate: use a coherent scene-level light rig and renderer-supported features, plausible indoor/outdoor exposure, consistent light direction, believable soft/hard shadows where appropriate, contact depth, and stable material response. Verify shadow bias, absence of floating surfaces, light leaks, excessive darkness, flicker and corner transparency. Never compensate for a bad model with arbitrary per-object lights or resize actors to hide visual issues. Evaluate at the real gameplay camera, plus an oblique inspection view. Test device rendering, not just offline Blender previews.

## 2. Character and motion family
Choose complete compatible licensed operator rigs and authored locomotion sets before integration. Require consistent skin weighting, anatomy, footwear, equipment attachment, scale, ground contact and distinct stance profiles. Include idle, walk, backward, strafe, starts/stops, turns and later stance-specific clips. Use native animation blending and independent facing/movement. Inspect actual rendered motion from gameplay camera and close-up; reject foot skating, unnatural stepping, stretching, pose snapping, jitter, intersections, drifting weapons and inconsistent stance. Metrics and headless tests support but do not replace visual review. Do not recreate individual gait frames in a long series of speculative PRs. If the family cannot pass a coherent review, replace it or change the approach. Do not promote rejected art.

## 3. First playable benchmark
Combine the accepted environment and character candidates with a new native simulation: independent operators, continuous free-angle route drawing/editing, pause/resume, camera pan/zoom, door clearances and accurate world collision. Keep rendering, movement, vision, cover, touch ownership, planning and actor facing separate. No wall penetration, accidental path redraw, auto-detours, shrinking near walls or operator sticking. Present one substantial device build, not a model viewer. Validate touch input, frame time, memory, readability and animation in the actual mission.

## 4. Complete tactical foundation
Add contextual waypoint actions, fixed facing, look-at, slice-the-pie, wait/go-code, door interactions, perception and fog, AI, objectives, restart/replay, audio and status feedback. Add features in complete interaction groups, with regressions. Keep the original single-floor baseline and individual routes. No feature or art approval merely from a green build.

## 5. Content and release
Expand approved asset families and map editor, character variations, mission content and sound library. Verify Android app identity, signing and safe updates independently; no unreviewed publication. Optimize against measured target-device performance, not speculative visual downgrades. Review vertical slice, baseline completion, alpha, beta and release in order.

## Step exit rules
- Requirements and reference observations recorded; assumptions labeled.
- Functional automated tests pass at exact commit; resolve actual errors without suppressing checks.
- Review complete scene at fixed camera and actual device where the step needs it; evidence and limitations recorded.
- Assets licensed, physical proportions validated, consistent with accepted family and explicit review status.
- Visual defects that fail the gate are fixed or candidate rejected; avoid endless micro-corrections and do not advance prematurely.
- One substantial PR per coherent deliverable; batch related changes, reuse verified caches, avoid unnecessary APK/OTA and device requests. Report what is actually implemented, what remains, and why. No declaration of DK2 parity before comparable actual evidence.
