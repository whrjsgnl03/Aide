#!/bin/bash
# 다른 맥에 줄 수 있는 dist/Aide.dmg 를 만든다. 설치된 ~/Applications/Aide.app 은 건드리지 않는다.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh --no-install
APP="build.noindex/Aide.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"   # 끌어다 놓아 설치

mkdir -p dist
OUT="dist/Aide-$VERSION.dmg"
rm -f "$OUT"
hdiutil create -volname "Aide" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$OUT" >/dev/null
rm -rf "$APP"
echo "DMG 완료: $OUT ($(du -h "$OUT" | cut -f1))"
