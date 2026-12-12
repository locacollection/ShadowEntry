# P1.7 — skeletal compatibility diagnostic

DEV 289 confirms the optimized playable renderer with articulated operators. DEV 282 showed a ground marker without a clearly visible imported soldier. The actual cause of that GPU visibility issue remains unknown.

The optional imported rig now validates named/indexed skin binds, explicitly rebinds a missing skeleton path only if exactly one matching skeleton is available, and extends mesh culling bounds. Invalid skin reports retain the articulated operator. The optional opaque test temporarily disables transparency and back-face culling on the validated mesh surfaces, restoring authored overrides when disabled. The panel reports how many active operators have structurally usable explicit skins. A valid count is not proof of GPU visibility. The regular renderer and simulation are unchanged.

Reference: https://docs.godotengine.org/en/stable/classes/class_meshinstance3d.html (explicit skeleton path and skin properties); https://docs.godotengine.org/en/stable/classes/class_skin.html (bind matrices and named/indexed binds). Per-frame GPU mesh baking is not used because the documented readback stalls rendering.

Android test: zoom in, open 3D and enable Skeletal model (test). Capture the skin count and operators, then enable Opaque skin test and capture again. Walk, strafe and pause if the character is visible. Return to the articulated model if it disappears. If both tests fail despite valid binding, investigate actual skinned pose coordinates and an independently validated mobile rig. No visual or FPS improvement is claimed before device validation.
