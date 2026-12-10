# Shadow Entry

An original top-down real-time tactical game for Android, built with Godot 4.7.2 and GDScript.

Door Kickers 2 is the gameplay and systems-design reference. Shadow Entry will use original code, original scenes, and original assets. No proprietary game code or assets are copied.

## Project principles

- Top-down 2D tactical view.
- Real-time gameplay with pause and tactical planning.
- Explicit floor IDs and transitions between floors.
- Android-first touch controls, with desktop input for development.
- Data-driven weapons, operatives, enemies, missions, and tactical actions.
- Clear separation between movement collision, vision blocking, and cover.
- Modular systems that can be tested independently.

## Visual direction

[SE-VIS-01: Shadow Entry visual standard](docs/ART_DIRECTION.md) is the required reference for all new art. Review cohesive room sets with characters and architecture before replacing individual assets. Imported models and passing builds are not visual approval.

## Clean foundation

This repository has been rebuilt as a clean Godot project. The first milestone is a stable project architecture, not a feature-complete game.

## Planned implementation order

1. Core world, floor, room, and entity architecture.
2. Operative movement, selection, route planning, and collision.
3. Fixed Facing Direction and Slice the Pie commands.
4. Doors, windows, interaction, vision, and sound propagation.
5. Enemy perception, decision-making, combat, and suppression.
6. Weapons, ballistics, animation, effects, and audio.
7. Multi-floor traversal, mission objectives, and save/load.
8. Android touch UX, performance, testing, and packaging.

## Open

Open this repository folder in Godot 4.7.2 or later. Renderer: GL Compatibility.
