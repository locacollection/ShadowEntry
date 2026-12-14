# Directional locomotion evidence

The existing forward-walk and idle candidates are not a replacement for actual directional motion. The free Quaternius Standard 2 inventory lacked dedicated sideways and backward walks.

New source: **The 100STYLE Dataset - Ian Mason**, CC BY 4.0.
- Original: https://www.ianxmason.com/100style/
- License: https://creativecommons.org/licenses/by/4.0/
- Conversion: CodePawl glTF conversion (Quaternius Universal Base Characters, CC0-1.0); revision-pinned mirror rxr1/100style-glb.
- Revision: 2afae61ddd67cdf2d6476beb49128b2044752801
- Paper: Mason, Starke and Komura (2022), DOI 10.1145/3522618.

Intake is limited to three neutral recordings: Neutral_FW, Neutral_BW and Neutral_SW. The converted clips have been trimmed from the original mocap by the converter. The pipeline records SHA256 and byte count from immutable repository LFS metadata and compares each downloaded file. No mesh or recording is a production asset. If derivative motions are eventually shipped, preserve the creator credit, license, source link and record of conversion and further changes in game credits and asset registry.

The Blender analyzer examines root trajectory against hip-relative axes, calibrates forward using the forward recording, and identifies relatively stable candidate windows with limited turning and low-moving foot samples. A window is NOT a loop or foot-contact approval. Left and right must be independently measured; absent directions are not declared available. Subsequent work must pin measured digests, choose loop boundaries, remove root travel, retarget to our dressed rig, check foot contact and native rendering, and preserve attribution. No mirroring or diagonal synthesis is approved here.

## Source cycle extraction

PR #223 measured all four cardinal directions, with both lateral directions coming from actual Neutral_SW samples. The three recording digests are now locked to those verified by CI.

The extractor searches around measured windows for 24–64 frame cycles at 30 Hz. It compares original endpoint toe positions and velocities, skeletal rotation continuity, actual root travel direction and heading change. It also requires low-height low-velocity contact candidates and measurable lift for both toes. Only a candidate meeting every threshold is exported. Blocked directions remain explicit in the report; the pipeline does not fabricate a missing cycle, force equal endpoint poses or mirror an opposite direction.

A constant yaw normalization brings the measured average heading to the source rest heading. Horizontal root translation is removed from each frame while preserving vertical motion and local articulation. The exported GLB contains animation and hierarchy only, not the source character or texture assets. A separate re-read verifies its root drift and motion data. The original recorded seam is retained, not hidden by blending. These are source-stage candidates, not dressed-rig or visual approval.

Next gate: retarget only measured cycle candidates onto the existing 53-bone dressed operator, verify glTF structure and Godot playback, repeat native seam and foot metrics, and review at gameplay zoom. Diagonal motion remains a separate requirement.
