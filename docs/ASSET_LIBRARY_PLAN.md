# Asset-first development
A0.1–A0.8 precede new campaign maps. The asset catalog is scripts/assets/asset_catalog.gd.

## Inventory
21 Ogg files: 17 Kenney CC0 clips (Impact Sounds, Interface Sounds, RPG Audio, via Mcamento8/open-game-sfx-index) and 4 processed CC0 field recordings (see per-entry original creator, source and derivative-source records).
9 previously imported Poly Haven texture maps, 6 original furniture types, 12 original architectural types, and 18 interior prop types, and 16 outdoor prop types, and 9 vehicle types, 7 character presets, and 6 animation clips, and 10 visual effect types.
Architecture: scripts/assets/architecture_models.gd. Dimensions in metres, Y up, X width, Z depth, local origin at footprint centre on ground. Roof height is relative to roof placement elevation. Openings and stairs require map-owned state/collision/links; solid static modules expose rectangular proxy footprints. Models have not been visually approved; current map unchanged. Use existing licensed material maps; do not copy DK2 proprietary art.

## Next
C0.2 map loader after A0.9 browser verification and visual/audio review.
Require stable IDs, attribution, scale, material and placement metadata, previews and visual/audio review. Keep assets loaded on demand and validate on Android.
## A0.4 interior assets
`interior_models.gd` provides kitchen appliances, bathroom fixtures, office furniture, residential storage, shop counters and industrial racks. Uses original parametric geometry, cached mesh/material resources and existing licensed timber and cotton normal maps. All models expose metre dimensions, stable IDs and conservative rectangular footprints. No automatic collision or map placement. Visual review pending.

## A0.5 outdoor assets
`outdoor_models.gd` builds 16 types: broadleaf, pine and palm trees, shrubs, hedges, batched grass, planters, streetlight, bench, wheelie bin, dumpster, bollard, concrete barrier, pallet, curb and paving. Deterministic seeded vegetation, mesh/material reuse, tree trunk footprints separate from canopies, passable grass/curbs/paving and a streetlight socket for future map-owned lights. Models are original simplified geometry using existing licensed wood/concrete textures. No new scanned vegetation, terrain blend shader, actual light emission to surroundings or runtime map integration yet. Review visuals and performance in the future asset browser.

## A0.6 vehicle assets
`vehicle_models.gd` provides sedan, hatchback, SUV, police sedan, police SUV, cargo van, pickup, delivery truck and abandoned sedan. Original bevelled body shells, sloped glazing, wheel/rim meshes, mirrors, bumpers, lights, generic paint and static police lightbars. Metres, Y up, front +Z; centred footprint metadata. Material and mesh caches share resources. These are static props with no driving, animated lights, interiors, wheel arches or installed collisions; visual review pending.

## A0.7 character and animation assets
`character_models.gd` provides three police and four civilian appearance presets with shared body mesh profiles, clothing material variants, headwear, independent articulated shoulder/elbow/hip/knee/ankle pivots and height metadata. `character_animations.gd` supplies six in-place animation resources (idle, walk, jog, look around, wave, sit) with a reusable AnimationPlayer for asset previews. These are original rigid-part meshes and keyframed joint-node animations, not imported skinned skeletal models or motion capture. The existing gameplay rig, movement, collision and AI remain unchanged. Visual approval pending.

## A0.8 effects library
Original layered CPU particle effects for environmental previews: ambient dust, dust puff, smoke, glass debris, surface debris, sparks, rain, fire, water splash, emergency glow. Per-layer count, lifetime, movement, fade, material and placement metadata; quality scales particle count. Rain can be rejected indoors by the caller. No live roof mask, soft scene-depth intersection, effect pooling, world integration, or actual light casting yet. All source geometry and gradients are original.

### DK2 reference inspection (read-only, 2026-12-10)
`effects/particles.xml`: 48 ParticleSystem elements, with nested Emitter, Particle, Initial, Movement and Material elements; system poolSize/clipRadius and optional texture animation. `effects/stress_particles.xml`: layered emitter test fixtures. `shaders/particles.frag`: texture-frame interpolation, normalized-life fading, soft scene-depth fade, optional lighting and exterior mask. `shaders/env_rain.vert`: wind-dependent direction, instanced drops, directional shadow-map sample at landing location. These are reference concepts, not copied code/assets; native pool behavior not measured. A0.8 uses original Godot emitters and explicit outdoor placement, with advanced depth/roof integration deferred.

## A0.9 asset browser
The ASSETS button in the gameplay HUD opens a full-screen developer-only preview layer; closing restores the previous SceneTree pause state without reloading the mission. Category and text filters operate on the complete catalog. Models are instantiated one at a time with an isolated orthographic camera, rotate, top/angle, and zoom controls. Animation and effect replay, raw texture previews, and manual audio audition are included. The displayed mesh dimensions are approximate world-space bounds, not authoritative collision footprints. Furniture uses explicit preview-only representative dimensions. Review status remains read-only; no asset quality approval or Android performance measurements are implied.

DK2 reference (read-only): inspected extracted assets/folderIndex.txt in Dropbox. The directory index separates environment models into interior, exterior, industrial, foliage, vehicles and debris, with dedicated human, animation, effects, terrain, GUI and sound subtrees. Shadow Entry exposes its own catalog categories rather than copying DK2 UI or assets. Directory structure alone does not establish DK2's preview implementation.

## A1.0 realistic art replacement (supersedes the procedural final-art standard)
Door Kickers 2 is the target for believable proportions, visual density, materials, lighting and top-down readability, not a source of redistributable proprietary assets. All previous simplified models and rigid-part animations are temporary placeholders, not approved final art. Campaign expansion is deferred until visual review.

First import batch: Poly Haven CC0 Sofa_01, wooden_table_02, modern_coffee_table_02, dining_chair_02 and drawer_cabinet. The build runs tools/fetch_realistic_assets.py before Godot imports; the same command prepares local editor assets. Source glTF, buffers and textures are fetched at 1K texture resolution with provider checksums when present; no asset generation. Powered by Poly Haven. Original material maps are retained in the live map. Uniform footprint fitting preserves proportions; the existing invisible geometry remains the occlusion and collision proxy. Actual visual and proxy alignment must be reviewed on device. Asset browser furniture previews use the imported models where available. The initial batch does not replace beds, counters, vehicles, people, animations, vegetation, architecture or lighting. Subsequent work must source and inspect those categories before claiming DK2-level visuals.

Acceptance: screenshot comparisons at identical camera zoom, believable human and room scale, realistic texture response, no wall/furniture clipping regressions, indoor/outdoor lighting, and Android frame-time measurements. Headless tests do not prove visual parity.
