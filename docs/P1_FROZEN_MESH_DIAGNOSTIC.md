# P1.7b — frozen mesh diagnostic

DEV 293 / cc9e089 screenshot: both operators report bound skins (2/2) with skeletal test enabled, but only ground markers are visible. Opaque skin test was off. Missing bone bindings alone cannot explain the symptom.

New manual Frozen mesh test captures a single current skeleton pose using Godot's MeshInstance3D.bake_mesh_from_current_skeleton_pose API, displays it as a solid amber unshaded mesh without a skeleton attachment, and reports actor-local bounding height. Bounds outside broad human-sized limits are rejected and retain the articulated fallback. The snapshot follows actor position/facing but is intentionally frozen, not a locomotion implementation. Turning the test off frees its temporary meshes. No GPU readback is performed in headless CI or during normal frame updates. This is not yet a confirmed fix.

Reference: https://docs.godotengine.org/en/4.7/classes/class_meshinstance3d.html. The API can stall rendering during GPU mesh data retrieval, so the test runs only when manually enabled.

Device sequence at the same zoom: enable Skeletal model (test), enable Opaque skin test and capture; enable Frozen mesh test and capture the label and amber mesh or fallback. If a plausible frozen mesh appears but the live skinned mesh does not, investigate GPU skinning/material pipeline. If the bounds fail, inspect transforms and animation tracks. If the frozen mesh is also invisible despite plausible bounds, inspect rendering layers and camera. Device observation is required before choosing a permanent remedy.
