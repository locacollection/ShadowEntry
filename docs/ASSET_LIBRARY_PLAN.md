# Asset-first development
A0.1–A0.6 precede new campaign maps. The asset catalog is scripts/assets/asset_catalog.gd.

## Inventory
21 Ogg files: 17 Kenney CC0 clips (Impact Sounds, Interface Sounds, RPG Audio, via Mcamento8/open-game-sfx-index) and 4 processed CC0 field recordings (see per-entry original creator, source and derivative-source records).
9 previously imported Poly Haven texture maps, 6 original furniture types, 12 original architectural types, and 18 interior prop types, and 16 outdoor prop types, and 9 vehicle types.
Architecture: scripts/assets/architecture_models.gd. Dimensions in metres, Y up, X width, Z depth, local origin at footprint centre on ground. Roof height is relative to roof placement elevation. Openings and stairs require map-owned state/collision/links; solid static modules expose rectangular proxy footprints. Models have not been visually approved; current map unchanged. Use existing licensed material maps; do not copy DK2 proprietary art.

## Next
A0.7 characters; A0.8 VFX; A0.9 browser and previews; then C0.2 map loader.
Require stable IDs, attribution, scale, material and placement metadata, previews and visual/audio review. Keep assets loaded on demand and validate on Android.
## A0.4 interior assets
`interior_models.gd` provides kitchen appliances, bathroom fixtures, office furniture, residential storage, shop counters and industrial racks. Uses original parametric geometry, cached mesh/material resources and existing licensed timber and cotton normal maps. All models expose metre dimensions, stable IDs and conservative rectangular footprints. No automatic collision or map placement. Visual review pending.

## A0.5 outdoor assets
`outdoor_models.gd` builds 16 types: broadleaf, pine and palm trees, shrubs, hedges, batched grass, planters, streetlight, bench, wheelie bin, dumpster, bollard, concrete barrier, pallet, curb and paving. Deterministic seeded vegetation, mesh/material reuse, tree trunk footprints separate from canopies, passable grass/curbs/paving and a streetlight socket for future map-owned lights. Models are original simplified geometry using existing licensed wood/concrete textures. No new scanned vegetation, terrain blend shader, actual light emission to surroundings or runtime map integration yet. Review visuals and performance in the future asset browser.

## A0.6 vehicle assets
`vehicle_models.gd` provides sedan, hatchback, SUV, police sedan, police SUV, cargo van, pickup, delivery truck and abandoned sedan. Original bevelled body shells, sloped glazing, wheel/rim meshes, mirrors, bumpers, lights, generic paint and static police lightbars. Metres, Y up, front +Z; centred footprint metadata. Material and mesh caches share resources. These are static props with no driving, animated lights, interiors, wheel arches or installed collisions; visual review pending.
