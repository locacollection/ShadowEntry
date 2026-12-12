# Private development release channel

The old Actions artifact quota blocked DEV 307 despite successful tests and APK signing. GitHub Actions still builds, tests and signs the game. On main only it publishes a private prerelease containing the OTA ZIP (manifest.json and update.pck), and, when required, a signed APK, APK checksum and build information. GitHub CLI publishes the release after its assets upload. The workflow refuses publication if the repository is public. PRs validate but do not publish. Optional diagnostic archives may still be attempted on failures; they are not required.

Tag: dev-v1-RUN_NUMBER-RUN_ID-RUN_ATTEMPT-COMMIT_SHA. Each attempt has a separate tag. The updater accepts only uploaded assets with SHA-256 digests from non-draft development prereleases whose tag and commit match a successful Godot CI run on main. The ZIP digest, inner manifest, ABI, engine, monotonic run number and PCK digest remain mandatory. Direct asset responses and HTTPS redirects are supported; authorization is never forwarded to redirected storage. Existing pending/active trial rollback is unchanged.

## One-time installation

The existing APK's loader only knows Actions artifacts and cannot discover these releases. After a successful main release, install its new signed APK over the existing app if the signature matches. Do not uninstall merely to update; preserve application data and credentials. A fine-grained GitHub token scoped to this private repository needs Contents: Read and Actions: Read (no write permission). Do not share token values. The updater still uses its app-private token storage. Open Developer Updates to check the new channel.

The first successful release must contain an APK. Later resource-only builds can publish OTA alone using the last verified release APK baseline. The 256 MiB cap remains. No old release or artifact is deleted by this migration. First release upload and Android installation/download still need real verification. GitHub compute and applicable service limits still apply.

References: https://cli.github.com/manual/gh_release_create ; https://docs.github.com/en/rest/releases/assets?apiVersion=2022-11-28
