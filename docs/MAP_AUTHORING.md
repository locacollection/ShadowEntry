# Map authoring V2

The standalone Godot 4.8 scene is launched with:
```sh
godot --path . res://editor/map_editor.tscn
godot --headless --path . --script res://tests/map_authoring_test.gd
```

It is a developer blueprint editor, not a playable mission, game UI or visual benchmark. The game still lists only explicitly approved content. Do not ship editor/ or tests/ in the production Android export.

Start with a 12 by 8 metre draft. Draw rectangular rooms, free-angle walls and prop footprints by dragging; tap existing walls to place door or window openings; tap room interiors for spawns. Wall thickness, height, opening width and optional 0.1 m authoring snap are adjustable. Select an item to inspect and edit its exact schema fields, including dimensions and separate movement, vision and cover settings. Identity stays stable. Delete, undo and redo are validated. Multitouch cancels a draft gesture; desktop mouse and native touch are distinct input sources.

The model allows empty drafts but rejects malformed geometry and obstructed spawns. Complete maps can be saved privately to user://map_authoring_draft.json and reloaded; incomplete maps remain in memory. No auto-publication, no direct writes to production content. An asset ID is only a reference, not proof of approval. The final content registry, visual builder, wall junction treatment, lighting, materials, door leaf behaviors and complete scene composition are later gates, not implemented by this blueprint editor. No placeholder 3D artwork or animations are generated.

MapGeometry provides canonical physical pieces in metres, including wall spans, headers and sills. MapCollision uses those records. Future visual generation must distinguish movement-only blocker pieces from renderable architecture; approved props must use their actual authored models rather than footprint geometry. The eventual map editor will add an approved asset picker, real visual previews, richer inspector controls, pan/zoom and map settings. This initial tool uses a fitted 2D blueprint, default dimensions, and one private draft slot. Device layout and gestures require real testing.
