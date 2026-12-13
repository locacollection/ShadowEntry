# Verified development release channel

The old Actions artifact quota blocked DEV 307 despite successful tests and APK signing. GitHub Actions still builds, tests and signs the game. On main only it publishes a development prerelease containing the OTA ZIP (manifest.json and update.pck), and, when required, a signed APK, APK checksum and build information. GitHub CLI publishes the release after its assets upload. Publication is restricted to trusted push/manual runs on locacollection/ShadowEntry main, independent of repository visibility. Public releases and workflow logs are visible to everyone. PRs validate but do not publish. Optional diagnostic archives may still be attempted on failures; they are not required.

Tag: dev-v1-RUN_NUMBER-RUN_ID-RUN_ATTEMPT-COMMIT_SHA. Each attempt has a separate tag. The updater accepts only uploaded assets with SHA-256 digests from non-draft development prereleases whose tag and commit match a successful Godot CI run on main. The ZIP digest, inner manifest, ABI, engine, monotonic run number and PCK digest remain mandatory. Direct asset responses and HTTPS redirects are supported; authorization is never forwarded to redirected storage. Existing pending/active trial rollback is unchanged.

## One-time installation

The existing APK's loader only knows Actions artifacts and cannot discover these releases. After a successful main release, install its new signed APK over the existing app if the signature matches. Do not uninstall merely to update; preserve application data and credentials. A fine-grained GitHub token scoped to this repository needs Contents: Read and Actions: Read (no write permission). Do not share token values. The updater still uses its app-private token storage. Open Developer Updates to check the new channel.

The first successful release must contain an APK. Later resource-only builds can publish OTA alone using the last verified release APK baseline. The 256 MiB cap remains. No old release or artifact is deleted by this migration. First release upload and Android installation/download still need real verification. GitHub compute and applicable service limits still apply.

References: https://cli.github.com/manual/gh_release_create ; https://docs.github.com/en/rest/releases/assets?apiVersion=2022-11-28


## Public repository migration (DEV #405)

Public visibility restored hosted Actions access, but the old publisher and delta benchmark intentionally rejected public repositories. Those guards now verify the exact repository identity. The approved migration changes only release automation, not the installed bootstrap, so the APK-selection policy recognizes the exact reviewed workflow blob against the verified DEV #403 APK baseline. Subsequent native/bootstrap changes and unknown workflow changes still require a full APK. The isolated character candidate audit does not contribute to the APK.

The existing updater can continue using a valid saved read-only token against public GitHub Releases. Its verification still checks successful main workflow identity, asset digests, manifest and pack hashes, compatibility, monotonic version and rollback. These are GitHub-backed integrity checks, not an independent cryptographic OTA signature. Anonymous public update checks can be introduced with a future protected bootstrap build.

### Android signing on the public repository

Never store private signing keys in Actions caches, artifacts, repository files or logs. The prior development debug keystore was cached when the repository was private and may now be accessible to public-repository workflows; treat it as potentially exposed. Delete the legacy cache named shadow-entry-debug-signing-v1 from repository Actions caches. Deletion cannot establish that nobody previously accessed it.

Future full APK builds require protected repository secrets SHADOW_ENTRY_ANDROID_KEYSTORE_B64, SHADOW_ENTRY_ANDROID_KEYSTORE_PASSWORD, SHADOW_ENTRY_ANDROID_KEY_ALIAS and SHADOW_ENTRY_ANDROID_CERT_SHA256. The build verifies its actual certificate digest against the approved value and deletes the temporary keystore; it never generates a replacement automatically or restores the old cache. Use a fresh protected signing key for future distribution, not the potentially exposed cached key. A different certificate cannot install over the existing Android package; plan and test a data-preserving migration before switching keys. OTA-only releases keep the current APK and do not require any signing-key secret. Do not uninstall the existing app merely to test a new release.

No new secret has been provisioned or rotated by this change. No existing releases or user data are deleted. Public OTA delivery still requires main CI and an actual device check.
