# P1.1 — 3D world foundation pilot

Run `scenes/world/visual_world_pilot.tscn` directly in the Godot editor (F6 on desktop). This is a standalone engineering scene, not an additional playable environment or a change to the default main scene.

The pilot reads the existing InteriorLayout wall, floor and furniture footprints and the existing spawn clearance rules. X/Y gameplay coordinates map to X/Z in 3D using WorldScale.UNITS_PER_METER. Y in 3D is elevation. The generated wall mesh represents the rectangular footprint union, with separate cap and side surfaces and no duplicated caps or interior faces. Door/window gaps are retained as openings; there are no interactive door meshes yet.

The initial perspective camera (48 degree FOV) and 2 m wall height are design trial values, not recovered official-game parameters. Furniture and actor capsules are original primitives intended to test size and depth, not production artwork. No 3D physics or new movement/input logic is introduced. The existing 2D simulation is unchanged.

CI tests meter conversion, ground ray intersection, wall overlap area, exposed perimeter, map openings, fixture initialization and actor spawn clearance. A green headless test does not establish rendered appearance or mobile GPU performance.

Next acceptance gate: inspect this scene on a graphical renderer and verify depth, camera framing, wall corners and material separation. Then introduce an optional in-game preview with a synchronized camera and actor transforms, preserving the Classic and Blender environment modes. No reference-game assets or code are included.
