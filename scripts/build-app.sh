#!/bin/bash
# Aide.app 을 만들고 ~/Applications 에 설치한다.
#   --no-install : 정식 Aide.app 을 build.noindex/ 에만 만든다 (DMG 만들기용)
#   --dev : 테스트용 "Aide Dev.app" 을 build.noindex/ 에만 만든다 (설치 안 함, 설정도 따로)
# 서명: 키체인의 "Aide Self Sign" 인증서가 있으면 그걸로 서명한다 → 다시 빌드해도 권한 유지.
#       없으면 ad-hoc 서명 (빌드마다 손쉬운 사용/마이크 권한을 다시 켜야 함).
set -euo pipefail
cd "$(dirname "$0")/.."

DEV=0; NOINSTALL=0
[ "${1:-}" = "--dev" ] && DEV=1
[ "${1:-}" = "--no-install" ] && NOINSTALL=1   # 정식 앱을 build.noindex/Aide.app 에만 만든다 (DMG 용)
NAME=Aide; BUNDLE_ID=com.chogunhwy.Aide
if [ $DEV = 1 ]; then NAME="Aide Dev"; BUNDLE_ID=com.chogunhwy.Aide.dev; fi

scripts/fetch-supertonic.sh   # 내장 로컬 음성 (이미 받았으면 건너뜀)
swift build -c release

VERSION=$(tr -d ' \n' < VERSION)            # 사용자에게 보이는 버전 (업데이트 비교에 쓰임)
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
APP="build.noindex/$NAME.app"
mkdir -p build.noindex
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Aide "$APP/Contents/MacOS/Aide"
# 내장 로컬 음성: ONNX Runtime 엔진 + Supertonic 3 모델 (+ 라이선스)
mkdir -p "$APP/Contents/Frameworks"
cp build.noindex/vendor/libonnxruntime.dylib "$APP/Contents/Frameworks/"
cp -R build.noindex/vendor/Supertonic "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/Licenses"
cp build.noindex/vendor/licenses/* "$APP/Contents/Resources/Licenses/"
cp build.noindex/vendor/Supertonic/LICENSE "$APP/Contents/Resources/Licenses/Supertonic3-model-OpenRAIL-M.txt"
cp Resources/AppIcon.icns Resources/MenuIcon.png Resources/MenuIcon@2x.png "$APP/Contents/Resources/"   # 앱·메뉴바 아이콘
cp -R Resources/ChromeExtension "$APP/Contents/Resources/"   # Chrome 확장 (메뉴에서 설치)
sips -s format png -z 128 128 Resources/AppIcon.icns --out "$APP/Contents/Resources/ChromeExtension/icon128.png" >/dev/null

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
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSMicrophoneUsageDescription</key><string>말로 질문하려면 마이크가 필요해요.</string>
  <key>NSAppleEventsUsageDescription</key><string>Finder 에서 고른 파일을 AI 에게 알려 주려면 Finder 의 선택 항목을 읽어야 해요.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>말한 내용을 글로 바꾸려면 음성 인식이 필요해요.</string>
</dict>
</plist>
PLIST

IDENTITY=$(security find-identity -p codesigning 2>/dev/null | awk '/"Aide Self Sign"/ {print $2; exit}')
if [ -n "$IDENTITY" ]; then
  codesign --force --deep -s "$IDENTITY" "$APP"
else
  echo "경고: Aide Self Sign 인증서가 없어 ad-hoc 서명합니다 (권한을 다시 줘야 할 수 있음)"
  codesign --force --deep -s - "$APP"
fi

if [ $DEV = 1 ]; then
  echo "테스트용 빌드 완료: $APP"
  exit 0
fi

if [ $NOINSTALL = 1 ]; then
  echo "빌드 완료(설치 안 함): $APP"
  exit 0
fi

mkdir -p ~/Applications
rm -rf ~/Applications/Aide.app
cp -R "$APP" ~/Applications/
"$LSREGISTER" -u "$APP" 2>/dev/null || true
rm -rf "$APP"
echo "설치 완료: ~/Applications/Aide.app"
