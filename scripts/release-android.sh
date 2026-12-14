#!/bin/bash
# 폰 앱(APK) 만들기: 서명된 release APK → dist/Aide-android-<버전>.apk
#   --upload  지금 GitHub 최신 Release 에 APK 를 붙인다 (사용자가 시킬 때만)
# 서명 키: ~/.aide-android/keystore.properties (+ aide.jks). 없으면 처음 한 번 만든다.
# ⚠ 이 키를 잃으면 이미 설치한 폰은 업데이트를 못 받는다 → 백업해 둘 것.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$(pwd)
KDIR="$HOME/.aide-android"
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export ANDROID_HOME="$SDK"   # local.properties 가 없는 작업 폴더에서도 빌드되게
# 푸시 알림 설정(git 에 안 넣음). 없으면 알림 없는 APK 가 나오니 멈춘다.
if [ ! -f android/app/google-services.json ]; then
  echo "android/app/google-services.json 이 없어요 (Firebase 콘솔에서 받기, git 에 안 넣음). 없으면 푸시 알림이 안 되는 APK 가 나와서 멈춰요."; exit 1
fi

if [ ! -f "$KDIR/keystore.properties" ]; then
  echo "서명 키가 없어서 새로 만들어요: $KDIR/aide.jks"
  mkdir -p "$KDIR"; chmod 700 "$KDIR"
  PW=$(openssl rand -base64 24 | tr -d '/+=')
  "$JAVA_HOME/bin/keytool" -genkeypair -v -keystore "$KDIR/aide.jks" -alias aide -keyalg RSA -keysize 3072 -validity 10000 \
    -storepass "$PW" -keypass "$PW" -dname "CN=Aide" >/dev/null 2>&1
  printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=aide\nkeyPassword=%s\n' "$KDIR/aide.jks" "$PW" "$PW" > "$KDIR/keystore.properties"
  chmod 600 "$KDIR/keystore.properties" "$KDIR/aide.jks"
  echo "  ⚠ $KDIR 폴더를 안전한 곳에 백업하세요 (잃으면 업데이트 불가)"
fi

cd android
./gradlew -q :app:assembleRelease
VER=$(grep -o 'versionName = "[^"]*"' app/build.gradle.kts | cut -d'"' -f2)
APK=app/build/outputs/apk/release/app-release.apk
BT=$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)
"$BT/apksigner" verify --print-certs "$APK" | head -2
mkdir -p "$ROOT/dist"
OUT="$ROOT/dist/Aide-android-$VER.apk"
cp "$APK" "$OUT"
echo "완료: $OUT ($(du -h "$OUT" | cut -f1))"

if [ "${1:-}" = "--upload" ]; then
  TAG=$(gh release view --repo whrjsgnl03/Aide --json tagName -q .tagName)
  gh release upload "$TAG" "$OUT" --repo whrjsgnl03/Aide --clobber
  echo "올림: $TAG 에 $(basename "$OUT")"
fi
