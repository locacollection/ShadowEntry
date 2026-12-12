# P1.2 — Live 3D depth preview

Tap the new **3D** button in the game header to toggle a read-only perspective inset. Play and plan using the existing 2D map outside the inset. The preview uses a separate 640×400 SubViewport, created only on first use, and disables updates and synchronization while closed.

The mirror uses the selected environment's furniture footprints, the viewed floor's origin, operator position and facing, door leaf transforms, and the main camera's center and zoom. It does not own physics, routes, pause state or game input. The preview remains a test fixture: actors and furniture are geometric proxies, windows are simplified, and material, lighting, framing and visible height are provisional. No production-quality art, route overlays or touch projection inside the preview are claimed.

Acceptance: existing regressions remain green; the P1 fixture checks opening/closing, actor position/facing synchronization and opening count. On Android, toggle the inset, move/turn an operator, pan/zoom and open a door. Verify the inset follows gameplay, no hidden map gesture starts over the preview, closing restores the unobstructed view, and the device stays responsive. Record actual frame timing and screenshots; headless checks do not establish graphics quality.

Next: visual validation, import actual licensed/original 3D art and implement perspective ray-to-ground input and route overlay projection in an independent playable mode, preserving Classic.
