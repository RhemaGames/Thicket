#!/usr/bin/env bash
# Exports the arcade app into dist/thicket-arcade-<version>-linux-x86_64.tar.gz
#
#   GODOT=/path/to/godot packaging/package.sh
#
# The tarball holds Thicket.x86_64 + Thicket.pck (keep them side by side), godot-runner (GODOT itself: it runs the
# .pck games, which a release export can't), a `thicket` launcher, the .desktop file, the icon, LICENSE and README. packaging/flatpak/build.sh builds the Flatpak from it, and Thicket-Service's
# packaging/publish.sh --arcade publishes it. Needs the Godot export templates for the editor's version.

set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
GODOT=${GODOT:-godot}
command -v "$GODOT" >/dev/null || { echo "Godot not found; set GODOT=/path/to/godot" >&2; exit 1; }
[ -f "$ROOT/addons/thicket_sdk/plugin.cfg" ] || { echo "thicket_sdk is missing: git submodule update --init" >&2; exit 1; }
[ -f "$ROOT/addons/thicket_design/themes/light.tres" ] || { echo "thicket_design is missing: git submodule update --init" >&2; exit 1; }

VERSION=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$ROOT/project.godot")
NAME=thicket-arcade-${VERSION:?no config/version in project.godot}-linux-x86_64
BUILD=$ROOT/build/$NAME
rm -rf "$BUILD"
mkdir -p "$BUILD" "$ROOT/dist"
# Godot mustn't scan its own output (whole exported trees and tarballs)
touch "$ROOT/build/.gdignore" "$ROOT/dist/.gdignore"

# export_presets.cfg isn't in git: a fresh clone gets packaging's Linux preset
if [ ! -f "$ROOT/export_presets.cfg" ]; then
	cp "$ROOT/packaging/export_presets.cfg" "$ROOT/export_presets.cfg"
elif ! grep -qx 'name="Linux"' "$ROOT/export_presets.cfg"; then
	echo "export_presets.cfg has no preset named Linux (packaging/export_presets.cfg has one)" >&2; exit 1
fi

echo "==> Exporting $NAME"
# A fresh clone has no imported resources until this has run.
# Godot 4.6.3 sometimes crashes on the first import of a fresh clone; the next one finishes it (478).
for try in 1 2 3; do
	"$GODOT" --headless --path "$ROOT" --import && break
	[ "$try" -lt 3 ] || { echo "Import failed three times" >&2; exit 1; }
	echo "==> The import failed, trying again" >&2
done
# The build's server (server.cfg), only while it's exported: the repo's config has none
KEEP=$(mktemp -d)
cp -p "$ROOT/thicket_config.dat" "$KEEP/config.dat"
trap 'cp -p "$KEEP/config.dat" "$ROOT/thicket_config.dat"; rm -rf "$KEEP"' EXIT
mkdir "$KEEP/empty"; echo 'config_version=5' >"$KEEP/empty/project.godot"
"$GODOT" --headless --path "$KEEP/empty" -s "$ROOT/packaging/set_server.gd" -- "$ROOT/packaging/server.cfg" "$ROOT/thicket_config.dat"
"$GODOT" --headless --path "$ROOT" --export-release "Linux" "$BUILD/Thicket.x86_64"
[ -f "$BUILD/Thicket.pck" ] || { echo "Export failed: no Thicket.pck" >&2; exit 1; }

cat >"$BUILD/thicket" <<'SH'
#!/bin/sh
# Starts the arcade app from wherever this folder is (the .pck must sit next to the binary)
here=$(dirname "$(readlink -f "$0")")
exec "$here/Thicket.x86_64" "$@"
SH
# Release exports refuse --main-pack, so .pck games run with Godot's own binary of the same version (172)
want=$("$GODOT" --version | cut -d. -f1-3)
have=$(sed -n 's/^config\/features=PackedStringArray("\([0-9.]*\)".*/\1/p' "$ROOT/project.godot")
case $want in "$have"*) ;; *) echo "GODOT is $want, the project is for $have" >&2; exit 1 ;; esac
install -m 0755 "$(readlink -f "$(command -v "$GODOT")")" "$BUILD/godot-runner"
chmod 0755 "$BUILD/thicket" "$BUILD/Thicket.x86_64"
install -m 0644 "$ROOT/packaging/com.rhemagames.Thicket.desktop" "$BUILD/"
install -m 0644 "$ROOT/Img/thicket-Icon.svg" "$BUILD/com.rhemagames.Thicket.svg"
install -m 0644 "$ROOT/LICENSE" "$ROOT/README.md" "$BUILD/"

tar -C "$ROOT/build" --owner=0 --group=0 -czf "$ROOT/dist/$NAME.tar.gz" "$NAME"
echo "==> dist/$NAME.tar.gz"
