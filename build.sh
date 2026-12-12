#!/usr/bin/env bash
# Build a .deb of SimpMusic from the pinned upstream AppImage release.
#
# The upstream project (maxrave-dev/SimpMusic, GPL-3.0) publishes a Linux
# x86_64 AppImage but no .deb. This script downloads that exact release
# asset, verifies its SHA-256 against the digest published on the upstream
# GitHub release, extracts the AppImage, and installs its (relocatable)
# contents under /opt/simpmusic in a .deb, so no FUSE is needed at runtime.
#
# To package a newer upstream release, update UPSTREAM_VERSION and
# APPIMAGE_SHA256 below (the sha256 digest shown for SimpMusic-x86_64.AppImage
# on https://github.com/maxrave-dev/SimpMusic/releases), then bump
# DEB_REVISION back to 1.
set -euo pipefail

UPSTREAM_VERSION="2.8.0"
UPSTREAM_TAG="v${UPSTREAM_VERSION}"
APPIMAGE_NAME="SimpMusic-x86_64.AppImage"
APPIMAGE_URL="https://github.com/maxrave-dev/SimpMusic/releases/download/${UPSTREAM_TAG}/${APPIMAGE_NAME}"
APPIMAGE_SHA256="e267abb50c13e5f04c17f6012013aebeb5506b2f9166a92c4069875aec2b05c2"
DEB_REVISION="${DEB_REVISION:-1}"
PKG_VERSION="${UPSTREAM_VERSION}-${DEB_REVISION}"
ARCH="amd64"

# Upstream v2.8.0 release date; used for file timestamps so rebuilds of the
# same pin produce the same package contents.
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1797071165}"

cd "$(dirname "$0")"
WORK_DIR="${WORK_DIR:-$PWD/.build}"
DIST_DIR="${DIST_DIR:-$PWD/dist}"
CACHE_DIR="$WORK_DIR/cache"
PKGROOT="$WORK_DIR/pkgroot"
APPIMAGE_PATH="$CACHE_DIR/$APPIMAGE_NAME"
DEB_NAME="simpmusic_${PKG_VERSION}_${ARCH}.deb"
DEB_PATH="$DIST_DIR/$DEB_NAME"

mkdir -p "$CACHE_DIR" "$DIST_DIR"

verify_appimage() {
    echo "${APPIMAGE_SHA256}  $APPIMAGE_PATH" | sha256sum -c - >/dev/null 2>&1
}

if [ -f "$APPIMAGE_PATH" ] && verify_appimage; then
    echo "Using cached $APPIMAGE_NAME (checksum OK)"
else
    echo "Downloading $APPIMAGE_URL"
    curl -fL --retry 3 -o "$APPIMAGE_PATH.part" "$APPIMAGE_URL"
    mv "$APPIMAGE_PATH.part" "$APPIMAGE_PATH"
    if ! verify_appimage; then
        echo "ERROR: SHA-256 mismatch for $APPIMAGE_NAME" >&2
        echo "Expected: $APPIMAGE_SHA256" >&2
        echo "Actual:   $(sha256sum "$APPIMAGE_PATH" | cut -d' ' -f1)" >&2
        rm -f "$APPIMAGE_PATH"
        exit 1
    fi
    echo "Checksum OK: $APPIMAGE_SHA256"
fi

# Extract the AppImage (no FUSE needed for --appimage-extract).
rm -rf "$WORK_DIR/squashfs-root"
chmod +x "$APPIMAGE_PATH"
(cd "$WORK_DIR" && "$APPIMAGE_PATH" --appimage-extract >/dev/null)
SRC="$WORK_DIR/squashfs-root"
for required in AppRun bin/simpmusic simpmusic.png simpmusic.desktop; do
    if [ ! -e "$SRC/$required" ]; then
        echo "ERROR: extracted AppImage is missing $required" >&2
        exit 1
    fi
done

# Stage the package tree.
rm -rf "$PKGROOT"
mkdir -p \
    "$PKGROOT/DEBIAN" \
    "$PKGROOT/opt/simpmusic" \
    "$PKGROOT/usr/bin" \
    "$PKGROOT/usr/share/applications" \
    "$PKGROOT/usr/share/icons/hicolor/1024x1024/apps" \
    "$PKGROOT/usr/share/pixmaps" \
    "$PKGROOT/usr/share/doc/simpmusic"

cp -a --no-preserve=ownership "$SRC/AppRun" "$SRC/bin" "$SRC/lib" "$SRC/simpmusic.png" \
    "$SRC/simpmusic.desktop" "$PKGROOT/opt/simpmusic/"
install -m 0755 packaging/simpmusic "$PKGROOT/usr/bin/simpmusic"
install -m 0644 packaging/simpmusic.desktop \
    "$PKGROOT/usr/share/applications/simpmusic.desktop"
install -m 0644 "$SRC/simpmusic.png" \
    "$PKGROOT/usr/share/icons/hicolor/1024x1024/apps/simpmusic.png"
install -m 0644 "$SRC/simpmusic.png" \
    "$PKGROOT/usr/share/pixmaps/simpmusic.png"
install -m 0644 packaging/copyright \
    "$PKGROOT/usr/share/doc/simpmusic/copyright"

cat > "$WORK_DIR/changelog" <<EOF
simpmusic (${PKG_VERSION}) unstable; urgency=medium

  * Package upstream SimpMusic ${UPSTREAM_VERSION} (AppImage extracted to
    /opt/simpmusic, checksum-verified against the upstream release digest).

 -- yoshi507  $(date -u -d "@${SOURCE_DATE_EPOCH}" '+%a, %d %b %Y %H:%M:%S +0000')
EOF
gzip -9 -n -c "$WORK_DIR/changelog" > "$PKGROOT/usr/share/doc/simpmusic/changelog.gz"
chmod 0644 "$PKGROOT/usr/share/doc/simpmusic/changelog.gz"

INSTALLED_SIZE="$(du -sk --exclude=DEBIAN "$PKGROOT" | cut -f1)"
cat > "$PKGROOT/DEBIAN/control" <<EOF
Package: simpmusic
Version: ${PKG_VERSION}
Section: sound
Priority: optional
Architecture: ${ARCH}
Maintainer: yoshi507
Installed-Size: ${INSTALLED_SIZE}
Depends: libc6, libstdc++6, libgl1, libx11-6, libxext6, libxi6, libxrender1, libxtst6, libfontconfig1, libfreetype6
Homepage: https://github.com/maxrave-dev/SimpMusic
Description: SimpMusic - FOSS YouTube Music client (unofficial .deb)
 SimpMusic is a free and open-source YouTube Music client with features
 from Spotify, SponsorBlock and ReturnYouTubeDislike, built with Compose
 Multiplatform.
 .
 This unofficial package repackages the official upstream Linux AppImage
 (checksum-verified, extracted under /opt/simpmusic). The app, its bundled
 runtime and libmpv are by the SimpMusic project and licensed GPL-3.0;
 source: https://github.com/maxrave-dev/SimpMusic/releases/tag/${UPSTREAM_TAG}
EOF

# Normalise permissions (extracted AppImage / build umask can leave
# restrictive or setgid modes that dpkg-deb rejects or users can't read).
chmod -R u+rwX,go+rX,go-w "$PKGROOT"
chmod 0755 "$PKGROOT/DEBIAN"

# Normalise timestamps for reproducibility.
find "$PKGROOT" -exec touch -h -d "@${SOURCE_DATE_EPOCH}" {} +

rm -f "$DEB_PATH"
# zstd: fast to build and installable by dpkg on Debian 11+,
# Ubuntu 22.04+ and Linux Mint 21+.
dpkg-deb --build --root-owner-group -Zzstd -z3 "$PKGROOT" "$DEB_PATH"

(cd "$DIST_DIR" && sha256sum "$DEB_NAME" > "$DEB_NAME.sha256")

echo
dpkg-deb --info "$DEB_PATH"
echo "Built: $DEB_PATH"
echo "SHA-256: $(cut -d' ' -f1 "$DEB_PATH.sha256")"

if [ -n "${GITHUB_OUTPUT:-}" ]; then
    {
        echo "version=${UPSTREAM_VERSION}"
        echo "pkg_version=${PKG_VERSION}"
        echo "deb_name=${DEB_NAME}"
        echo "deb_path=${DEB_PATH}"
    } >> "$GITHUB_OUTPUT"
fi
