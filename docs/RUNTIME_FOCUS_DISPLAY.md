# Runtime focus display
Reference inspection: user-uploaded selected APK assets/data/action_waypoints/action_waypoints.xml lines 55–65 declares LOOK_AT_DIR, LOOK_AT_DIR_LOCKED and LOOK_AT_POINT; gui/waypoints.xml declares the runtime-generated action menu; gui/howtoplay.xml references separate look tutorials. These definitions do not expose the native runtime focus renderer or timing logic. The following is original Shadow Entry Godot implementation, not copied engine code or artwork.

- Planned waypoint markers represent pending commands only. Consuming a waypoint removes its planned marker, not the current actor focus.
- The operative exposes its active focus independently: mode, current world position, world target, actual interpolated facing, selected status, remaining hold time.
- Dashed line and crosshair show requested target (fixed world point for point tracking); a short solid arrow shows actual facing. Active mode label on selected operator; dim focus for unselected operators.
- Point and fixed facing persist through route completion until superseded. Moving look ends under existing C7 rules; timed hold completes under existing D1 rules. Follow movement removes previous active focus.
- No changes to movement, collision, aiming calculations or command timing. Indicator is a game UI representation, not line of sight or visibility calculation.
- Headless tests verify state and coordinates, not on-device visual appearance.
