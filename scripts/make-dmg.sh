#!/bin/bash
# 다른 맥에 줄 수 있는 dist/Aide.dmg 를 만든다 (배경·화살표가 있는 설치 창).
# 설치된 ~/Applications/Aide.app 은 건드리지 않는다. Finder 창도 띄우지 않는다(dmgbuild 가 창 배치를 파일로 씀).
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh --no-install
APP="build.noindex/Aide.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")

# dmgbuild 는 build.noindex 안의 전용 파이썬 환경에 한 번만 설치한다
VENV=build.noindex/.dmgvenv
if [ ! -x "$VENV/bin/dmgbuild" ]; then
  python3 -m venv "$VENV"
  "$VENV/bin/pip" install -q dmgbuild pillow
fi

# 배경: 1x/2x 를 그려 레티나용 tiff 하나로 합친다
BG=build.noindex/dmg-bg; mkdir -p "$BG"
"$VENV/bin/python" scripts/dmg/background.py "$BG" >/dev/null
tiffutil -cathidpicheck "$BG/background.png" "$BG/background@2x.png" -out "$BG/background.tiff" 2>/dev/null

mkdir -p dist
OUT="dist/Aide.dmg"
rm -f "$OUT"
"$VENV/bin/dmgbuild" -s scripts/dmg/settings.py -D app="$APP" -D bg="$BG/background.tiff" -D icon=Resources/AppIcon.icns "Aide" "$OUT" >/dev/null
# .dmg 파일 자체에도 Aide 아이콘 (Finder·바탕화면에서 보이는 모양)
osascript -l JavaScript -e 'ObjC.import("AppKit"); const a=$.NSProcessInfo.processInfo.arguments; const n=a.count; $.NSWorkspace.sharedWorkspace.setIconForFileOptions($.NSImage.alloc.initWithContentsOfFile(a.objectAtIndex(n-2)), a.objectAtIndex(n-1), 0)' Resources/AppIcon.icns "$PWD/$OUT" >/dev/null
rm -rf "$APP"
echo "DMG 완료: $OUT ($(du -h "$OUT" | cut -f1))"
