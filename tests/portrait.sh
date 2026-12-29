#!/usr/bin/env bash
# The arcade's screens in portrait and landscape, as PNGs for review (0.4.0, 215). It runs with no network, in a
# display of its own: nothing here can reach a real Thicket service.
#   GODOT=/path/to/godot-4.6 tests/portrait.sh [OUT]
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
: "${GODOT:?Set GODOT to a Godot 4.6 binary}"
OUT=${1:-$HOME/Videos/thicket-portrait-$(date +%Y-%m-%d-%H%M)}
for need in bwrap Xvfb; do command -v $need >/dev/null || { echo "$need is needed" >&2; exit 1; }; done
XDG=$(mktemp -d -t thicket-portrait.XXXXXX)
trap 'rm -rf "$XDG"' EXIT
mkdir -p "$OUT"
export OUT XDG_DATA_HOME=$XDG GODOT HERE
# Drawn in software: on a display nobody sees, the graphics card's driver can wait a second for every frame
timeout 300 bwrap --unshare-net --unshare-pid --die-with-parent --dev-bind / / --proc /proc --tmpfs /tmp --bind "$XDG" "$XDG" --bind "$OUT" "$OUT" bash -c '
	Xvfb :78 -screen 0 1280x800x24 -nolisten tcp >/dev/null 2>&1 &
	sleep 1
	DISPLAY=:78 WAYLAND_DISPLAY= LIBGL_ALWAYS_SOFTWARE=1 "$GODOT" --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
		--path "$HERE" --windowed --resolution 320x240 -s res://tests/portrait.gd' >"$XDG/log" 2>&1 || true
grep -E '^(PASS|FAIL|SUMMARY)|SCRIPT ERROR|Parse Error' -A2 "$XDG/log" | grep -vE '^--$' || tail -20 "$XDG/log"
echo "Screens in $OUT"
grep -q '^SUMMARY' "$XDG/log" && ! grep -qE '^FAIL|SCRIPT ERROR' "$XDG/log"
