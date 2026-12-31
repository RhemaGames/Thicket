#!/usr/bin/env bash
# The desktop's pages as PNGs for review (0.4.5, 409), with made-up data. It runs with no network, in a display of
# its own: nothing here can reach a real Thicket service.
#   GODOT=/path/to/godot-4.6 tests/desktop.sh [OUT]
# EXPORTED=1 runs it on an exported pack, as people get it (550): an export can leave things out.
# MODE=dark takes them in dark. TEST=desktop_games (or another tests/desktop_*.gd) runs that one.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
: "${GODOT:?Set GODOT to a Godot 4.6 binary}"
OUT=${1:-$HOME/Videos/thicket-desktop-$(date +%Y-%m-%d-%H%M)}
for need in bwrap Xvfb; do command -v $need >/dev/null || { echo "$need is needed" >&2; exit 1; }; done
XDG=$(mktemp -d -t thicket-desktop.XXXXXX)
trap 'rm -rf "$XDG"' EXIT
mkdir -p "$OUT"
FROM="--path $HERE"
if [ "${EXPORTED:-0}" = 1 ]; then  # a copy, whose export has the tests in it
	mkdir "$XDG/app"
	rsync -a --exclude .git --exclude build --exclude dist "$HERE/" "$XDG/app/"
	sed 's|, tests/\*||' "$HERE/packaging/export_presets.cfg" >"$XDG/app/export_presets.cfg"
	timeout 100 bwrap --unshare-net --unshare-pid --die-with-parent --dev-bind / / --proc /proc "$GODOT" --headless --path "$XDG/app" --export-pack Linux "$XDG/app.pck" >"$XDG/export.log" 2>&1 || { tail "$XDG/export.log"; exit 1; }
	FROM="--main-pack $XDG/app.pck"
fi
export FROM OUT XDG_DATA_HOME=$XDG HOME=$XDG GODOT HERE  # a home of its own too: the app reads ~/Music
timeout 100 bwrap --unshare-net --unshare-pid --die-with-parent --dev-bind / / --proc /proc --tmpfs /tmp --bind "$XDG" "$XDG" --bind "$OUT" "$OUT" bash -c '
	Xvfb :77 -screen 0 1920x1080x24 -nolisten tcp >/dev/null 2>&1 &
	sleep 1
	DISPLAY=:77 WAYLAND_DISPLAY= LIBGL_ALWAYS_SOFTWARE=1 "$GODOT" --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
		$FROM --windowed --resolution 1900x1060 -s "res://tests/${TEST:-desktop}.gd"' >"$XDG/log" 2>&1 || true
grep -E '^(PASS|FAIL|SUMMARY)|SCRIPT ERROR|Parse Error|Node not found|Invalid' -A2 "$XDG/log" | grep -vE '^--$' || tail -20 "$XDG/log"
echo "Screens in $OUT"
if [ "${TEST:-desktop}" = desktop ]; then python3 "$HERE/addons/thicket_design/tools/spelling.py" "$HERE"; python3 "$HERE/addons/thicket_design/tools/scenes.py" "$HERE"; fi  # US spelling in what people see (545), and nodes an export leaves out (549)
grep -q '^SUMMARY' "$XDG/log" && ! grep -qE '^FAIL|SCRIPT ERROR' "$XDG/log"
