# Movement & Touch Engine 2.0: phase A

Approved direction: collision-aware free-angle routes, editable waypoints, independent touch ownership, preserving the existing Godot 4.7.2 Android project.

- Write behavioral regression tests for crossing a wall, foreign touch events and preserving a route prefix.
- Run the tests against the current implementation before changing gameplay.
- Add a swept-circle route validator using the operative collision radius and wall collision mask.
- Keep edits in a draft until the owner releases; restore on cancellation. Track primary touch index and ignore emulated duplicate mouse events.
- Run headless regression and startup validation, then build a debug APK on main once verified.
- Device acceptance: draw around a partition, approach and leave wall without sticking, edit a waypoint, and verify another finger does not create a route.

Camera gestures, magnifier, full tactical commands, squad and obstacles are subsequent phases. No proprietary assets or code.
