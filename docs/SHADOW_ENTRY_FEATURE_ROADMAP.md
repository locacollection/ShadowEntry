# Shadow Entry — long-term feature roadmap
Source: user-provided community-request breakdown (not independently verified as a survey). Design target: original police tactical game, top-down Android-first; real-time/pause planning, semi-realistic visuals, low-end device support. All entries are planned, not claims of delivered features.

## 1. Planning and command architecture
- Ordered actions at a single waypoint, visible count/order, contextual edit and delete; first supported actions are timed look holds followed by a movement/facing action. Extend the executor with explicit completion/cancellation policies as other game mechanics arrive.
- Independent operator route state, selection, dim inactive routes, precision magnifier, camera pan/zoom and undo.
- Group 2–4 operators with leader-following/stacking as a game mechanic, collision-safe group route planning and individual overrides.
- Up to eight configurable go-code slots and automatic game-event synchronization when assigned participants arrive. Include cancel, timeout and deadlock handling.
- Preserve continuous movement and independently managed facing; maintain facing during later interactions where the animation supports it.

## 2. Environment and traversal
- Floor IDs, floor-scoped geometry/navigation, transitions via stairs, basement/roof/upper-floor selection, multi-floor preview; stream only necessary floors.
- Interactive doors, partial-open and full-open states, distinct abstract in-game breach outcomes and choice to leave a door closed; no real-world procedural modeling.
- Better corner/cover game interactions, consistent collision and visual occlusion.
- Fog of war; rough briefing maps and hidden geometry revealed through game exploration.

## 3. Operative mechanics
- Game reload actions while walking, when allowed by animation/state.
- Crouch and prone animation states; abstract cover/unaimed-fire mechanic.
- Optional automatic retreat from in-game hazard zones and return to assigned position; predictable override.
- Facing independent of interaction, posture and movement.
- Medic stabilization, carrying/dragging and revive game states.

## 4. Units and support
- Original specialized police team roles, including an original elite response unit (not a promised DK2 faction).
- K9 game detection/alert/distraction role.
- Optional insertion cinematics, abstract supporting vehicles and off-map support effects on large maps; performance gating, skip options.

## 5. Campaign and AI
- Narrative missions, roster, barracks/base UI, resources, injuries/recovery, sector progression.
- Game AI reacts to patterns using bounded simulation/game-state data; difficulty options and deterministic test scenarios.
- Incomplete intel and fog of war connected to environment and mission briefing.

## 6. Customization and QoL
- Uniform/gear appearance customization and imported PNG portraits (size limits and validation).
- Equipment hide/filter/favorites, copy selected item plus attachments, class-wide item application with compatibility checks.
- Clear in-game stats and distinct item roles; original content and balancing.

## Delivery rules
Dependency order, not a deadline. Small PRs, tests before merge, OTA for compatible resource-only changes, APK only for bootstrap/native changes. Keep device performance budgets; no claimed device validation until measured. No third-party proprietary assets/code copied. First increment: ordered same-waypoint action queue with timed look holds and a final continuous facing command. General door, reload, sync, floor and squad actions require their own implementations.