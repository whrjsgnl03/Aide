#!/bin/bash
# Aide.app 을 만들고 ~/Applications 에 설치한다.
#   --dev : 테스트용 "Aide Dev.app" 을 build.noindex/ 에만 만든다 (설치 안 함, 설정도 따로)
# 주의: 서명 인증서가 없어 ad-hoc 서명을 쓴다. 다시 빌드할 때마다 서명이 바뀌어
#       손쉬운 사용/마이크 권한을 다시 켜야 할 수 있다.
set -euo pipefail
cd "$(dirname "$0")/.."

DEV=0
[ "${1:-}" = "--dev" ] && DEV=1
NAME=Aide; BUNDLE_ID=com.chogunhwy.Aide
if [ $DEV = 1 ]; then NAME="Aide Dev"; BUNDLE_ID=com.chogunhwy.Aide.dev; fi

swift build -c release

LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
APP="build.noindex/$NAME.app"
mkdir -p build.noindex
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Aide "$APP/Contents/MacOS/Aide"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>Aide</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSMicrophoneUsageDescription</key><string>말로 질문하려면 마이크가 필요해요.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>말한 내용을 글로 바꾸려면 음성 인식이 필요해요.</string>
</dict>
</plist>
PLIST

codesign --force --deep -s - "$APP"

if [ $DEV = 1 ]; then
  echo "테스트용 빌드 완료: $APP"
  exit 0
fi

mkdir -p ~/Applications
rm -rf ~/Applications/Aide.app
cp -R "$APP" ~/Applications/
"$LSREGISTER" -u "$APP" 2>/dev/null || true
rm -rf "$APP"
echo "설치 완료: ~/Applications/Aide.app"
