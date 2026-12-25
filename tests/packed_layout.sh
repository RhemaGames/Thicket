#!/usr/bin/env bash
# Every scene has the same layout in an export as in the project (0.4.5, 413). No network.
#   GODOT=/path/to/godot-4.6 tests/packed_layout.sh [Thicket.pck]     without a .pck it exports one (about 20 s)
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
: "${GODOT:?Set GODOT to a Godot 4.6 binary}"
T=$(mktemp -d -t thicket-packed.XXXXXX)
trap 'rm -rf "$T"' EXIT
PCK=${1:-$T/app.pck}
box() { timeout 100 bwrap --unshare-net --unshare-pid --die-with-parent --dev-bind / / --proc /proc "$@"; }
[ -n "${1:-}" ] || box "$GODOT" --headless --path "$HERE" --export-pack Linux "$PCK" >"$T/export.log" 2>&1 || { tail "$T/export.log"; exit 1; }
cd "$HERE"
# DashBoard.tscn is a 2020 page nothing opens
SCENES=$(git ls-files -co --exclude-standard '*.tscn' | grep -vx DashBoard.tscn | sed 's|^|res://|'; cd addons/thicket_sdk && git ls-files UI | grep '\.tscn$' | sed 's|^|res://addons/thicket_sdk/|')
export SCENES
OUT=$T/source XDG_DATA_HOME=$T/a box "$GODOT" --headless --path "$HERE" -s res://tests/packed_layout.gd >"$T/a.log" 2>&1 &
(cd "$T" && OUT=$T/packed XDG_DATA_HOME=$T/b box "$GODOT" --headless --main-pack "$PCK" -s "$HERE/tests/packed_layout.gd" >"$T/b.log" 2>&1) &
wait
[ -s "$T/source" ] && [ -s "$T/packed" ] || { echo "FAIL  the layouts were read"; tail -5 "$T"/[ab].log; exit 1; }
if diff "$T/source" "$T/packed" >"$T/diff"; then
	echo "PASS  $(wc -l <"$T/source") controls in $(wc -l <<<"$SCENES") scenes have the same layout in the export"
else
	echo "FAIL  $(grep -c '^<' "$T/diff") controls lose their layout in an export (set layout_mode in the scene):"
	grep '^<' "$T/diff" | cut -c1-200 | head -"${LINES_SHOWN:-15}"; exit 1
fi
