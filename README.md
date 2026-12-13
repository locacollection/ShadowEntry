# Shadow Entry V2

Clean restart of the original Android-first tactical police game in the same repository. The previous game is archived at branch `archive/pre-restart-2026-12-13` (commit `71fc25bf4b7bc9bd3959818d71445f91b7bff379`).

Godot 4.8 Stable/GDScript, native 3D, metre scale and orthographic top-down presentation target. The app, map format, game systems and content are original V2 implementations. The archived game remains evidence only. No old gameplay, maps or rejected art are imported.

Read [restart charter](docs/RESTART_CHARTER.md), [production foundation](docs/PHASE0_V2.md), [game architecture](docs/GAME_ARCHITECTURE.md) and [first playable milestone](docs/MILESTONE_01.md). Open project.godot in Godot 4.8 Stable. Current scope is a fresh app shell, map contract and collision-only technical test fixture; no approved playable missions or finished artwork. Android packaging and device validation are pending.

Run map regression: `godot --headless --path . --script res://tests/map_contract_test.gd`.
