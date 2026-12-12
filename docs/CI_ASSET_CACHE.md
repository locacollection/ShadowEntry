# Development CI acceleration

This consolidates PRs 112 and 113 and retains the P1 world regression. Main is still the publication source; no PR artifact is served as an installed update. No tests or branch protections are removed.

- Downloaded Poly Haven assets and the pinned licensed character are cached together by source scripts and checked-out asset inputs.
- The six generated Blender GLBs and runtime-pack report are cached by generator, source textures, Blender version and checked-out inputs.
- Cache entries use exact keys, no broad restore prefixes. The source and generated caches are saved from main before Godot import (no generated import metadata). Each restore is checked against a sealed file inventory including byte sizes and SHA-256. GLBs are structurally validated every run. Integrity inventories detect corruption; they are not a replacement for trusted workflow provenance or provider authenticity.
- Cold runs still produce Blender diagnostic scenes and renders; warm runs reuse runtime assets and the manifest, and produce fresh validation reports. To refresh upstream content or recover a corrupted cache, change the relevant epoch in the workflow; do not bypass verification.
- PR pack export remains required for asset, updater, tooling, project and export configuration changes; main always exports and validates its published pack. Existing regression tests and APK selection policy are unchanged.
- Blender archive reuse still checks the publisher's checksum manifest before extraction.

Acceptance: verify one cold main run and at least one subsequent warm run with unchanged asset inputs, confirm cache hits and skipped download/generation steps, compare job durations and confirm the OTA artifact is available for the exact merged commit. Headless CI does not prove Android installation or graphics quality. The Phase 0 workflows use the change-scope gates from PR 113: full fixtures run when their inputs change, on manual dispatch, or when comparison history is unavailable. Routine gameplay changes skip unrelated fixture work. Verify both scoped and full runs. Repo-level auto-merge remains disabled.
