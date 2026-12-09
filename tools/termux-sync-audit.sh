#!/data/data/com.termux/files/usr/bin/bash
set -u

PROJECT="$HOME/storage/shared/GodotProjects/ShadowEntry"
cd "$PROJECT" || exit 1

STAMP="$(date +%Y%m%d-%H%M%S)"
REPORT="$HOME/shadow-entry-sync-audit-$STAMP.txt"
REMOTE="dropbox:/Termux-ChatGPT/results/shadow-entry-sync-audit-$STAMP.txt"

{
  echo "SHADOW ENTRY SYNC AND AUDIT"
  echo "DATE: $(date)"
  echo "PROJECT: $PWD"
  echo
  echo "===== GIT ====="
  git status --short --branch
  git log -1 --oneline
  echo
  echo "===== WHITESPACE CHECK ====="
  git diff --check
  echo "DIFF_CHECK_EXIT: $?"
  echo
  echo "===== PROJECT FILES ====="
  git ls-files
  echo
  echo "===== GODOT CLI ====="
  if command -v godot >/dev/null 2>&1; then
    godot --version
  elif command -v godot4 >/dev/null 2>&1; then
    godot4 --version
  else
    echo "Godot CLI not installed in Termux; use Android Godot Editor for import/runtime validation."
  fi
  echo
  echo "===== ANDROID GODOT PACKAGE ====="
  cmd package list packages 2>&1 | grep -i godot || true
  echo
  echo "===== SCRIPT CHECKSUMS ====="
  sha256sum scripts/main.gd scripts/actors/operative.gd scenes/main.tscn
  echo
  echo "===== AUDIT END ====="
} > "$REPORT" 2>&1

if rclone copyto "$REPORT" "$REMOTE"; then
  echo "UPLOAD_COMMAND: SUCCESS" >> "$REPORT"
else
  echo "UPLOAD_COMMAND: FAILED" >> "$REPORT"
  exit 2
fi

rclone lsf "dropbox:/Termux-ChatGPT/results" | grep -F "shadow-entry-sync-audit-$STAMP.txt" >/dev/null || exit 3
echo "REMOTE_VERIFY: SUCCESS" >> "$REPORT"
