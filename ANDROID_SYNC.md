# Android sync without repeating Git commands

The GitHub repository is the source of truth. Keep the existing tested phone project untouched; the GitHub clone uses a separate folder named `ShadowEntry_GitHub`.

## One-time setup

1. Install **Termux:Widget** from the same F-Droid source as Termux.
2. In Termux, run:

```bash
mkdir -p "$HOME/storage/shared/GodotProjects"
gh repo clone locacollection/ShadowEntry "$HOME/storage/shared/GodotProjects/ShadowEntry_GitHub"
mkdir -p "$HOME/.shortcuts"
cp "$HOME/storage/shared/GodotProjects/ShadowEntry_GitHub/tools/sync_android.sh" "$HOME/.shortcuts/ShadowEntry-Sync"
chmod +x "$HOME/.shortcuts/ShadowEntry-Sync"
```

3. Add the Termux:Widget widget to the Android home screen. Tap **ShadowEntry-Sync** whenever you want the latest GitHub version. It runs `git pull` for you.
4. In Godot Android Editor, import:
   `/storage/emulated/0/GodotProjects/ShadowEntry_GitHub/project.godot`

## Important

- The original `ShadowEntry` phone project is not overwritten.
- Do not delete `ShadowEntry_Archive_2026-12-08`.
- A sync updates project files only. It does not prove the project runs; open it in Godot and check the debugger after importing.
- The repository is private, so Termux must already be authenticated with `gh auth login`.
- This shortcut syncs from the `main` branch. New commits merged to `main` will appear on the next tap.
