# P1.5 — playable perspective refinement

DEV 284 screenshot confirms the full-screen perspective mode and articulated characters on Android. Observed issues: bright cut wall tops, harsh shadows, clipped control panel, limited exterior detail and apparent displacement between ground selection rings and elevated character geometry.

This change reuses the existing architectural section shader, plaster maps, room lighting and contact ambient builder. It lowers directional shadow opacity and energy, restores existing outdoor assets and extends the visual-only exterior. Detailed door and window meshes use existing opening state and hinge geometry. The preview panel fits the HUD's right edge; selection rings remain at authoritative ground positions, with a projected torso connector when needed and a selected facing fan.

These are visual-only changes, with provisional lighting values. Collision, actor dimensions, touch mapping, and route simulation remain unchanged. The original mode and experimental skeletal toggle remain available. The facing fan is an orientation indicator, not computed line of sight.

Device acceptance: compare the same room and zoom against DEV 284; check shadow contrast, wall material, panel right edge, doors, terrain, operator selection and camera limits. Record actual frame timing. Headless tests verify structure, not appearance. No claim of complete reference parity or GPU performance improvement.
