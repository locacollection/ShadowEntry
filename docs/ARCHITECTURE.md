# Shadow Entry Architecture

## Runtime layers

- **Main**: application lifecycle, pause state, active-floor selection.
- **World**: building-wide systems and floor stack.
- **Floor**: room geometry, doors, windows, props, navigation and visibility data.
- **Operatives / Enemies / Civilians**: independent actor scenes and controllers.
- **Tactical UI**: selection, route editing, action commands and Android touch input.
- **Mission**: objectives, triggers, reinforcements, extraction and mission state.

## Core simulation boundaries

Movement blocking, vision blocking, and cover quality must be represented independently. A window can block movement while allowing vision, and cover should be evaluated separately from both.

Tactical commands are data-driven actions executed by actors. The initial mandatory commands are Fixed Facing Direction and Slice the Pie.

## Multi-floor model

Every floor has an explicit stable floor ID. Stairs, ladders, and elevators are explicit transition links between floor locations. A floor switch changes the viewed and interactive floor; it must not imply that an actor teleports between floors.

## Reference policy

Door Kickers 2 is used to study gameplay behaviour and architecture. All Shadow Entry code, scenes, visuals, audio, and data are original.
