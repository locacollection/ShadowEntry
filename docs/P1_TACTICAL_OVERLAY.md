# P1.8 — tactical overlay parity

PR 120 merged and DEV 291 passed main CI. Imported skeletal model visibility remains a device acceptance item.

The playable 3D mode now mirrors the same waypoint display snapshots as the original map, using screen-space projection through the authoritative Camera2D canvas transform. This preserves existing command glyphs, route endpoints, aiming arrows, point targets, selection and hold feedback without a separate command-state implementation. Active facing indicators, remaining hold time and wait status are also visible. Basic route lines are retained.

No route validator, gesture ownership, waypoint execution or camera input semantics change. Operator selection still uses the ground-plane hit position, not the displaced elevated model silhouette. This is an intentional compatibility choice. Some active-focus styling is simplified compared with the original renderer. The remaining underlying UI drawing is not suspended by this change.

CI checks command snapshots and screen-space marker alignment before and after camera pan/zoom, and checks the 3D ground ray against the existing touch mapping. On Android: draw a route, tap a waypoint, add a fixed-facing or look-at-point command, hold to aim, edit and undo; pan and pinch zoom; verify commands remain aligned. Test pause/resume. Actual touch usability and GPU performance remain unverified.
