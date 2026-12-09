# Reference audit: 2026-12-09
## Scope and evidence
User-supplied selected extracted APK files (unverified build provenance), prior video inventory and four historical Shadow Entry Termux audits, plus public developer/community sources. No copied third-party code or assets. This is a partial content audit, not a complete binary reverse-engineering report. The 68-file video-folder inventory contains 67 media files and one search report. Full video-by-video re-review and full APK inventory/content analysis are not completed here. Android wrapper resources and compiled libraries are not evidence of the native gameplay implementation.

### Directly inspected selected-file text
- gui/_config.xml (121 lines), globals.xml (298), hud.xml (1–1000 of 1452), hud_layouts.xml (53), waypoints.xml (303): hierarchical layouts, screen/parent anchoring, event dispatch, mirrored handedness, paused/planning/playing state HUDs, undo/reset, roster selection, runtime cloning of action templates.
- action_waypoints/action_waypoints.xml (605): identifiers include direction, point, locked direction, speed synchronization, wait-for-code and wait-for-sync. Identifiers do not establish timing or native implementation.
- animations/animations.xml (44), animation_sets.xml (619): in-place motion, interpolation, speed synchronization and forward/back/side/crouched animation handles.
- gameplay_settings/human_params.xml (85): separate timed actions and speed synchronization setting.
- ai/ai_all_humans.xml (153): event-bound prioritized behaviours and inheritance. Shadow Entry should use deterministic testable game AI with simulation-only logic.
- gui/options.xml (first 1000/1333), squad.xml (572), customization.xml (first 1000/2379), units/units.xml (342), campaigns/operation_chess.xml (56): roster and progression UI, class definitions, data-driven campaign.
- Four historical shadow-entry audit/sync/source text logs: Android Editor available, CLI absent in Termux at time of logs; source hashes and file listings describe older project snapshots, not current GitHub head.
- video-search-report.txt (91 lines): confirms inventory paths, not behaviour. Prior user recordings demonstrate expected route, facing and touch UI behaviours.

### Public sources
- Official full release announcement: https://inthekillhouse.com/door-kickers-2-task-force-north-release-announcement/ (Feb 10 2025 full release, six campaigns, touchscreen controls).
- Official store: https://store.steampowered.com/app/1239080/Door_Kickers_2_Task_Force_North/
- Steam discussion on group control: https://steamcommunity.com/app/1239080/discussions/0/594013930994595235/ (existing speed sync, group-control requests).
- Steam discussion on speed sync: https://steamcommunity.com/app/1239080/discussions/0/838346232215662291/
- Reddit QoL requests: https://www.reddit.com/r/doorkickers/comments/1iu0hqr/are_there_any_qol_changes_youd_like_to_see_in/ (more Go-Codes, interaction target selection).
- Reddit stacking report: https://www.reddit.com/r/doorkickers/comments/1jfm4wq (some actions reportedly stack; not every requested feature is absent).
- Reddit campaign customization: https://www.reddit.com/r/doorkickers/comments/1u94fcu/door_kickers_2_campaign_could_be_better/
Community comments are suggestions/reports, not proof of current universal behavior. Discord not independently inspected.

## Development response
D1: ordered facing action stacks delivered in main d3b2157; 73 passing CI tests.
D2: independent operator-owned plan state, two selectable operators, inactive route display, shared pause/resume, single camera, selection-independent execution. Scope intentionally excludes group-follow, inter-operator collision, full camera pan/zoom, multi-floor traversal and combat. These require dedicated tests.
Next: make command definitions data-driven with schema/version validation, per-operator stable action identifiers and queue editing, responsive HUD handedness, camera gestures, plan undo/persistence, group and event synchronization. Floor-scoped operator IDs/geometry next, then game interactions, roster/loadout and campaign.
Keep existing roadmap in docs/SHADOW_ENTRY_FEATURE_ROADMAP.md. Use original Godot code, avoid shipping extracted material, prioritize low-end performance, verify on device. The UI audit does not recover the reference game engine's source code. No promise of identical behavior.
