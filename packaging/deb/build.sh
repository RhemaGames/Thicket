#!/usr/bin/env bash
# Builds dist/thicket-desktop_<v>-<r>_amd64.deb, Thicket for someone's own computer, from
# dist/thicket-arcade-<v>-linux-x86_64.tar.gz (packaging/package.sh), the same build as the Flatpak.
#
#   packaging/deb/build.sh
#   PKG_RELEASE=2      the package's release number (default 1), for a rebuild of the same version
#
# Needs only dpkg-deb. Thicket-Service's packaging/publish.sh --deb puts it in the apt repository, whose index is signed.

set -euo pipefail
umask 022
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
HERE=$ROOT/packaging/deb
PKG=thicket-desktop
ID=com.rhemagames.Thicket
VERSION=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$ROOT/project.godot")
RELEASE=${PKG_RELEASE:-1}
[[ $RELEASE =~ ^[0-9]+$ ]] || { echo "PKG_RELEASE must be a number" >&2; exit 1; }
TARBALL=$ROOT/dist/thicket-arcade-${VERSION:?no config/version in project.godot}-linux-x86_64.tar.gz
[ -f "$TARBALL" ] || { echo "No $TARBALL (packaging/package.sh)" >&2; exit 1; }

mkdir -p "$ROOT/build"
WORK=$(mktemp -d "$ROOT/build/deb.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/in"
tar -C "$WORK/in" --strip-components=1 -xzf "$TARBALL"
D=$WORK/$PKG
APP=$D/usr/lib/$PKG
DOC=$D/usr/share/doc/$PKG
install -d "$D/DEBIAN" "$APP" "$D/usr/bin" "$D/usr/share/applications" "$D/usr/share/icons/hicolor/scalable/apps" "$DOC"
install -m 0755 "$WORK/in/Thicket.x86_64" "$WORK/in/godot-runner" "$APP/"
install -m 0644 "$WORK/in/Thicket.pck" "$APP/"
# Its own names, so it can be installed beside the Flatpak
printf '#!/bin/sh\nexec /usr/lib/thicket-desktop/Thicket.x86_64 "$@" -- --mode=desktop\n' >"$D/usr/bin/$PKG"; chmod 0755 "$D/usr/bin/$PKG"
sed "s/^Exec=.*/Exec=$PKG/; s/^Icon=.*/Icon=$PKG/" "$WORK/in/$ID.desktop" >"$D/usr/share/applications/$PKG.desktop"
install -m 0644 "$WORK/in/$ID.svg" "$D/usr/share/icons/hicolor/scalable/apps/$PKG.svg"
install -m 0644 "$HERE/copyright" "$DOC/copyright"
MAINTAINER=$(sed -n 's/^Maintainer: //p' "$HERE/control")
printf '%s (%s-%s) stable; urgency=medium\n\n  * Version %s, package release %s.\n\n -- %s  %s\n' \
	"$PKG" "$VERSION" "$RELEASE" "$VERSION" "$RELEASE" "$MAINTAINER" "$(LC_ALL=C date -R)" | gzip -9n >"$DOC/changelog.Debian.gz"
sed "s/@VERSION@/$VERSION/; s/@RELEASE@/$RELEASE/" "$HERE/control" >"$D/DEBIAN/control"
printf 'Installed-Size: %s\n' "$(du -sk --exclude=DEBIAN "$D" | cut -f1)" >>"$D/DEBIAN/control"
OUT=$ROOT/dist/${PKG}_${VERSION}-${RELEASE}_amd64.deb
dpkg-deb --root-owner-group -Zxz --build "$D" "$OUT" >/dev/null
echo "==> dist/${OUT##*/}"
