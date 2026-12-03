#!/usr/bin/env bash
# The arcade's screens in portrait and landscape, as PNGs for review (0.4.0, 215). Opens a small window for a few
# seconds: it needs a display, not a Thicket service.
#   GODOT=/path/to/godot-4.6 tests/portrait.sh [OUT]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
: "${GODOT:?Set GODOT to a Godot 4.6 binary}"
OUT=${1:-$HOME/Videos/thicket-portrait-$(date +%Y-%m-%d-%H%M)}
XDG=$(mktemp -d -t thicket-portrait.XXXXXX)
trap 'rm -rf "$XDG"' EXIT
mkdir -p "$OUT"
OUT=$OUT XDG_DATA_HOME=$XDG timeout 300 "$GODOT" --path "$HERE" --windowed --resolution 320x240 -s res://tests/portrait.gd 2>&1 \
	| grep -E '^(PASS|FAIL|SUMMARY)|SCRIPT ERROR'
echo "Screens in $OUT"
