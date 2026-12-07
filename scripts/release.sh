#!/bin/bash
# 새 버전 올리기: VERSION 의 번호로 DMG 를 만들어 GitHub Release(vX.Y.Z)에 올린다.
#   scripts/release.sh "이번에 바뀐 점 한 줄"     (VERSION 은 먼저 올려 두고 커밋할 것)
# 이미 설치한 사람들의 Aide 가 이 Release 를 보고 알림·자동 업데이트를 한다.
# ⚠ 반드시 "Aide Self Sign" 인증서로 서명돼야 한다 — 자동 업데이트는 같은 인증서로 서명된 앱만 설치한다.
set -euo pipefail
cd "$(dirname "$0")/.."
VER=$(tr -d ' \n' < VERSION); TAG="v$VER"
NOTES="${1:-}"
[ -n "$NOTES" ] || { echo "바뀐 점을 한 줄 적어 주세요: scripts/release.sh \"설정 도우미 추가\""; exit 2; }
security find-identity -p codesigning 2>/dev/null | grep -q '"Aide Self Sign"' \
  || { echo "Aide Self Sign 인증서가 없어요 — 이대로 올리면 자동 업데이트가 설치를 거부합니다."; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "커밋 안 한 변경이 있어요. 먼저 커밋하세요."; exit 1; }
git fetch -q --tags origin
if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then echo "$TAG 은 이미 있어요. VERSION 을 올려 주세요."; exit 1; fi

scripts/make-dmg.sh
# make-dmg 는 끝나면 build.noindex/Aide.app 을 지운다 → DMG 를 몰래(Finder 없이) 붙여서 안의 앱으로 확인
MNT=$(hdiutil attach -nobrowse -readonly -noverify -mountrandom /tmp dist/Aide.dmg | awk -F'\t' '/\/tmp\// {print $NF}' | tail -1)
trap 'hdiutil detach -quiet "$MNT" 2>/dev/null || true' EXIT
V=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$MNT/Aide.app/Contents/Info.plist")
[ "$V" = "$VER" ] || { echo "앱 버전($V)이 VERSION($VER)과 달라요"; exit 1; }
codesign --verify --deep --strict "$MNT/Aide.app"
hdiutil detach -quiet "$MNT"; trap - EXIT

git push -q origin HEAD
printf '%s\n\n---\n설치: Aide.dmg 를 받아 열고 Aide 를 Applications 로 끌어다 놓으세요. 이미 쓰고 있다면 자동으로 업데이트돼요.\nInstall: open Aide.dmg and drag Aide to Applications. Existing users are updated automatically.\n' "$NOTES" > build.noindex/release-notes.md
gh release create "$TAG" dist/Aide.dmg --title "Aide $VER" --notes-file build.noindex/release-notes.md --target "$(git rev-parse HEAD)"
echo "올림: $TAG"
