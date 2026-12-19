#!/bin/sh
set -eu
VERSION="${1:-0.7.0}"
APP="app/build/macos/Build/Products/Release/esystem_church.app"
mkdir -p dist staging-dmg
rm -rf staging-dmg/*
cp -R "$APP" "staging-dmg/e-System Church.app"
ln -s /Applications staging-dmg/Applications
hdiutil create -volname "e-System Church" -srcfolder staging-dmg -ov -format UDZO \
  "dist/e-System-Church-$VERSION-macos.dmg"
