# Door Kickers 2 research notes for Shadow Entry

This document records architecture observations from the extracted APK's data and analysis reports. It is a reference for designing original systems. Do not copy proprietary source, assets, UI artwork, or binary content.

## APK and data layout

The extracted package contains Android resources and DEX data, plus native libraries under `lib/arm64-v8a`. The game-specific content is primarily under `assets`, including data-driven XML for maps, GUI, gameplay settings, templates, audio, weapons, and animation metadata. Native behaviour remains partly opaque because the original engine source is not present.

## Route and waypoint evidence

The analysis indexed 206 map XML files containing 582 waypoint routes and 3,278 route points. Waypoint points can carry position, radius, wait duration, wait range, and wait chance. Routes are commonly marked relative and are attached to Waypoints entities in map data.

Patrol waypoint routes are distinct from player-issued action waypoints. Native symbol and call-site analysis identified server-side waypoint replacement, append, and reset operations, while the ActionWP client is responsible for editing/previewing commands and the server executes them. The ActionWP configuration includes command types such as look direction, locked look direction, wait/synchronization, door interactions, weapon changes, grenade actions, crouch/sprint toggles, and cancel action.

This supports a data-driven route model with ordered points and optional per-point actions. It does not prove the exact gesture semantics of the original path editor. Shadow Entry's touch-drag route authoring is our own implementation.

## GUI and touch evidence

The GUI data uses event-driven elements such as OnOpen, OnClose, OnClick, OnHover, and OnDrag, with actions such as showing/hiding elements, setting foreground, adding children, and triggering GUI events. The extracted deployment UI explicitly uses drag/drop events. A path-editing tutorial asset is present, but the report does not establish the exact path-editing touch gesture or all mobile interaction details.

Shadow Entry should use native Godot Controls and explicit touch handling, keeping HUD input separate from map input.

## Floors and vertical navigation

The floor/stair index found Floor entities, stairs, railings, elevator panels, and elevator doors across map data. Vertical position values appear in entity transforms. These observations justify researching floor transitions, but entity counts alone do not prove the exact playable floor-switching logic. Shadow Entry will use an explicit floor identifier and floor selector rather than infer a floor solely from vertical coordinates.

## Shadow Entry implementation direction

- Top-down, real-time tactical play with pause and planning.
- Touch-drag to author ordered movement waypoints.
- Execute the route in real time; keep planning and execution separate.
- Keep movement blocking, vision blocking, and cover quality as separate world properties.
- Treat Slice the Pie and Fixed Facing Direction as first-class tactical commands.
- Keep floor switching explicit and independent of world Y.
- Build original code and visuals; APK research is behavioural/architectural reference only.
