# P1.6 — single active rendering path

DEV 287 / 86f13fb was confirmed on Android in the director's screenshot. PR 118 and its main CI passed. This stage targets duplicate work, not additional art.

While the full-screen 3D view is open, the old floor's drawing and camera updates, shared furniture viewport refreshes, per-operator viewport updates and CPU occlusion calculations are suspended. Door animation fractions and shared opening transforms continue to advance, but do not trigger a legacy render. Physics, gait state, collision masks, camera coordinates, input, pause and route simulation remain active. Neither the simulation nodes nor their visibility membership is changed.

Closing full-screen mode or returning to the inset restores the old renderer and requests a fresh frame. The old viewport resources are retained for fallback; this is not a memory-release migration. Some underlying tactical UI drawing and opening bookkeeping remain, and the inset intentionally renders both views. The experimental skeletal compatibility issue is not addressed here.

CI acceptance: existing tests plus suspension/restoration checks, actor physics/visibility and door processing continuity, repeated toggle checks and legacy viewport update-mode checks. Headless CI does not measure GPU work on Android.

Device acceptance: at the same zoom, environment and mission state as DEV 287, compare frame time while panning, walking and paused. Toggle full-screen off and on repeatedly, operate doors and confirm both renderers show current state. Record measured frame time and memory where available. No FPS improvement is asserted before measurement.
