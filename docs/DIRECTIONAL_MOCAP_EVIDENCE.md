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
