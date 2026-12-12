# Incremental OTA, stage 2

This branch introduces the SEDELTA1 binary codec and cross-language regression tests. It does not change the live updater or release asset selection. DEV #333 full resource pack: 143,726,720 bytes, ZIP: 142,636,148 bytes (0.8% reduction). Compression is already enabled.

The codec uses content-defined chunks and SHA-256 matching; changed or unmatched regions are transmitted literally. The decoder reconstructs a byte-identical full PCK using an existing exact base PCK. It does not mount partial overlays, depend on the PCK internal format, or modify existing packs. The Godot decoder copies in 128 KiB buffers.

Format (little endian): 8-byte ASCII magic SEDELTA1, 32-byte base SHA-256, 32-byte target SHA-256, uint32 target size, uint32 operation count. Each operation has uint8 kind and uint32 positive length. Copy (0) adds uint32 base offset; literal (1) adds length bytes. No trailing bytes allowed. All input and output files are capped at 256 MiB, with a 32768-operation limit. The reconstructed digest must match the independently supplied authenticated target digest. No output overwrites an existing pack; failed output is discarded.

CI generates deterministic synthetic fixtures and verifies the Python producer against the actual Godot decoder, including wrong base, wrong digest, malformed and truncated patches. Synthetic savings are not evidence of real game update savings.

Remaining integration:
- Benchmark real consecutive release PCKs, including artwork changes; publish only smaller patches alongside full ZIPs. Never depend on availability of a patch.
- Add authenticated release metadata and exact-base selection. Only apply against a verified local base. Download and verify the delta before reconstruction; preserve full-pack fallback, pending/active trial behavior, and restart rollback.
- Test skipped versions, interrupted transfer, low storage, corrupted local base and Android device performance. Updater bootstrap changes require a compatible signed APK.
- Keep all releases private and do not send authentication to storage redirects.

The initial patch format is experimental until device and release integration tests pass. The APK-embedded pack is not currently available as an exact standalone PCK; the incremental path will initially require an already-downloaded full pack as its base.


## Stage 4: optional release assets and automatic selection

Real PR #141 / DEV #336 benchmark: 142,636,175-byte full ZIP; 7,596,753-byte delta from DEV #335 (94.67% savings), and 7,409,663 bytes from DEV #333 (94.81%). Both reconstructed exactly. The result is specific to those builds.

Generate at most two patches from verified prior releases, stage only if a patch saves at least 10% versus the full compressed ZIP, and publish only after the benchmark step completes successfully. Full ZIP is always included. Raw delta asset name: `ShadowEntry-delta-v1-a1-e4.7.2-BASE_RUN-BASE_SHA256-TARGET_SHA256.bin`. The authenticated asset metadata provides the expected transfer size/digest; release identity and successful main workflow provenance are checked before installation. The target digest is tied to the exact exported pack by CI.

The new APK updater searches the verified target release for the smallest compatible patch with an exact local base file, validates the downloaded asset, reconstructs into a new PCK and stages the usual pending metadata. Missing or invalid base, failed transfer, wrong digest or failed reconstruction fall back to the verified full ZIP. No patch modifies the running pack. Existing startup trial and rollback remain unchanged. The APK-embedded base is not directly reused; if no matching downloaded PCK exists, the first update will still be full. Previous APKs continue consuming full ZIP assets. Install a new signed APK over the existing app; never uninstall just to update. Android visual, timing, low-storage, interrupted-transfer and rollback acceptance still pending.
