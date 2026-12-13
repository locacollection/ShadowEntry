# V2 game architecture — clean implementation

The director requires the app, maps, UI, map editor, gameplay, animation integration, content definitions, and release pipeline to be original V2 work. V1 is read-only evidence. General-purpose verified toolchain code is allowed after review; no copying old game scenes, scripts, maps, updater, package bootstrap, or rejected art.

## Layers
- app/: startup, screen navigation, app/session lifetime, preferences and errors. Owns UI, not gameplay simulation.
- game/maps/: versioned metre-scale map document, validation and runtime construction; collision, vision and cover have independent channels. Map editor must emit the same format, not have a parallel map system.
- game/actors/, game/planning/, game/simulation/, game/presentation/: future independent subsystems, added when real functionality exists. No empty placeholder modules. Stable actor/waypoint IDs, simulation independent of UI, independent movement and facing.
- content/: approved versioned content definitions and assets; never raw sources or diagnostic fixtures. Explicit catalog entry before a mission is selectable.
- dev/production/: Blender/asset identity pipeline, source provenance, previews, asset contracts. Outside the game.
- tests/: automated regression fixtures, never export to players. .work/: transient build outputs, excluded from Godot scan. Production export rules must also exclude tests and dev.

## First map document (schema 1)
X/Z plan coordinates in metres, Y vertical. Axis-aligned rectangular room/floor areas; wall segments may have any nonzero horizontal angle. A wall has explicit thickness, height and independent movement, vision, cover channels. An opening is a span measured from wall start, with height; it is an aperture, not a simulated door. Door leaf, hinge, state, artwork, per-material definition and vision behavior will be added via versioned content, not implicit assumptions. Props use asset IDs, footprint rectangles and independent channels; no automatic render geometry from placeholder boxes. Spawns contain position, radius, facing and stable IDs. No free-form scene paths from map documents. Validation rejects malformed documents, duplicate IDs, out-of-bounds geometry, conflicting openings, invalid or overlapping spawn clearance and references to unknown rooms. Runtime collision construction is separate from authored visual scenes. Geometry test fixtures are not playable missions.

## App and release
Fresh app shell reads an explicit catalog of approved missions. It lists no playable maps until approved content exists. The new runtime and map format do not depend on the archived game or its OTA ABI. A new Android application/export identity, signing, safe storage, input lifecycle, pause/resume, display safe areas, packaging and update strategy will be reviewed before distribution. No automatic publication. No use of proprietary game assets.

## Milestone order
The first meaningful playable benchmark requires actual licensed matching interior assets, complete animation family, native world rendering, operator movement and touch planning, not merely a valid map JSON or passing test. The map editor, character variants, AI, objectives, save/load, and tactical action systems are developed against the same contracts. Device visual and performance approval remains separate from automated tests.
