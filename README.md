# Shadow Entry

Android-first semi-realistic 2D police tactical strategy game built with Godot 4.

## Locked standards
- Semi-realistic 2D graphics
- Top-down camera
- Godot 4 with Compatibility renderer
- Real-time gameplay with pause and tactical planning
- Multi-storey buildings using a floor selector
- Required commands: Slice the Pie and Fixed Facing Direction
- Dedicated Android touch controls
- Two-finger camera panning and pinch-to-zoom
- Low-end Android performance as the first target

## Included in this prototype foundation
- Two-floor training facility
- Three selectable officers
- Grid-based A* navigation for normal movement orders
- Continuous finger-drawn routes with local wall-following that does not auto-route through walls into distant rooms
- Tactical floor rendering with tile variation, shaded wall edges, doorway thresholds, route direction arrows and selected-operator markers
- Move, Slice the Pie, Fixed Facing Direction, Face, Hold and Stairs controls
- Pause and queued orders
- Officer floor and position state retained while switching floors

## Limitations
This is an early source prototype, not a finished or verified playable release.
- Art is still procedural 2D placeholder art, but the floor, walls, operators and routes now have stronger tactical visual hierarchy.
- Slice the Pie and Fixed Facing use two map taps: destination, then look point/direction.
- Stairs currently use an explicit control and require the officer to be near the yellow S marker.
- No suspects, civilians, weapons, doors, sound simulation, campaign, save system or mission editor yet.
- The project has not yet been run in Godot after these changes. Import it in Godot Android Editor and report any parser/runtime errors before treating it as verified.

## Open on Android
1. Download or clone this repository.
2. Extract it if downloaded as a ZIP.
3. In Godot Android Editor, choose Import.
4. Select project.godot in the project folder.
5. Open the project and press Run.
6. Use landscape orientation.

## Controls
- Tap an officer to select.
- Two-finger drag to pan the tactical camera.
- Pinch with two fingers to zoom in or out.
- MOVE: tap a destination.
- SLICE PIE: tap destination, then tap the point to watch.
- FIXED FACING: tap destination, then tap the direction to face.
- FACE: tap a point to face.
- HOLD: stop the selected officer.
- STAIRS: selected officer must be near the yellow S marker.
- FLOOR: switch the displayed floor.
- PAUSE: queue orders, then resume to execute.
