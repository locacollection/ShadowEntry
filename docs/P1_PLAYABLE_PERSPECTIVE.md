# P1.4 — optional playable perspective

DEV 282 device screenshot shows the detailed inset and a ground marker, but the imported operator is not clearly visible with the skeletal toggle enabled. This is treated as a device visibility failure candidate, not a proven root cause.

The inset defaults to the existing articulated operator geometry and pose logic, extracted into reusable world-building and posing methods without changing the normal character viewport. The imported skeletal test remains opt-in. No gameplay collision or scale changes.

Open **3D**, then enable **Playable 3D view**. The full-screen render target is capped at 960 pixels wide, with the normal HUD and input controller retained. A vertical perspective camera is calibrated to the existing Camera2D ground transform; elevated objects have true perspective and shared depth. Basic route lines, waypoint dots, facing direction and operator ground rings are projected using the existing canvas transform. The small control panel remains available to return to the inset or original view. The normal 2D world still runs underneath; this first optional mode is not a performance optimization.

CI checks the original regressions plus default articulated body visibility, full-screen toggle, and ground-ray agreement with gameplay coordinates. Headless checks cannot verify GPU visibility or frame rate. On Android compare model modes, draw/edit/undo paths, select operators using their ground rings, pan and pinch zoom, use the existing waypoint menu and pause/resume. Full parity of tactical overlay details, GPU skeletal compatibility and frame time remain open acceptance items. No proprietary reference assets or code are used.
