#!/usr/bin/env bash
# Builds the Flatpak com.rhemagames.Thicket from dist/thicket-arcade-<v>-linux-x86_64.tar.gz (packaging/package.sh):
#   build/flatpak/repo                       an OSTree repo, signed; Thicket-Service's publish.sh --flatpak sends it
#   dist/thicket-arcade-<v>.flatpak          a single-file bundle (flatpak install --bundle)
#
#   packaging/flatpak/build.sh
#   THICKET_PKG_HOME=DIR   the archive key's folder (Thicket-Service's packaging/keygen.sh; default ~/.config/thicket-packaging)
#   NO_SIGN=1              an unsigned repo (a look only: flatpak refuses it unless the remote is added --no-gpg-verify)
#
# flatpak-builder runs in Flathub's builder image (privileged: it uses bubblewrap), so this machine needs only docker.

set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
HERE=$ROOT/packaging/flatpak
VERSION=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$ROOT/project.godot")
ID=com.rhemagames.Thicket
TARBALL=$ROOT/dist/thicket-arcade-${VERSION:?no config/version in project.godot}-linux-x86_64.tar.gz
PKG_HOME=${THICKET_PKG_HOME:-$HOME/.config/thicket-packaging}
IMAGE=ghcr.io/flathub-infra/flatpak-github-actions:freedesktop-25.08
WORK=$ROOT/build/flatpak

log() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

[ -f "$TARBALL" ] || die "No $TARBALL (packaging/package.sh)"
if [ "${NO_SIGN:-0}" = 1 ]; then FPR=""
else
	FPR=$(cat "$PKG_HOME/fingerprint" 2>/dev/null) || die "No signing key in $PKG_HOME (NO_SIGN=1 for an unsigned look)"
	GNUPGHOME=$PKG_HOME/gnupg gpg --batch --list-secret-keys "$FPR" >/dev/null 2>&1 || die "The key $FPR isn't in $PKG_HOME/gnupg"
fi

mkdir -p "$ROOT/build" "$ROOT/dist"; touch "$ROOT/build/.gdignore" "$ROOT/dist/.gdignore"
rm -rf "$WORK/src" "$WORK/builddir" "$WORK/keys"; mkdir -p "$WORK/src/app" "$WORK/keys"
tar -C "$WORK/src/app" --strip-components=1 -xzf "$TARBALL"
cp "$HERE/$ID.yml" "$WORK/src/"
sed "s/@VERSION@/$VERSION/; s/@DATE@/$(date -u +%F)/" "$HERE/$ID.metainfo.xml" >"$WORK/src/app/$ID.metainfo.xml"
# The container gets a copy of the key folder, not the folder itself
[ -z "$FPR" ] || { cp -a "$PKG_HOME/gnupg/." "$WORK/keys/"; rm -f "$WORK/keys"/S.* "$WORK/keys"/*.lock; }
trap 'rm -rf "$WORK/keys"' EXIT

log "building $ID $VERSION ($IMAGE)"
docker run --rm --privileged -v "$WORK:/work" -e FPR="$FPR" -e ID="$ID" -e VERSION="$VERSION" \
	-e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" "$IMAGE" bash -c '
	set -e
	cd /work
	sign=()
	if [ -n "$FPR" ]; then
		export GNUPGHOME=/tmp/gnupg; cp -r /work/keys "$GNUPGHOME"; chmod -R go-rwx "$GNUPGHOME"
		sign=(--gpg-sign="$FPR" --gpg-homedir="$GNUPGHOME")
	fi
	flatpak-builder --disable-rofiles-fuse --force-clean --repo=repo "${sign[@]}" --default-branch=stable \
		builddir "src/$ID.yml"
	flatpak build-update-repo --prune --prune-depth=2 --generate-static-deltas "${sign[@]}" repo
	flatpak build-bundle repo "thicket-arcade-$VERSION.flatpak" "$ID" stable \
		--runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo "${sign[@]}"
	appstreamcli validate --no-net "builddir/files/share/metainfo/$ID.metainfo.xml" || true
	desktop-file-validate "builddir/files/share/applications/$ID.desktop"
	if [ -n "$FPR" ]; then  # the repo checks out as a client sees it: a remote with the public key alone
		gpg --export "$FPR" > /tmp/key.gpg
		flatpak remote-add --user --gpg-import=/tmp/key.gpg check file:///work/repo
		flatpak remote-ls --user check --columns=ref | grep -qx "app/$ID/x86_64/stable" \
			|| { echo "the signed repo does not verify with the public key" >&2; exit 1; }
	fi
	chown -R "$HOST_UID:$HOST_GID" /work' || die "flatpak build failed"
mv "$WORK/thicket-arcade-$VERSION.flatpak" "$ROOT/dist/"
log "$WORK/repo"
log "dist/thicket-arcade-$VERSION.flatpak"
