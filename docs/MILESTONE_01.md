# Milestone 01 — playable reference environment

Deliver a compact original indoor police-training scenario (one connected bedroom/hall or similarly sized interior) that can be played on Android, rather than a separate model viewer. Select and approve a cohesive set of licensed architecture, furnishings, operator model and locomotion animations together. Do not ship unapproved primitive art or motion placeholders.

Implementation groups, developed together:
1. Foundation: new 3D world, orthographic camera, metre scale, coherent visual target, modular scene/data layout and independent collision/visibility/cover. Validate a room plan, human scale, door clearance and spawn placement.
2. Characters: compatible complete animation set, normal scale, stance-independent movement/facing interface, stable idle/walk/back/strafe/start/stop/turn playback. Use native clip blending; don't manually construct every gait unless a justified, bounded investigation is needed.
3. Interaction: select operator, draw/edit valid free-angle paths, stop at walls, move through valid doorways, pause/resume, camera controls. Start with multiple independent operators; no group routing.
4. Presentation: final-quality candidate room lighting, cutaway wall thickness, real furniture occlusion, consistent surfaces and camera readability. Basic UI and sound feedback. Keep art quality visible at actual play zoom.
5. Review: headless scene and movement tests, no script errors, verified Android packaging and original licensed assets, one real device demonstration covering all above. Record FPS/frame time and memory on the target phone. Compare scene quality and feel to the reference, not just asset metrics.

Acceptance: operators and environment are proportionate, no clipping/spawn overlaps, no wall penetration or near-wall shrinking, valid routes stay editable and free angle, locomotion looks natural at gameplay zoom, scene is visually cohesive, touch controls respond predictably. No claim of full DK2 parity. A director device review is the visual acceptance gate. If a candidate fails, report the reason and select a better solution instead of opening a long series of tiny animation PRs.

After milestone 01: expand tactical planning (fixed facing, look-at, slice-the-pie, contextual actions and doors), perception/AI/objectives, complete content library, then vertical slice, baseline completeness, alpha, beta and release. Parallelize art, gameplay and testing within meaningful deliverables, not disconnected experiments.
