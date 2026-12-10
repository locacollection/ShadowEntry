# Shadow Entry — campaign and map foundation

## Design standard
Original police-themed fictional top-down game; real-time with pause, existing touch planning and floor selection. Use 80 world units per metre. Keep graphics quality comparable to the DK2 Ultra reference, validate performance on Android, and expose quality presets later rather than imposing a low detail ceiling.

## Campaign structure
- Training Residence: existing two-floor playable test scene; movement and planning sandbox.
- Urban Training Grounds: proposed larger indoor/outdoor benchmark; not built.
- First Response: proposed first campaign chapter; not built.
- Future mission definitions store map ID, prerequisites, objective definitions, squad roster, briefing, completion criteria and results. Never unlock a mission merely because a route finished.

## Building plan contract
Versioned plan with map ID, bounds, common scale, floor IDs and elevations, rooms, walls, openings, furniture, lighting zones, deployment points and floor links. Current plan is a snapshot of the authoritative InteriorLayout and is used for initial deployment. Rendering and collisions still consume the existing layout directly. Future map loader must use the same validated plan for visuals, physics and navigation; avoid duplicate independent layouts.

## Build order
1. C0.1: campaign catalog and building-plan validation; preserve training map.
2. C0.2: reusable map loader with independent buildings/floors, terrain and outdoor bounds; migrate current map without visual changes.
3. C0.3: map editor tools for walls, openings, rooms, objects, lights, floor links, deployment markers; save and validate plans.
4. C0.4: original larger urban training benchmark with multiple buildings, courtyard, road, vegetation and day/night lighting.
5. C1: mission menu, briefing, objectives, results and persistent campaign progression.
6. C2: campaign content and playtesting; graphics and performance work continues in parallel.

## Acceptance
- No operator spawn overlaps a solid.
- Runtime rendering, collision and floor transitions agree with the plan.
- Unbuilt missions are not launchable.
- Existing tactical regressions remain green.
- Verify Android frame rate, memory and visual quality independently of headless CI.
