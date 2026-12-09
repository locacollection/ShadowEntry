# Project structure

- scenes/main.tscn: application entry scene.
- scenes/world/floor.tscn: reusable floor scene.
- scenes/actors/operative.tscn: reusable operative actor.
- scripts/main.gd: startup and initial actor spawn.
- scripts/world/floor.gd: floor metadata and prototype floor rendering.
- scripts/actors/operative.gd: isolated actor movement and facing state.

This is the first runnable foundation only. It intentionally excludes the previous prototype's route system and UI. Later milestones add room/door resources, navigation, tactical commands, perception, combat, missions, and floor transitions.
