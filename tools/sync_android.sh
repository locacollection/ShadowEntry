#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

PROJECT_DIR="$HOME/storage/shared/GodotProjects/ShadowEntry_GitHub"

if [ ! -d "$PROJECT_DIR/.git" ]; then
  echo "Shadow Entry clone not found. Run the one-time setup in ANDROID_SYNC.md first."
  exit 1
fi

git -C "$PROJECT_DIR" pull --ff-only origin main
echo
echo "Shadow Entry is up to date."
echo "Open this project in Godot Android: $PROJECT_DIR"
