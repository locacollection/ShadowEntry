# Reference-based movement calibration
Reference inputs: user-supplied extracted configuration text, humans_goodguys.xml.txt, action_waypoints.xml.txt, animations_rifle.xml.txt, animation_sets.xml.txt, human_params.xml.txt. These are not verified official source distributions.
- The selected reference mobility profile specifies a 2.28 m/s nominal movement speed and 90 degree FOV. Shadow Entry uses its own provisional 64 pixels/m map scale, so its default movement speed is 145.92 px/s.
- Reference profiles also contain different movement speeds. This is one selected profile, not a universal DK2 speed.
- Reference TurnSpeed fields use a label with ambiguous rotational units; do not interpret 13 as radians/sec without evidence. Retain the existing 8 rad/s Shadow Entry turn rate.
- The three look command identifiers are present but their executable timing and locomotion algorithms are not. Keep our original waypoint implementation and adjustable 0.75 second default; do not claim it is the reference game's duration.
- Reference animation speeds are synchronization values, not confirmed movement speeds. Do not use them to change locomotion until animation blending is implemented.
- The 90 degree overlay remains a directional UI hint, not a wall-occluded visibility system. Its display length is unchanged. No extracted scripts, assets or proprietary engine code are imported.
