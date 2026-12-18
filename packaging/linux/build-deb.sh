#!/bin/sh
set -eu
VERSION="${1:-0.2.0}"
BUNDLE="app/build/linux/x64/release/bundle"
ROOT="dist/deb-root"
rm -rf "$ROOT"
mkdir -p "$ROOT/DEBIAN" "$ROOT/opt/e-system-church" \
  "$ROOT/usr/share/applications" "$ROOT/usr/share/icons/hicolor/512x512/apps" dist
cp -R "$BUNDLE"/. "$ROOT/opt/e-system-church/"
cp packaging/linux/e-system-church.desktop "$ROOT/usr/share/applications/"
cp app/assets/logo-e-system-pro-transparent.png \
  "$ROOT/usr/share/icons/hicolor/512x512/apps/e-system-church.png"
cat > "$ROOT/DEBIAN/control" <<EOF
Package: e-system-church
Version: $VERSION
Section: office
Priority: optional
Architecture: amd64
Maintainer: e-System Church
Depends: libgtk-3-0, libsecret-1-0
Description: Logiciel ordinateur e-System Church
 Administration, comptabilité, membres, cultes et projection.
EOF
chmod 755 "$ROOT/DEBIAN"
dpkg-deb --build --root-owner-group "$ROOT" \
  "dist/e-System-Church-$VERSION-linux-amd64.deb"
rm -rf "$ROOT"
tar -C app/build/linux/x64/release -czf \
  "dist/e-System-Church-$VERSION-linux-x64.tar.gz" bundle
# Désinstallation paquet conserve profil utilisateur et coffre système.
