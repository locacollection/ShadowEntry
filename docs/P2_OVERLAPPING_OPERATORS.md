# Operator overlap — production movement decision

The director rejected the cooperative passing experiments after repeated Android stalls and chose overlapping operators instead.

Normal missions now permit operator-to-operator overlap on independent and linked group routes, including shared endpoints and occupied stair landings. The cooperative sidestep/return state machine and its temporary body rotation are removed. There is no peer-induced mission pause or route detour. Explicit waypoint waits and commands still execute. Existing static world collision mask, scaled body radius, wall/furniture/door blocking and compact visual pose are retained. The original renderer and shared 3D renderer use the same executor.

The historical legacy-test map retains its previous linked group spacing and deadlock behavior solely for existing compatibility regression fixtures; it is not the default production map. Initial deployment remains separate for ease of selection. Overlapping models may obscure each other; roster selection is unchanged.

New scaled-actor regression scenarios require passage through a stationary peer on dense routes, opposing linked routes, an identical endpoint, and a narrow corridor. A static wall must still block. The normal map fixture checks the overlap flag and physical body size. The superseded passing-specific fixtures are replaced, not loosened to accept stalls. Android verification remains required.
