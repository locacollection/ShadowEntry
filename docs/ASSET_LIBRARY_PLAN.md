# Asset-first development
A0.1–A0.3 precede new campaign maps. The asset catalog is scripts/assets/asset_catalog.gd.

## Inventory
21 Ogg files: 17 Kenney CC0 clips (Impact Sounds, Interface Sounds, RPG Audio, via Mcamento8/open-game-sfx-index) and 4 processed CC0 field recordings (see per-entry original creator, source and derivative-source records).
9 previously imported Poly Haven texture maps, 6 original furniture types, 12 original architectural types.
Architecture: scripts/assets/architecture_models.gd. Dimensions in metres, Y up, X width, Z depth, local origin at footprint centre on ground. Roof height is relative to roof placement elevation. Openings and stairs require map-owned state/collision/links; solid static modules expose rectangular proxy footprints. Models have not been visually approved; current map unchanged. Use existing licensed material maps; do not copy DK2 proprietary art.

## Next
A0.4 interior props; A0.5 outdoor/vegetation; A0.6 vehicles; A0.7 characters; A0.8 VFX; A0.9 browser and previews; then C0.2 map loader.
Require stable IDs, attribution, scale, material and placement metadata, previews and visual/audio review. Keep assets loaded on demand and validate on Android.