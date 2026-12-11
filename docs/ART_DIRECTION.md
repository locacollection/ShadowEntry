# Shadow Entry visual standard (SE-VIS-01)

## Target

A coherent realistic/semi-realistic tactical world viewed from the gameplay camera.
Door Kickers 2 is a reference for readability, material cohesion, world scale and top-down composition, not a source of redistributed models or code. All assets must have verified redistribution rights. No paid asset acquisition without explicit permission.

## Art direction

- Treat each room as a complete visual composition, not a collection of independent asset upgrades.
- Model real-world proportions with clean silhouettes, restrained bevels, credible thickness and believable wear. Avoid exaggerated shapes, lumpy reconstructions, toy-like materials and extreme photoreal detail mixed with simple cartoon geometry.
- Use one metre scale, grounded pivots, explicit facing and separate render/collision/vision shapes. Keep door leaves and frames separate, with authored hinges.
- Use consistent physically based materials: color/albedo without obvious baked directional lighting, appropriate roughness, nonmetallic wood/fabric/plaster, metallic surfaces only where appropriate, coherent normal map intensity.
- Use natural, restrained colors and comparable surface-detail density across characters, weapons, architecture, props, floors, vegetation and effects. Avoid forcing all surfaces to one color or material.
- Use a common indoor/outdoor lighting and shadow system. No asset-specific brightening to hide material errors; local corrections must be documented.
- Review at actual gameplay zoom, close zoom and alternate camera angle when supported. Correct models before optimizing. Choose texture and triangle budgets from measured frame time, silhouette and visible detail, not a blanket low-end cap.

## Production workflow

1. Establish one reference room containing an operator, walls, flooring, door, window, furniture and small props, under production lighting. Bedroom first, then kitchen, living/dining, exterior. Keep this as a visual regression baseline.
2. Prefer cohesive artist-made packs with verified license and source, then fill gaps using models matched to the pack. Original accurately modeled geometry is acceptable. Single-image generated trials are rejected unless later evidence shows quality matching the baseline.
3. Record semantic identity, provenance/license, dimensions, pivot/orientation, material map types, triangle counts and review state for each candidate. Never infer model identity solely from download order.
4. Stage candidates in the asset library. Review side-by-side with the room and operator; check materials, proportions, silhouette, detail density, top-down readability and collision clearance.
5. Approve a coherent room set together. Until approval, preserve stable gameplay fallbacks and leave candidate assets library-only. Approval requires actual device evidence, not only successful import or CI.
6. Run movement, rendering and OTA checks; inspect screenshots and measure Android frame time. Record remaining differences before replacing another room.

## Current baseline and decisions

- Existing live assets are provisional, not evidence of final art approval.
- Four Stable Fast 3D trials failed visual quality; retained for comparison only.
- Do not add more isolated furniture replacements before a matching room set is reviewed.
- DK2 entity reference inspected: explicit scale, material type, diffuse texture/color, attachment slots and independent shadow/ambient-occlusion controls. These support our architecture decisions; they do not establish ownership of third-party assets or a numerical fidelity target.
- Next deliverable: an original, licensed, visually cohesive bedroom benchmark and asset/material audit. Compare with an operator and adjacent architecture before broad rollout.

## A1.10: Bedroom benchmark, first Phase 0-assisted review
Phase 0 integration merged in PR #99 at 626431689c43b3f6bcce53204f608a4411aee1b7. Use the isolated development lab to stage a room set before changing live art. SE-BEDROOM-01 is tied to the original bedroom rectangle (512 × 242 units, 80 units/m), door/window centers, bed and cabinet footprints. Acquire Poly Haven vintage_day_bed, drawer_cabinet, painted_wooden_nightstand and alarm_clock_01 via provider-verified bundles, and reuse the original pinned BAMEN soldier candidate for human scale. The wood floor uses the lab's checked PBR candidate; walls use the existing licensed grey plaster diffuse. Cutaway wall/door/window geometry is a review proxy, and new nightstand/clock placements are proposed, not live-map placements. Keep native model scale and record actual dimensions, triangle counts, footprint mismatches and overlap; never silently rescale for collision. Render top, oblique and detail images under one lighting setup. This is a first offline art review, not a Godot screenshot, final police uniform, accepted room, or DK2 parity claim. No live scene, assets, gameplay, or renderer changes. CI must produce real images, reports and source provenance before director review; revise the composition and choose compatible assets, then test a complete room inside the existing Godot renderer on Android.

First render attempt (asset lab #3) stopped on 3.0179 m evaluated soldier bounds after the four licensed props imported successfully. Original licensed_character.gd explicitly normalizes the source mesh to 1.80 m before playback. The revised offline review measures actual evaluated vertices, records source rest size, applies the same uniform rest-height target, then checks the idle pose without further scaling. An invalid idle pose is reported and replaced by the calibrated rest pose for diagnostic review only. Furniture scale remains untouched. No live changes or skeletal approval.

## A1.11 live architecture and surface quality pass (director reference captures)
Eight supplied DK2 screenshots show a consistent architectural section treatment (dark marked wall tops with contrasting narrow perimeter), textured vertical plaster, pale jambs, restrained material variation, believable furnishings and coherent indoor/outdoor illumination. Blue and warm visibility regions are observed but their exact cause and shader logic are unknown; do not confuse them with proven physical light. This pass targets the original live shared 3D renderer, not another diagnostic game. Use an original world-space anti-aliased cutaway shader and batched perimeter mesh, preserve wall union, height, openings, door hinge and occlusion geometry; neutralize plaster/wood palette, use full matched 1K CC0 Poly Haven wood_floor, floor_tiles_06 and grey_plaster_03 maps with provider size/MD5 and SHA-256 provenance. Preserve the old local fallback and existing terrain maps; do not use proprietary art. Texture repeat widths 1.7m wood and 2m tile are provisional review choices; actual physical tile dimensions are not verified. No gameplay or native ABI changes. This is the first live architecture/material batch, not total graphics parity, character/prop overhaul or a finished lighting system. Device screenshots at matching zoom and performance remain mandatory.

## A1.12 live interior depth and furnishing detail
Device screenshot DEV #249 / bbb8532 confirms the cutaway marks and new indoor surfaces are visible. Remaining gaps: sparse bedroom, box-like bedding, flat contact at wall/prop bases, mismatched furniture tones. The measured vintage_day_bed source is 1.973 x 0.855 x 1.127 m and the drawer cabinet 1.141 x 0.488 x 1.881 m (Blender X/Y/Z); a narrow daybed and tall cabinet are not equivalent to the current double bed and low cabinet. Keep both library-only rather than distort geometry or introduce collision/occlusion mismatches. First coordinated live bedroom detail pass: a low-poly authored draped cloth mesh within the existing footprint, toned linen, bedroom rug, matching licensed carpet PBR (Poly Haven dirty_carpet), and room-wide static contact shading using a single bounded max-coverage image. This is a contact approximation, not screen-space AO or global illumination. Slightly reduce uniform ambient fill and balance bedroom/kitchen lights. No new furniture collision or operator changes. Device visual review, actual GPU performance and the full high-quality character/furniture overhaul remain pending. The bedroom still needs an appropriate artist-authored double bed/cabinet set; do not claim finished art or DK2 parity.

## A1.13 scanned furnishing materials
Apply matched 1K diffuse, GL normal and roughness maps from CC0 Poly Haven cotton_jersey and rough_linen to the live authored furniture materials, including the double bed. Both sources describe a 0.3 m texture swatch; use approximately 3.3 repeats per metre for bedding. Keep muted dye tints and reduce over-dark wood tint; verify visual color on device. Existing imported furniture retains its own authored materials. The current tested render meshes, collision, navigation and occlusion volumes are unchanged. The modern_wooden_cabinet (2.4 m wide, 25K triangles) is a review candidate only, not approved for the existing cabinet. No suitable replacement double bed has been verified. New texture maps are downloaded with the existing provider size/MD5 checks and SHA-256 manifest; retain local fallback. No claim of graphics parity or device performance before visual testing.
