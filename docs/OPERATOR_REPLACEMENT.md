# Character replacement acceptance gate

Director approved free internet sources after the calibrated standing pose failed visual acceptance on DEV #399. Do not continue G2.3 until a replacement operator is verified.

Candidate: S.W.A.T. Operator by SpatialNeglect, original Sketchfab listing:
https://sketchfab.com/3d-models/swat-operator-9e82fabf26194896b5ad4a364d864eab
Listed CC BY; preserve author, source, applicable license and modification notices. Independent downloadable corpus candidate: fernandotonon/QtMeshEditor-motion-corpus, revision 544ea9d; verify exact file and per-asset credit via the read-only audit. The corpus itself is not a blanket license. Check original contributors and third-party parts before promotion.

Animation source candidate: Quaternius Universal Animation Library (CC0), https://quaternius.com/packs/universalanimationlibrary.html. Free edition only; verify available clips before retargeting.

Acceptance sequence:
1. Acquire and inspect original candidate mesh, textures, skeleton, clips, exact source revision and license; no DK2 assets.
2. Verify character's appearance in front, side and top-down views, rig weighting, boot and knee orientation, normalized 1.80 m scale, equipment fit, and mobile mesh/texture budget.
3. Retarget actual licensed idle and multidirectional locomotion clips. Check foot placement, root-motion isolation, orientation and deformation on the actual rendered rig, not only mathematical fixtures.
4. Replace production model only after validation. Same asset and rig across levels and graphics presets; no legacy articulated model in unified renderer. Retain camera, touch controls, collision and simulation.
5. Run regression CI, verify incremental OTA, then obtain Android visual acceptance. No paid services.

This branch is acquisition/inspection only. Candidate bytes have not been inspected locally and the production character is unchanged.
