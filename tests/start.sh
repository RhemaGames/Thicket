#!/usr/bin/env bash
# Which screen the app opens: arcade, desktop or the question (0.4.5, 407). No network, a home folder of its own.
#   GODOT=/path/to/godot-4.6 tests/start.sh
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
: "${GODOT:?Set GODOT to a Godot 4.6 binary}"
XDG=$(mktemp -d -t thicket-start.XXXXXX)
trap 'rm -rf "$XDG"' EXIT
XDG_DATA_HOME=$XDG HOME=$XDG timeout 80 bwrap --unshare-net --unshare-pid --die-with-parent --dev-bind / / --proc /proc \
	"$GODOT" --headless --path "$HERE" -s res://tests/start_test.gd >"$XDG/log" 2>&1 || true
grep -E '^(PASS|FAIL|SUMMARY)|SCRIPT ERROR|Parse Error' -A2 "$XDG/log" | grep -vE '^--$' || tail -20 "$XDG/log"
grep -q '^SUMMARY' "$XDG/log" && ! grep -qE '^FAIL|SCRIPT ERROR' "$XDG/log"
