# P1.9 — renderer performance measurement

DEV 303 / 1bc6a71 is the verified previous baseline. This change adds an optional monitor in Controls & Graphics. It is off by default and does not change renderer resolution, simulation, collision, animation or graphics defaults.

The monitor measures real elapsed time between process callbacks using the monotonic clock, retaining the latest 120 intervals. It reports reciprocal mean interval FPS, mean, nearest-rank P95, maximum and sample count. These are observed frame intervals including pacing and CPU/GPU waits, not isolated GPU render times. A one-second warmup and half-second display refresh avoid mixing startup and steady-state samples. Changes to view mode, character test mode, floor, environment, pause or detailed-character setting reset the window. Camera movement is intentionally included.

Draw calls, rendered primitives, physics processing and memory are Godot Performance monitor readings (https://docs.godotengine.org/en/stable/classes/class_performance.html). Engine memory is not Android process RSS; release builds may not expose it. Video memory is a renderer-reported estimate, potentially unavailable on GL Compatibility. Zero memory values are shown as N/A. Rendering counters include the running game and any remaining legacy presentation work, not exclusively the active viewport. The render-target size is shown for 3D modes.

## Android comparison

Use the same device, mission, environment, character option and zoom for each run. Let samples fill to 120, then capture:
1. Original view with 3D closed.
2. Playable 3D with articulated characters.
3. Playable 3D with skeletal test enabled, opaque and CPU pose tests off.

Repeat while moving and panning, and separately while paused. Compare mean and P95 frame intervals, FPS, draw calls and available memory estimates. The inset deliberately runs both renderers and is not a fair primary-renderer comparison. For memory comparisons, also compare cold launches; the fallback renderer keeps allocated resources after switching. Actual device performance is not established by CI.

Acceptance: headless regression tests cover statistics, unsupported memory presentation, default-disabled state, reset on character mode change, active view identification and disabling. No target FPS or default-renderer promotion is claimed until device measurement. Operator collision and animation posture remain separate pending work.
