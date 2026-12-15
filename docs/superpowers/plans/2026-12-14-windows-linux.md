# Aide 윈도우·리눅스판 — 계획

> **상태 (2026-12-15): 윈도우 끝, 리눅스 남음.** 정한 것: 윈도우 먼저 · 창은 Tauri 대신 Electron · 서명 인증서 안 삼 · 하이 에이드 포함.
> - [x] 0. 준비 — 두뇌가 맥·윈도우·리눅스 CI 에서 통과 (HISTORY #77)
> - [x] 1. 윈도우 글로 묻기 (#78)
> - [x] 2. 윈도우 화면 조작 (#79)
> - [x] 3. 윈도우 말하기 (+ 루틴·메인 창·그리기·하이 에이드, #80~82)
> - [x] 4. 윈도우 마무리 — 설정 도우미·폰 연결·설치 파일·자동 업데이트·사이트, 베타 공개 (#81, #83~85)
> - [ ] 5. 리눅스 — 시작 안 함
> - [ ] 실사용: AI 로그인된 실제 윈도우에서 끝까지 써 보기

> 2026-12-14 작성. 사용자: "이제 슬슬 리눅스랑 윈도우 버전도 만들 때가 된듯 계획만 해보자".
> 이 문서는 **방향과 순서**를 정하는 것까지다. 시작 전에 맨 아래 "정해야 할 것"부터 사용자와 정한다.

## 1. 목표

- 맥 Aide 와 **같은 쓰임새**: 키를 길게 눌러 말하기, 글로 묻기 창, 화면을 보고 대신 누르기·입력, 소리로 답하기, 폰 원격.
- 같은 원칙: API 키 없이 **구독 CLI**(Claude Code·Codex·Antigravity), 서버에 내용 안 모음, 빠를 것, 과하게 만들지 않을 것.
- 하지 않을 것(1차): 맥과 똑같은 물방울·GPU 캐릭터 그대로 옮기기, 모든 리눅스 데스크톱 지원.

## 2. 이미 다른 OS 에서 쓸 수 있는 것 (조사 결과)

| 부분 | 상태 |
|---|---|
| **AideCore** (약 4,500줄: 세션 상태 머신, 세 CLI 연결, 지시문, 호출어 판정, 루틴·예약, 그림 JSON, 폰 원격 프로토콜) | `import Foundation` 만 씀 → **Swift 로 윈도우·리눅스에서 그대로 컴파일될 가능성이 큼.** 막히는 곳: `RemoteCrypto`·`RemotePairing`(CryptoKit → `swift-crypto` 로 바꾸면 됨), `LineProcess`·백엔드의 `DispatchQueue.main`(메인 루프 개념만 맞추면 됨) |
| **AI CLI 3개** | Claude Code: 윈도우·리눅스 공식 지원. Codex CLI: 윈도우 기본 지원(샌드박스 설정 필요) + 리눅스. Antigravity CLI(`agy`): 윈도우(PowerShell 설치·winget)·리눅스 설치 스크립트 있음 |
| **Chrome 확장 + aide-chrome** | 127.0.0.1 WebSocket 이라 OS 상관없음 — 그대로 |
| **중계 서버·안드로이드 앱** | OS 상관없음 — 그대로 (맥 쪽 `RemoteBridge` 만 새로) |
| **Supertonic 내장 목소리** | ONNX Runtime 은 윈도우·리눅스용이 있음 — 엔진 코드는 C API 라 옮기기 쉬움 |
| **Sources/Aide** (약 11,700줄: 화면·키·마이크·접근성·창) | **전부 맥 전용** — OS 마다 새로 |

## 3. 구조 — 추천: "같은 두뇌 + OS 별 얇은 껍데기"

```
[aide-core (Swift, AideCore 그대로)]  ⇄ 로컬 JSON 줄 통신 ⇄  [OS 껍데기: 트레이·창·키·마이크·화면 조작]
          ⇅ CLI (claude/codex/agy)                              ⇅ aide-mac 대신 aide-win / aide-linux MCP 도구
```

- **두뇌는 하나**: AideCore 를 OS 상관없는 실행 파일 `aide-core` 로 빌드. 테스트 358개도 같이 돈다. 맥판도 나중에 같은 두뇌를 쓰게 할 수 있음(지금은 안 건드림).
- **껍데기는 OS 별**: 화면 조작·키 감시·마이크는 OS 기능을 직접 써야 빠르고, 그 OS 언어가 가장 쉽다.

다른 길과 비교:

| 길 | 좋은 점 | 나쁜 점 | 판단 |
|---|---|---|---|
| **A. Swift 두뇌 + OS 별 껍데기 (추천)** | AideCore·테스트 재사용, 맥과 동작이 같음, 가벼움 | 껍데기를 OS 마다 만들어야 함, 윈도우 Swift 빌드 환경 준비 | ✅ |
| B. 전부 Rust(Tauri)로 다시 | 한 코드로 윈도우·리눅스, UI 는 웹(사이트 디자인 재사용) | AideCore 4,500줄을 다시 짜고 테스트도 다시, 맥과 갈라짐 | 두뇌가 커지면 후회 |
| C. Electron | 만들기 제일 쉬움 | 무겁고 느림 — 사용자가 가장 싫어하는 것 | ❌ |

껍데기 UI: 윈도우는 **WinUI 3(C#)** 또는 Tauri 웹뷰, 리눅스는 **Tauri 웹뷰**(GTK 직접보다 빠르게 예쁘게). 둘 다 Tauri 로 맞추면 창·트레이 코드는 한 벌이고, OS 별로 다른 건 키·화면 조작 모듈뿐 → **껍데기도 Tauri(Rust) 하나 + OS 별 조작 모듈**이 현실적.

## 4. OS 별로 바꿔 끼울 것

| 기능 | 맥 (지금) | 윈도우 | 리눅스 |
|---|---|---|---|
| 키 길게 누르기·조합 | NSEvent 전역 감시 | 저수준 키보드 훅 `WH_KEYBOARD_LL` (키 막기도 가능) | X11: XRecord / **Wayland: 전역 키 감시가 없음** → GlobalShortcuts 포털(조합만, "길게 누르기" 어려움) 또는 evdev(입력 그룹 권한) |
| 앱 읽기·누르기 | AX 접근성 | **UI Automation(UIA)** — AX 와 거의 같은 구조, `aide-mac` 14개 도구를 그대로 옮기기 좋음 | **AT-SPI2** (GTK·Qt·Chrome 대부분), 누르기는 AT-SPI 동작 |
| 마우스·키 흉내 | CGEvent | `SendInput` | X11: XTest / Wayland: RemoteDesktop 포털 + libei (사용자 허락 창, 화면 공유 표시가 뜸) |
| 화면 사진 | ScreenCaptureKit | Windows.Graphics.Capture | Wayland: ScreenCast 포털 + PipeWire / X11: XGetImage |
| 받아쓰기 | Apple 온디바이스 | 후보: Windows 음성 인식(한국어 품질 확인 필요) 또는 **whisper.cpp 로컬** | **whisper.cpp 로컬** (OS 에 쓸 만한 게 없음) |
| 호출어 "하이 에이드" | Apple 인식 + VAD | whisper 로 하면 상시 대기 CPU 가 큼 → 1차는 **빼거나** 작은 키워드 모델 | 같음 |
| 목소리 | 맥 목소리·Supertonic·Gemini·OpenAI | SAPI/WinRT 목소리 + Supertonic + Gemini·OpenAI | Supertonic + Gemini·OpenAI (espeak 은 품질 낮음) |
| 비밀 저장 | 키체인(`security`) | Windows Credential Manager | libsecret (Secret Service) |
| 트레이·창 | 메뉴바 + SwiftUI | 알림 영역 + 창 | 트레이(데스크톱마다 다름) + 창 |
| 배포·업데이트 | DMG + 자체 서명 + GitHub Release | MSI/MSIX 또는 설치 exe, **코드 서명 없으면 SmartScreen 경고** | AppImage(+ .deb), 자체 업데이트 |
| 깨어 있기(폰 원격) | caffeinate/pmset | `SetThreadExecutionState` | systemd-inhibit |

## 5. 순서 (단계마다 쓸 수 있는 것이 나오게)

0. **준비 (1주)** — AideCore 를 리눅스에서 `swift build && swift test` (도커 swift 이미지로 이 맥에서 바로 확인 가능), CryptoKit → swift-crypto, 메인 루프 정리. 윈도우 Swift 빌드는 GitHub Actions `windows-latest` 로 확인. → **두뇌가 세 OS 에서 테스트 통과**.
1. **윈도우 글로 묻기판** — 트레이 + 조합키로 대화 창, CLI 연결, 답 스트리밍, 대화 기록. 화면 조작 없음. → 처음 써 볼 수 있는 윈도우 Aide.
2. **윈도우 화면 조작** — `aide-win` MCP 도구(UIA 읽기·누르기·값 넣기·메뉴, SendInput 폴백, 화면 사진), 질문 때 앞 창 프리-스냅샷. aide-chrome 연결.
3. **윈도우 말하기** — 키 길게 누르기 + 받아쓰기(윈도우 인식 vs whisper 비교 후 고름) + 목소리 읽기 + 짧은 대답.
4. **윈도우 마무리** — 설정 창·설정 도우미, 폰 원격(RemoteBridge 옮기기), 설치 파일·자동 업데이트, 사이트 다운로드 버튼.
5. **리눅스 (X11 먼저, 그다음 Wayland GNOME·KDE)** — 1~4 를 같은 순서로. Wayland 는 키 길게 누르기·키 흉내가 막혀 있어 "조합키 + 포털 허락" 쪽으로 기능을 줄여서 낸다.

## 6. 위험한 것

- **Wayland**: 전역 키 감시·입력 흉내·화면 찍기가 모두 포털·사용자 허락을 거쳐야 하고 데스크톱마다 다르다 → 리눅스는 "됨/일부/안 됨" 표를 사이트에 솔직하게.
- **한국어 받아쓰기 품질·속도**: 맥만큼 빠른 온디바이스 인식이 없다. whisper 작은 모델은 빠르지만 한국어가 약하고, 큰 모델은 느리다 → 3단계 시작 전에 실측.
- **윈도우 코드 서명**: 서명 없으면 SmartScreen "알 수 없는 게시자" 경고 + 자동 업데이트 검증 기준이 없다. 맥 "Aide Self Sign" 같은 방식은 윈도우에선 신뢰가 안 됨 → 인증서(유료) 여부를 정해야 함.
- **윈도우 Swift**: 공식 지원되지만 도구·라이브러리가 맥보다 적음. 막히면 두뇌를 Rust 로 옮기는 B 안으로 갈 수 있게, 두뇌↔껍데기 사이를 JSON 줄 통신으로 묶어 둔다(어느 쪽이든 바꿔 끼울 수 있게).
- **테스트 장비**: 윈도우 PC·리눅스 기기가 없으면 실사용 확인을 못 한다 — VM(UTM) 으로는 키 감시·마이크·화면 조작 확인이 제한적.

## 7. 정해야 할 것 (사용자)

1. **윈도우 먼저?** (추천: 사용자 수가 많고 UIA 가 맥 AX 와 비슷해서 빠름)
2. **실제로 시험할 윈도우 PC / 리눅스 기기가 있는지** — 없으면 VM 으로 하되 확인 못 하는 부분이 생김.
3. **리눅스 범위**: Ubuntu(GNOME, Wayland) 하나만? X11 까지?
4. **윈도우 코드 서명 인증서 살지** (연 수십만 원) — 안 사면 처음 실행 때 경고를 사이트에서 안내.
5. **1차에 "하이 에이드" 호출어 빼도 되는지** (상시 대기 비용이 큼).
