#!/usr/bin/env bash
# Setup while the arcade's link to its server changes (388). Headless; no display or service needed.
#   GODOT=/path/to/godot-4.6 tests/setup_relink.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
: "${GODOT:?Set GODOT to a Godot 4.6 binary}"
XDG=$(mktemp -d -t thicket-setup.XXXXXX)
trap 'rm -rf "$XDG"' EXIT
XDG_DATA_HOME=$XDG timeout 120 "$GODOT" --headless --path "$HERE" -s res://tests/setup_relink.gd >"$XDG/log" 2>&1 || true
grep -E '^(PASS|FAIL|SUMMARY)|SCRIPT ERROR|Parse Error' "$XDG/log" || tail -20 "$XDG/log"
grep -q '^SUMMARY' "$XDG/log" && ! grep -qE '^FAIL|SCRIPT ERROR' "$XDG/log"
