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

## Door interaction foundation (Step 3.9)

A separate schema-1 door document binds explicit door definitions to existing doorway IDs, preserving the canonical map format. Door leaf geometry and native query collision share a hinge transform. The preview uses provisional dimensional architecture, not approved door art. Movement, visibility and cover masks remain independent. Simulation time owns opening and closing, validates the swept leaf against world movement geometry and operator occupancy, reserves requests per operator, and freezes on tactical pause. Obstructed motion retains its partial transform. Explicit cancellation while paused abandons the pending route rather than skipping actions.

Contextual waypoint actions name a nearby door and wait for the requested state before completing. Closed leaves block path validation; planning an approach, opening, then drawing a passage route is supported. Advance planning through a closed door with an earlier opening action is intentionally deferred. The preview tests use the actual furnished room, and the headless regression checks physical passage, visibility/cover separation, busy requests, obstruction and pause. Dedicated hand interaction clips, finished licensed door artwork, actual device performance and visual approval are still pending. No production mission promotion.

## Ordered conditional door routes (Step 3.10)

PR #249 merged after correcting JSON signed-swing numeric validation. All three workflows passed, including the native physical door interaction and furnished-room open/cross/close smoke. The director's supplied five-minute reference video was sampled at six points; retain its readable top-down room presentation, distinct route nodes and contextual UI, consistent scene lighting and visibility feedback as visual reference only. Do not copy its assets or imply visual parity.

The optional door-route validator predicts only door states established by earlier explicit actions in the same operator's route. It excludes only those specific live door RIDs during predictive clearance queries, replacing their geometry with conservative radius-expanded predicted leaf segments. All other floor coverage, fixed architecture, furniture and current unpredicted-door checks remain intact. The requesting actor must remain outside the simulated leaf swing and within the configured interaction radius. Other occupants and actual swing obstructions are checked during execution. The real door transform, visibility and collision never change while editing. No automatic opening, detour, or cross-operator prediction.

Validate ordered route mutations atomically, preserving waypoint IDs and all prior actions when an edit would break a later crossing. Followers use conditional validation at load, but always use actual collision per movement step. Explicit Extend route mode allows a touch drag from the last node after adding its door action; normal operator selection still does not accidentally redraw routes. The new native and furnished preview fixtures schedule open, passage and close in one route, reject removal or relocation of required actions, preserve the closed actual door until execution and confirm independent operator state. Restore actual top-down orientation after the oblique equipment review.

Limitations: full sequence revalidation cost on very long routes is unmeasured on Android; physical conflicts can still stop a conditional plan during execution. Door artwork and dedicated character interaction motion remain provisional/pending. CI pending; no visual approval, production mission promotion or APK request.
