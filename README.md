# Shadow Entry V2

Clean restart of the original Android-first tactical police game in the same repository. The previous game is archived at branch `archive/pre-restart-2026-12-13` (commit `71fc25bf4b7bc9bd3959818d71445f91b7bff379`).

This branch is a new Godot 4/GDScript, metre-scale native 3D project with an orthographic top-down camera and a Compatibility renderer starting point. It is not a playable game yet. No previous gameplay scripts, provisional models, or animation experiments are imported. The old branch remains available for evidence and selective review of infrastructure.

Read [the restart charter](docs/RESTART_CHARTER.md) and [the first playable milestone](docs/MILESTONE_01.md) before development. Do not resume the old animation-only PR sequence. The first release is a coherent playable benchmark, not a series of asset previews.

Open project.godot in the same Godot 4 version used by the prior repository (4.7.2). The bootstrap scene contains only new scene roots and a camera; it deliberately has no placeholder art. No Android export, CI, or OTA has been verified on this branch yet.
