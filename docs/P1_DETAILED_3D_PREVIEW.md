# P1.3 — detailed live 3D art preview

The 3D HUD inset now builds the existing environment's detailed furniture and ground geometry in one depth-tested world, including the selected Sage/Slate authored Blender bedroom where applicable. The existing scene approval rules for licensed models are reused; no rejected assets are newly approved. Floor materials, rugs, terrain, thresholds and plaster side material are reused. Collision dimensions and simulation remain unchanged.

The independently licensed skeletal character is tested in the inset only, with the existing gait mode and normalized phase driving animation sampling. The older per-character viewport had an Android visibility regression; a successful import or headless test does not prove the mesh is visible. The Skeletal model (test) checkbox restores the original capsule/heading proxy, and a small ground disc remains in either mode. The normal game character renderer is unchanged.

Run on Android: open 3D, switch the skeletal checkbox, walk and turn, pause, pan and zoom. Capture both model modes, including partial furniture occlusion. Verify frame time and visibility. The inset remains read-only; full playable perspective and input/route projection are future steps. All geometry and licensed content are independently produced or obtained, not copied from the reference game.
