# Aide — 다른 AI 에이전트를 위한 인계 문서

> 이 문서는 Claude·Codex·Gemini(AGY) 등 **어떤 AI가 이어받아도** 바로 작업할 수 있도록 쓴 것이다.
> 작업을 시작하기 전에 **끝까지 읽어라.** 특히 「절대 하지 말 것」과 「사용자와 일하는 법」은 반드시 지켜라.
> 이 문서는 2026-12-06에 처음 썼고 계속 고친다(마지막 대조: 2026-12-11, v1.3.2). 코드와 다르면 **코드가 맞다** — 확인하고, 이 문서도 고쳐 둬라.

---

## 1. Aide가 뭔가

Aide는 사용자가 직접 만든 **macOS 메뉴바 음성 비서**다. "자비스" 같은 걸 원해서 시작했다.

- **⌥ Option을 0.4초 길게 누른 채 말하고 떼거나, "하이 에이드"라고 부르면**, AI가 듣고 답한다(소리로도 읽어 준다).
- **⌥ 를 짧게 눌렀다 떼면** 손을 떼고 계속 듣고, 다시 누르면 보낸다(Esc 취소, 맥만, 설정 `tapToTalk`).
- **⌥⌘(Option+Command)를 누르면** 텍스트 채팅 창이 열린다. 한 번 더 누르면 닫힌다.
- AI는 사용자의 **구독형 CLI**를 쓴다 (API 키 과금 없이):
  - **Claude Code** (`claude`) / **OpenAI Codex** (`codex`) / **Google Antigravity** (`agy`)
- AI는 **내장 `aide-mac` (macOS 접근성 우선 화면 읽기·조작)**과 **Aide Chrome 확장**(브라우저 직접 조작)을 써서
  화면을 설명하고, 앱과 웹을 대신 조작한다.
- 음성 모드에서는 화면 아래 가운데에 **현재 AI의 진짜 로고가 든 물방울**이 떠서,
  실제 물리(Rayleigh·Lamb 공식)대로 출렁인다. 누르면 채팅 창이 열린다.

용도: 공부할 때, 반복 작업이 귀찮을 때 **말로 시키기**.

---

## 2. 사용자와 일하는 법 (가장 중요)

- **한국어로, 짧고 쉽게** 말한다. 전문용어는 풀어서.
- **묻지 말고 해라.** 사용자는 "ㄱㄱ", "1" 처럼 짧게 승인한다. 합리적인 기본값이 있으면 그걸로 하고 무엇을 했는지 말하라.
  되돌릴 수 없는 일(삭제, 남의 설정 대규모 변경, 결제, 외부 전송)만 먼저 확인한다.
- **과하게 만들지 마라.** 통제 레이어·설정 옵션·안전장치를 덕지덕지 붙이는 걸 싫어한다. 개인 도구는 단순하게.
- **"AI 티 나는" 디자인을 싫어한다.** 아이콘 카드 나열, 네온 남색 템플릿, 가짜 로고 금지. 진짜 로고·주제에서 나온 컨셉을 쓴다.
- **느린 걸 매우 싫어한다.** 반응 속도는 항상 중요한 기준이다.
- **결과를 솔직하게 보고하라.** 확인한 것 / 확인 못 한 것을 구분해서 말한다. 안 해 보고 "됩니다"라고 하지 마라.
- 사용자가 화를 낼 때는 대개 (a) 시키지 않은 걸 했거나, (b) 고쳤다고 했는데 옛 빌드가 돌고 있었거나, (c) AI가 쓸데없이 되묻거나 거절했을 때다.
- 모르는 건 "모른다"로 끝내지 말고 **먼저 찾아봐라**(웹 검색 등).
- 학교 과제는 대신 해 주지 말고 스스로 하게 코칭한다 (Aide와 직접 관련은 없지만 사용자의 원칙).

---

## 3. 절대 하지 말 것 / 꼭 지킬 것

1. **TermHub 앱을 절대 종료하지 마라.** 사용자는 TermHub(자작 터미널 앱) 안에서 일하고, AI 에이전트도 그 안에서 돈다. 끄면 작업이 날아간다.
2. **설치된 Aide(`~/Applications/Aide.app`)로 실험하지 마라.** 실험은 **개발용 빌드 "Aide Dev"**로 한다 (§7).
3. **사용자의 키보드 포커스를 뺏지 마라.** 테스트 중 창이 포커스를 가져가 사용자가 치던 글자가 엉뚱한 데 들어간 사고가 있었다.
   Aide 창은 non-activating 패널이다. 테스트에서 `activate`, foreground 조작, 앱을 앞으로 가져오는 동작을 피하라.
4. **지우기 전에 검증하고 백업하라.** "찌꺼기"라고 판단해도 경로별·번들 ID별로 확인하고, 지우기 전에 백업한다.
   (예전에 `ls -d A B` 결과를 잘못 읽어 Riot 게임 에이전트를 지웠다가 복구한 적이 있다.)
5. **사용자 설정 파일을 고치기 전에 백업하라.** `~/.claude.json`, `~/.codex/config.toml`, `~/.gemini/config/mcp_config.json` 등.
   백업은 `~/Developer/Aide/.config-backup-*/`에 두면 git에서 무시된다.
6. **비밀 정보를 커밋하거나 외부로 보내지 마라.** API 키, 토큰, `~/.claude.json` 백업, `chrome-token` 파일.
7. 사용자가 로그인된 Chrome 프로필을 **cua의 `--grant existing-profile`로 붙이는 방식은 쓰지 않기로 했다** (§9 참고). 되돌려 놓은 상태다.
8. 설치 후에는 **실행 중인 Aide를 직접 재시작**하라. 안 하면 사용자는 옛 빌드를 쓰게 된다 (§7).
9. **작업을 마칠 때마다 반드시 `AGENTS.md`를 업데이트하라.** 무엇을 왜 바꿨는지, 수정한 파일·동작 변화·검증 결과·새 교훈을 빠짐없이 기록한다(`CLAUDE.md`·`GEMINI.md`가 이 문서를 가리키므로 여기만 최신으로 유지하면 Claude·Codex·Gemini 모두 공유한다).
10. **앱을 바꾸는 작업을 마칠 때마다 DMG 를 새로 만들고(`scripts/make-dmg.sh` → `dist/Aide.dmg`) GitHub 에 커밋·푸시하라** (사용자 요청 2026-12-07: "DMG도 업데이트를 하고, git허브에도 커밋을 해라"). DMG 는 380MB 라 git 에 넣지 않는다(`dist/` 무시). **GitHub Release(`scripts/release.sh`)는 사용자가 따로 시킬 때만** 올린다.

---

## 4. 기술 스택

- Swift 6.x, **SwiftPM** (Xcode 프로젝트 없음). macOS 14+ 대상, 실제 사용 환경은 macOS 27(Darwin 27).
- AppKit + SwiftUI. `LSUIElement` 메뉴바 앱 (Dock 아이콘 없음).
- 음성 인식: `SFSpeechRecognizer` ko-KR, 기기 내 인식. 오디오: `AVAudioEngine`(듣는 동안만 생성, 끝나면 버림).
- 음성 출력(TTS): 맥 기본 목소리 / OpenAI TTS / **Gemini TTS(스트리밍)** / 로컬 Supertonic.
- 테스트: **swift-testing** (`import Testing`, `@Test`, `#expect`). 현재 **422개 테스트, 95개 스위트** (맥·윈도우·리눅스 CI).
- 서명: 로그인 키체인의 자체 서명 인증서 **"Aide Self Sign"** → 다시 빌드해도 macOS 권한(손쉬운 사용·마이크 등)이 유지된다.

---

## 5. 폴더 구조

```
~/Developer/Aide
├── Package.swift                 타깃: AideCore(로직, 테스트 대상) / COnnxRuntime(ONNX Runtime C 헤더만) / Aide(앱) / AideCoreTests
├── AGENTS.md                     ← 이 문서 (CLAUDE.md, GEMINI.md 는 여기를 가리킨다)
├── scripts/build-app.sh          빌드·서명·설치 (--dev 면 개발용)
├── scripts/fetch-supertonic.sh   내장 음성 재료 받기 → build.noindex/vendor (git 에 안 넣음, 빌드 때 자동)
├── Resources/
│   ├── AppIcon.icns, MenuIcon*.png
│   ├── ChromeExtension/          Chrome 확장 원본 (manifest.json, background.js)
│   └── logo/                     로고 컨셉·원본
├── Sources/AideCore/             UI 없는 로직 (전부 테스트 가능하게)
├── Sources/Aide/                 앱 (AppKit/SwiftUI, 오디오, 화면)
├── android/                      안드로이드 폰 앱 (§8.14, Kotlin·Compose, Gradle)
├── relay/                        폰↔맥 중계 서버 (§8.14, Cloudflare Workers + Durable Objects, TypeScript)
├── Sources/aide-core/            윈도우·리눅스판 두뇌 실행 파일 (§8.15)
└── desktop/                      윈도우·리눅스판 창 (§8.15, Electron)
```

### AideCore (로직)
| 파일 | 역할 |
|---|---|
| `Agent.swift` | `AgentBackend` 프로토콜, 이벤트(`session`, `messageStarted`, `textDelta`, `toolUse`, `turnFinished`, `error`, `exited`). `send(_:image:)` |
| `SessionController.swift` | 한 대화의 상태 머신(`phase`: hidden/listening/thinking/looking/working/answered/error…). 백엔드 생성, 답 스트리밍, TTS 문장 분할, 텍스트 모드 |
| `PromptBuilder.swift` | **AI 시스템 프롬프트**(도구 선택 규칙, 묻지 말고 하기, `aide-mac` 접근성 우선·배치 규칙, 그리기 기능 안내). raw string 으로 되어 있다(따옴표 깨짐 방지) |
| `Backends/ClaudeBackend.swift` | `claude -p --input-format stream-json --output-format stream-json --verbose --include-partial-messages --mcp-config … --resume` (`aide-mac`·`aide-chrome` 연결, 전역 `cua` 억제) |
| `Backends/CodexBackend.swift` | `codex app-server` JSON-RPC (`initialize` → `thread/start`/`thread/resume` → `turn/start`, 이미지는 `localImage`, 중단은 `turn/interrupt`). MCP 는 `-c mcp_servers.…` 로 넘김 |
| `Backends/AgyBackend.swift` | `agy --print= --input-format stream-json`, 메시지 `{"event":"user","message":{"content":…}}`, `--conversation` 으로 이어가기. **MCP를 실행 인자로 못 넘겨 전역 설정(`AgyMCPConfig`)을 쓴다** |
| `Backends/BackendFactory.swift` | 설정을 읽어 백엔드 생성 (`cua-driver` 불필요) |
| `AXTree.swift`, `MacMCP.swift` | **내장 접근성 화면 제어 순수 로직** (§8.2): 초압축 AX 트리 포맷터, `aide-mac` 14개 도구 JSON-RPC·`mac_batch`·`MacSnapshotIndex`·`AgyMCPConfigMerger` |
| `Settings.swift` | `Provider`(claude/codex/agy), 모델·effort 목록(AGY 기본 `gemini-helium`, Codex 는 `CodexCatalog.swift` 가 CLI 캐시에서), `AideSettings`(UserDefaults) |
| `ConversationStore.swift` | 대화방 목록 JSON 저장 |
| `ChromeBridge.swift` | Chrome 확장 연결 정보(포트·토큰·빌드 지문) + **MCP 표준입출력 규칙 처리**(`ChromeMCP.handle`)와 도구 정의 |
| `DropletPhysics.swift` | 물방울 테두리 진동 물리 (§8.5) |
| `Draw.swift` | AI 답 안의 `<draw>{JSON}</draw>` 추출(스트리밍) → 화면 위/칠판에 그리기, `flow`/`seq` 자동 배치, `find` 도형(`AnchoredShape`) |
| `TextMatch.swift` | `find` 글자 매칭(기호 무시, 4자 이상은 다섯 자에 하나 틀려도 OK) (§8.4) |
| `Ack.swift` | "네, 볼게요" 같은 즉시 짧은 대답 문구·타이밍 |
| `GeminiTTS.swift`, `LocalTTS.swift`, `RemoteVoice.swift`, `VoicePicker.swift`, `VoiceKeys.swift` | 목소리 관련 |
| `Hotkeys.swift` | **사용자가 고르는 단축키** (2026-12-14~): `ModifierState`(NSEvent 원래 값 → 눌린 수정키·왼/오른쪽), `HoldKey`(말하기 키 하나, `.right` 면 오른쪽만), `ComboKeys`(글로 묻기, 둘 이상), `HotkeyRecorder`(설정에서 눌러서 정하기), `AideSettings.holdKey/comboKeys`(기본 ⌥ / ⌥⌘). 수정키만 — 일반 글자 키는 전역 감시가 못 막아서 앞 앱에 같이 들어감 |
| `OptionHoldDetector.swift`, `ComboTapDetector.swift`, `WakeWord.swift` | ⌥ 길게 누르기 / ⌥⌘ 감지 / "하이 에이드" 호출어·VAD·질문 수집 상태 머신 (순수 로직, 테스트 있음) |
| `Environment.swift` | **CLI 실행 환경 정리**: `ANTHROPIC_*`, `OPENAI_*`, `GEMINI_*`, `MONOROUTER_*`, `LITELLM_*`, `CLAUDE_CODE_*`, `CMUX_*` 제거 → CLI가 API 키가 아니라 **구독**으로 돈다 |
| `Routines.swift`, `Schedules.swift`, `ActionLog.swift`, `AideTools.swift` | 루틴·예약·최근 한 일 (§8.12). `AideFiles` = 작은 JSON 저장. `AideTools` = AI 가 쓰는 `aide_routine`/`aide_schedule` MCP 도구 |
| `ToolKind.swift` | 도구 이름 → "보는 중(look)" / "조작 중(act)" 분류 (상태 표시용) |
| `LineProcess.swift`, `TurnTracker.swift`, `SpokenText.swift`, `NewConversationCommand.swift` | 보조 |

### ObjCCatch (Objective-C)
- `AideTryObjC { … }` — Swift 로 못 잡는 ObjC 예외(`installTap` 등)를 잡아 문자열로 돌려줌 (§11).

### Aide (앱)
| 파일 | 역할 |
|---|---|
| `main.swift` | 진입점. **`--chrome-mcp` / `--mac-mcp` 인자면 UI 없이 MCP 도우미로 동작**하고 끝난다 |
| `AppDelegate.swift` | 전체 연결: 단축키, 대상 창 찾기(`FrontTarget`), 질문 시 접근성 프리-스냅샷, 대화방 전환, 개발용 환경변수 훅(§7.4) |
| `BubblePanel.swift` | 화면 아래 가운데 non-activating 패널 (끌어서 이동, 음성 모드에선 창 그림자 끔) |
| `ChatView.swift` | 채팅 창(접힌/펼친 두 모드, 대화 목록), `BubbleView`(텍스트면 ChatView, 아니면 VoiceView) |
| `Orb.swift` | `OrbModel`(마이크 크기·말소리 크기·마우스 위치·끌기 속도), `OrbView`(큰 화면은 `AideCompanion`, 작은 방 목록은 AI 모델 아이콘), `VoiceView` |
| `AideCompanion.swift` | **친근한 GPU Aide 컴패니언**: 물방울·모델 로고 대신 Aide 고유 다크 글래스 + 청록·보라·분홍 회전 테두리 + 눈 표정(깜박임·마우스 시선·호버 미소 `^ ^`) + 5막대 음성 파형을 순수 CoreAnimation(`CALayer`)으로 60~120fps · ~2% CPU 렌더 |
| `LiquidOrb.swift` | 창 가림 관찰(`WindowVisibilityObserver`) 및 기존 물방울 유틸리티 |
| `LogoGlyph.swift` | 설치된 Claude.app / Gemini.app / ChatGPT.app 아이콘에서 **진짜 로고만 오려 냄** |
| `ChromeHub.swift` | 로컬 **WebSocket 허브**(Chrome 확장 + `aide-mac` 로컬 라우트), 영속 `MacMCPRunner`, 확장 설치기, `AgyMCPConfig` 전역 설정 등록 |
| `MacAutomationEngine.swift`, `NativeScreenCapture.swift`, `AgentCursor.swift` | **내장 macOS 접근성·화면 제어 엔진 & 에이전트 커서** (§8.2): 배치 AX IPC, `_AXUIElementGetWindow`, Electron AX 활성화, 14개 `mac_*` 도구, `ScreenCaptureKit` 선택적 캡처, 물방울 색 GPU 에이전트 커서+파동 오버레이 |
| `SystemSpeaker.swift`, `GeminiStreamPlayer.swift`, `SupertonicService.swift` | 음성 출력, 말소리 크기 측정 |
| `SpeechInput.swift`, `WakeWordListener.swift`, `AudioDevicePicker.swift` | 마이크 받아쓰기(⌥ 길게) / "하이 에이드" 상시 대기(VAD + 블루투스 음질 보호용 내장 마이크 선택) |
| `MenuBarController.swift` | 메뉴: AI 선택·모델·effort, 도구 모드, 목소리, 음성 API 키, AI 연결 테스트, Chrome 확장, 권한 |
| `Keychain.swift` | 키 저장/읽기 — **`/usr/bin/security` CLI로만** (§9) |
| `Connections.swift` | CLI 연결 테스트 |
| `MainWindow.swift` | **메인 창** (§8.13): 대화 / 루틴·예약 / 한 일 / 설정, `--render-main` 스냅숏 |
| `Remote/RemoteBridge.swift`, `Remote/AwakeKeeper.swift`, `Remote/RemoteSettingsView.swift` | **폰 원격** (§8.14): 중계 서버 연결·폰 질문 받기·화면/파일 보내기, 밖에서 쓰기(잠들지 않게)·뚜껑 닫아도 깨어 있기, 설정 › 폰 연결 (QR) |
| `TextAnchor.swift` | 그림 `find`: `NativeScreenCapture` 로 주 화면을 찍어 Vision 글자 인식 → 글자 상자 (§8.4) |
| `BuiltInMicCapture.swift` | 호출어용 **내장 마이크 직접 열기**(AVCaptureSession, 장치 지정) — 블루투스 이어폰이 통화 모드로 안 바뀌게 (§11) |
| `ScreenGrab.swift`, `Drawing.swift`, `HotkeyMonitor.swift`, `Permissions.swift`, `AideLog.swift` | 질문 프리-스냅샷·선택 글 읽기, 화면 그림, 단축키, 권한, 로그 |

---

## 6. 동작 흐름

### 6.1 음성 질문
1. ⌥ 0.4초 유지 → 물방울이 뜨고 마이크가 열림(`listening`). 이때 **대상 창의 접근성 프리-스냅샷(요소 번호 `e1`, `e2`…)과 선택한 글·파일을 미리 읽어 둔다**(≤0.35초, 스크린샷 없음).
2. ⌥ 떼면 받아쓰기 마무리(`Ack.finalWait` 0.8초까지 대기). 빈 문장이면 "못 알아들었어요…".
3. 질문 + (대상 창 pid/window_id + 접근성 프리-스냅샷)을 백엔드에 보냄. 동시에 **미리 만들어 둔 짧은 대답**("네, 볼게요")을 바로 재생.
4. 답이 스트리밍되면 문장 단위로 TTS에 넣어 읽는다. 도구를 쓰면 상태가 `looking`/`working`으로 바뀐다.

**속도 최적화 이력**: 스크린샷을 질문에 붙여 보내 첫 글자까지 2.1초(전에는 4–9초). 짧은 대답 즉시 재생. Gemini TTS 첫 소리 약 0.5초.
AGY는 effort high면 26초 이상 걸려서 low를 권했다.

### 6.2 텍스트 모드 (⌥⌘)
- 누르는 순간 창이 열리고, 떼면 입력칸에 포커스. 다른 키가 섞이면 취소. 열린 상태에서 다시 누르면 닫힘.
- X 버튼으로만 닫힌다(자동으로 꺼지지 않게 해 달라는 요청). 접힌 모드/펼친 모드(대화 목록 포함) 선택 가능, 창은 끌어서 이동.

### 6.3 대화 기억·대화방
- 대화방은 `~/Library/Application Support/Aide/conversations.json` (개발용은 `conversations-dev.json`).
- 각 방은 provider와 CLI 세션 id를 기억 → 앱을 다시 켜도 `--resume`/`thread/resume`/`--conversation`으로 이어진다(세 CLI 모두 확인됨).

---

## 7. 빌드·테스트·설치·검증

### 7.1 명령
```bash
cd ~/Developer/Aide
swift build                      # 빠른 컴파일 확인
swift test                       # 전체 테스트 (반드시 통과시킬 것)
scripts/build-app.sh --dev       # 개발용: build.noindex/Aide Dev.app (번들 com.chogunhwy.Aide.dev, 설치 안 함)
scripts/build-app.sh             # 정식: ~/Applications/Aide.app 에 설치 (번들 com.chogunhwy.Aide)
scripts/build-app.sh --no-install  # 정식 Aide.app 을 build.noindex/ 에만 만듦 (설치 안 함)
"build.noindex/Aide Dev.app/Contents/MacOS/Aide" --tts-test "글" out.wav F1 [ko|en]   # 내장 음성만 시험 (3회 속도 출력)
                                 #   ⚠ 이 플래그가 없는 옛 빌드에 주면 앱이 그냥 켜진다 → 새 빌드에만 쓸 것
scripts/make-dmg.sh              # 배포용 dist/Aide.dmg (배경·화살표 설치 창). 설치된 앱·Finder 안 건드림
                                 #   배경: scripts/dmg/background.py, 창 배치: scripts/dmg/settings.py (dmgbuild, build.noindex/.dmgvenv 에 자동 설치)
```

### 7.2 설치 후 반드시 재시작
> 주의: `pgrep -f ".../Aide"`만 쓰면 CLI가 띄운 `Aide --chrome-mcp` 도우미까지 잡힌다. 반드시 끝이 `MacOS/Aide`로 끝나는 **본체 프로세스만** 종료한다.
```bash
P=$(ps -ax -o pid,command | awk '/Applications\/Aide\.app\/Contents\/MacOS\/Aide$/ {print $1}')
if [ -n "$P" ]; then
  kill -TERM $P
  for i in $(seq 1 20); do ps -p $P >/dev/null 2>&1 || break; sleep 0.25; done
fi
open ~/Applications/Aide.app
```

### 7.3 개발용과 정식의 분리
| | 정식 | 개발용 (Aide Dev) |
|---|---|---|
| 번들 ID | `com.chogunhwy.Aide` | `com.chogunhwy.Aide.dev` |
| 설정 | 그 번들의 UserDefaults | 따로 (`defaults write com.chogunhwy.Aide.dev …`) |
| 대화 파일 | `conversations.json` | `conversations-dev.json` |
| 로그 | `~/Library/Logs/Aide/aide.log` | `~/Library/Logs/Aide/aide-dev.log` |
| Chrome 통로 포트 | 47821 | 47822 |
| Chrome 토큰 / 확장 폴더 | `chrome-token`, `ChromeExtension/` | `chrome-token-dev`, `ChromeExtension-dev/` |

### 7.4 개발용 환경변수 훅 (사람 없이 시험하기)
| 변수 | 뜻 |
|---|---|
| `AIDE_ASK="질문"` | 켜지면 그 문장을 말한 것처럼 보낸다. 상태가 `AIDE phase=… answer=…` 로 stdout/NSLog에 찍힌다 |
| `AIDE_DELAY=초` | 질문 보내기 전 대기 (기본 1) |
| `AIDE_NOSHOT=1` | 스크린샷 안 붙임 |
| `AIDE_ESC=초` | 그 시간 뒤 Esc(중단) 흉내 |
| `AIDE_ASK2="질문"` | 중단 뒤 두 번째 질문 |
| `AIDE_TEXTVIEW="…"` | 텍스트 창으로 열기 |
| `AIDE_TYPE=1` | 입력칸 포커스 시험 |
| `AIDE_WAKE_AUDIO="경로"` | 오디오 파일을 실제 `WakeWordListener` + 온디바이스 `SFSpeechRecognizer` 로 주입 (`AIDE_WAKE_DRYRUN=1` 이면 AI 호출 생략) |
| `AIDE_SHOW_ORB=1` | 대기 상태 물방울만 띄워서 CPU·겉모습 확인 (포커스 안 가져감, 호출어 설정은 그대로) |
| `AIDE_OPEN_MAIN=settings` (chat/auto/activity) | 메인 창을 **활성화·포커스 없이 화면 밖(x −6000)** 에 연다 — AX 로 버튼 누르기 시험용 |
| `AIDE_CLOSE_MAIN=초` | 그 시간 뒤 메인 창 닫기 |
| `AIDE_HOLD=초` (+ `AIDE_HOLD_REPEAT=n`) | 진짜 `holdBegan()`(⌥ 누름: 마이크·말풍선) → 1.5초 뒤 `holdEnded()`, n번이면 3.2초 간격 |

예시 (답 소리 끄고, Claude로 시험):
```bash
D=com.chogunhwy.Aide.dev
defaults write $D speakAnswers -bool false; defaults write $D provider claude
(AIDE_DELAY=4 AIDE_NOSHOT=1 AIDE_ASK="도구 쓰지 말고 이진 탐색을 다섯 문장으로 설명해줘" \
  "build.noindex/Aide Dev.app/Contents/MacOS/Aide" > /tmp/o.log 2>&1 &)
# … 확인 후
pkill -f "Aide Dev.app/Contents/MacOS/Aide"; defaults delete $D speakAnswers
```

### 7.5 화면 확인법
- 개발용 창 위치를 구해 `screencapture -x -R x,y,w,h out.png` 로 그 부분만 찍는다 (전체 화면 찍지 말 것).
  창 프레임은 `CGWindowListCopyWindowInfo`로 owner "Aide Dev"를 찾으면 된다.
- 움직임은 0.15–0.5초 간격으로 여러 장 찍어 한 장으로 이어 붙여 비교한다(PIL).
- 사진으로는 "느낌"을 판단하기 어렵다 → 사용자에게 **확인 못 한 부분**이라고 말하라.

---

## 8. 기능별 핵심 지식

### 8.1 AI 백엔드 공통
- 세 CLI 모두 **`--dangerously-skip-permissions`/`approvalPolicy: never`/`danger-full-access`** 로 돈다(묻지 않고 실행). 작업 폴더는 `AideSettings.workspace`.
- **도구 모드** `fullTools`(기본 true): 사용자의 다른 MCP·스킬까지 다 쓸지, `aide-mac`/`aide-chrome`만 쓰고 빠르게 할지.
- 시스템 프롬프트 원칙(사용자 요구로 정해짐):
  - 되돌릴 수 있는 일(문서 편집, 사진 바꾸기 등)은 **묻지 말고 바로**. 결제·메시지 전송·영구 삭제·제출만 확인.
  - 웹 정보 → 웹 검색, **Chrome 페이지 → aide-chrome 도구 먼저**, 파일 → 셸, 앱 화면 → 내장 `aide-mac`.
  - `aide-mac`은 질문 프리-스냅샷·접근성 백그라운드(`mac_press`, `mac_set_value`, `mac_menu`, `mac_batch`) 최우선, 시각 확인이 필요할 때만 `mac_screenshot`, 포그라운드 폴백(`mac_click`/`mac_type`/`mac_hotkey`)은 최후 수단이며 직전에 "잠깐 마우스를 쓸게요"라고 말함.
  - AI가 "저는 Claude예요" 같은 자기소개를 하지 않게 되어 있다.
- **AGY 주의**: 첫 질문에 지시문을 다시 붙인다(이어 붙인 대화여도). `call_mcp_tool`로 `aide-mac` 사용.

### 8.2 내장 macOS 화면 제어 (`aide-mac`, `cua-driver` 완전 대체 — 2026-12-09~)
- **구조**: `[AI CLI] --MCP(stdio)--> [Aide --mac-mcp (영속 WebSocket)] --127.0.0.1:47821/47822 (0600 토큰)--> [Aide 본체: ChromeHub → MacAutomationEngine]`.
  - 모든 `AXUIElement`·`ScreenCaptureKit`·`CGEvent`가 메인 `Aide.app` 프로세스 안에서 실행되어 **macOS TCC 권한이 `Aide.app` 하나로 일원화**되고, 스냅샷 요소 핸들(`s1`/`e1`…)이 메모리에 유지된다.
- **14개 도구**: `mac_apps`, `mac_windows`, `mac_read`, `mac_press`, `mac_set_value`, `mac_menu`, `mac_scroll`, `mac_window`, `mac_batch`, `mac_click`, `mac_type`, `mac_hotkey`, `mac_screenshot`, `mac_clipboard`.
- **속도 최적화**: 질문 시점 프리-스냅샷(`ScreenGrab` → `capturePreSnapshot`, ≤0.35초, 조작 가능한 `ref` 포함), `AXUIElementCopyMultipleAttributeValues` 배치 IPC(노드당 1회), 기본 좌표 생략 초압축 출력, 영속 WebSocket(~4ms), 연속 행동 `mac_batch`.
- **창 매핑 & Electron 대응**: `_AXUIElementGetWindow`로 `CGWindowID ↔ AXWindow` 1:1 매핑(실패 시 프레임 폴백). 명시적 `mac_read`에서 트리가 얕으면 해당 PID에 `AXManualAccessibility`·`AXEnhancedUserInterface`를 1회 활성화해 재시도.
- **선택적 화면 캡처 (`NativeScreenCapture`)**: macOS 14+ `ScreenCaptureKit`(`SCScreenshotManager`)으로 `mac_screenshot`과 `TextAnchor` `"find"` OCR을 외부 바이너리 없이 직접 수행(Aide 자신 창 제외). 화면 기록 권한은 선택(없어도 접근성 조작은 모두 동작).
- **에이전트 커서 + 파동 (`AgentCursor`)**: AI가 `mac_press`/`mac_set_value`/`mac_click`/`mac_scroll`/`mac_type`을 실행할 때, Aide 물방울 팔레트(청록→보라→분홍) 에이전트 커서가 대상 좌표로 부드럽게 이동해 클릭 바운스·이중 파동·요소 테두리 하이라이트·드래그 궤적·작은 액션 뱃지를 GPU `CALayer`로 표시한다(`ignoresMouseEvents = true`, 비차단 메인 스레드 async → 자동화 지연 0ms). `SessionController.onTurnEnded`·`Esc` 즉시 숨김 + 2.2초 무활동 자동 숨김의 이중 안전장치로 숨김 시 `orderOut(nil)`(CPU 0%).

### 8.3 Aide Chrome 확장 (브라우저 직접 조작) — 최신 기능
**왜 만들었나**: cua로 브라우저를 다루면 매 동작마다 스크린샷→좌표 클릭→확인(1–3초)이라 느렸다.
cua의 브라우저 도구(CDP)는 로그인된 내 Chrome에 붙으려면 `--grant existing-profile` + 전체 디스크 접근 + Chrome의 "원격 디버깅 허용?" 창을 **30분 미사용/8시간마다/재시작마다** 눌러야 해서 포기했다.

**구조**
```
[AI CLI] --MCP(stdio)--> [Aide --chrome-mcp]  --WebSocket(127.0.0.1, 토큰)-->  [Aide 앱: ChromeHub]
                                                                                    ^
                                               [Chrome 확장 background.js] --WebSocket(토큰)--+
```
- 통로는 **127.0.0.1에만** 열린다. 처음 메시지 `{"type":"hello","role":"ext"|"tool","token":…}` 가 틀리면 끊는다(상수 시간 비교).
- 토큰: `~/Library/Application Support/Aide/chrome-token` (0600, 처음 실행 때 무작위 생성). 확장 폴더의 `config.js`에 같이 들어간다.
- 도구 (이름 충돌을 피해 `chrome_` 접두사, MCP 서버 이름 `aide-chrome`):
  `chrome_tabs`, `chrome_read`(본문 + `[번호] 종류 "이름"` 요소 목록, Shadow DOM + `allFrames` iframe 통합, `find`/`max_elements` 지원), `chrome_click`(ref, 스마트 settle·모달/알림 변경 요약·물방울 파동), `chrome_type`(ref, text, submit, append; select·contenteditable 지원), `chrome_open`(url/검색어/back/forward/reload, new_tab은 **뒤에서** 열고 탭 id 안내), `chrome_scroll`(기본 60ms, `wait_ms` 선택), `chrome_batch`(최대 20단계 연속 실행).
- **속도 최적화(v2, 2026-12-09~)**: `ChromeMCPRunner` 영속 WebSocket(~0.3ms 재사용), Chrome이 맨 앞이고 확장 연결 시 `ScreenGrab` → `ChromeHub.captureActiveTabSnapshot`(≤0.35초)로 질문 시점 DOM 프리-스냅샷 첨부(첫 `chrome_read` 왕복 생략), 고정 `sleep(300/400)` 대신 `settleSmart` 적용.
- 클릭은 페이지 안에서 이벤트를 보내므로 **실제 마우스가 안 움직인다**. `target=_blank` 링크는 팝업 차단 때문에 확장이 직접 새 탭으로 연다. 입력은 React도 알아채게 원래 setter + input 이벤트.
- 연결 방식:
  - Claude: `--mcp-config`에 `aide-chrome` 추가 (`ClaudeBackend.mcpConfig`).
  - Codex: `-c mcp_servers.aide-chrome.command=…` (`CodexBackend.arguments`).
  - AGY: 실행 인자로 못 넘겨서 **정식 Aide가 켜질 때 `~/.gemini/config/mcp_config.json`에 `aide-chrome` 항목을 넣는다** (`AgyChromeConfig.ensure`, 개발용은 안 건드림).
- **자동 업데이트**: Aide는 켜질 때 확장 파일을 다시 깔고, 파일 내용 지문(`build`)을 `config.js`와 hello 응답에 넣는다. 확장은 자기 `build`와 다르면 `chrome.runtime.reload()` (같은 버전으로는 한 번만 — `chrome.storage`로 무한 반복 방지).
- 설치: 메뉴 › Chrome 확장 › 설치하기… → `chrome://extensions` → 개발자 모드 → 압축해제된 확장 로드 → `~/Library/Application Support/Aide/ChromeExtension`. **한 번만** 하면 된다.
- **시험 방법**: 정식 Chrome(158)은 `--load-extension`을 막는다. `npx @puppeteer/browsers install chrome@stable --path <임시폴더>`로 **Chrome for Testing**을 받아
  `--headless=new --user-data-dir=<임시> --load-extension=<확장폴더>`로 띄워 시험했다. 사용자 Chrome은 건드리지 않는다.
  MCP 도우미는 `printf '<json-rpc>\n' | "…/Aide Dev.app/Contents/MacOS/Aide" --chrome-mcp` 로 직접 부를 수 있다.
- 확인된 것: 열기·읽기·입력+제출·클릭·스크롤·뒤로가기·새 탭 모두 동작, 도구 1회 대부분 0.01–1.5초. Claude로 "위키백과 검색해서 첫 문장" 과제를 **약 5.7초**에 해냈다.
- **확인 안 된 것**: Codex·AGY로 aide-chrome 사용, 사용자의 실제 Chrome(직접 로드)에서의 자동 다시 불러오기, 사용자가 아직 확장을 설치했는지.

### 8.4 그리기 기능
- AI가 답 안에 `<draw>{"target":"screen"|"board","shapes":[…]}</draw>`를 쓰면 Aide가 화면 위(화면 좌표, 배경 없는 투명 오버레이) 또는 720×440 칠판에 그린다. 이 부분은 글로 보이거나 소리로 읽히지 않는다. 도형: arrow, circle, box, highlight, text, number, line.
- **빨리 그리기 (2026-12-07~)**: ① `DrawExtractor` 가 블록이 닫히길 기다리지 않고 **도형 객체 하나가 써질 때마다** 내보낸다(`partial` — `"target"` 이 `"shapes"` 보다 먼저 나왔을 때만, 문자열 안 괄호 무시, 닫히면 나머지만). ② 지시문: `<draw>` 는 답 맨 앞, target 먼저, 중요한 도형부터. ③ **자동 배치 도형** `DrawLayout`(AideCore): `{"type":"flow","steps":[…]}`(상자+화살표, 4개 넘으면 지그재그 다음 줄) / `{"type":"seq","actors":[…],"messages":[[from,to,label],…]}`(주고받기 순서도) — AI 는 좌표 없이 내용만, Aide 가 720×440 에 자리 잡음. 순서·흐름·주고받기 도식은 반드시 이걸 쓰라고 지시. `draw: board 도형 N개` 로그.
- **화면 위 그림은 글자로 가리킨다 — `"find"` (2026-12-07~)**: AI 가 화면 사진을 보고 좌표를 눈대중하면 옆으로 밀린다(사용자 캡처: AGY 형광펜이 왼쪽으로 100~200px). → `{"type":"highlight|box|circle|number|arrow|text","find":"화면에 보이는 글자"}` 를 쓰면 `TextAnchor`(앱)가 **주 화면 전체**를 `NativeScreenCapture`(ScreenCaptureKit, Aide 창 제외, 화면 기록 권한 필요 — 없으면 hint 좌표로)로 메모리에서 찍고(2026-12-09~, 처음엔 `cua-driver get_desktop_state` 였음. 창 하나만 찍기는 Chrome 에서 1:1 이 아니라 버렸음) macOS Vision 글자 인식(accurate, ko+en, 약 0.5~1초)으로 상자를 찾아 `AnchoredShape.resolve` 로 실제 도형을 만든다. 한 답 안에서는 4초 동안 같은 읽기를 함께 씀. 매칭은 `TextMatch`(AideCore): 기호 무시, 4자 이상이면 다섯 자에 하나 틀려도 OK(OCR 이 빛→빚, →→-, ·→• 로 읽음), 못 찾으면 절반 길이까지 앞부분으로 다시. Aide 자기 창(대화 창·그림판) 안 글자는 뺌. 같은 글자 여럿이면 AI 가 같이 준 좌표(hint)에 가까운 것. 못 찾으면 hint 자리에.
  - 함정: ① Vision 모델 첫 로드 13초 → 앱 켤 때 `TextAnchor.warmUp()` ② (파일 캡처 시절) `CGImageSourceCreateImageAtIndex` 는 늦게 풀려서 파일을 먼저 지우면 글자 0개 → `kCGImageSourceShouldCacheImmediately` ③ `boundingBox(for:)` 가 가끔 엉뚱한 값(x 음수) → 줄 상자 안인지 확인하고 아니면 글자 위치 비율로 어림. Process 출력은 `FileHandle.nullDevice`(Pipe 안 읽으면 멈춤).
  - **주의**: 이어지는 대화(같은 Claude 세션 `session.claude`)에 예전 좌표 그림이 많으면 AI 가 그걸 따라 해서 자동 배치를 안 쓴다. 시험은 새 세션으로(Aide Dev: `defaults delete com.chogunhwy.Aide.dev session.claude` + `conversations-dev.json` 비우기, 끝나면 백업에서 되돌리기).
- **자동으로 사라지지 않음**: 음성 물방울이 답 완료 후 자동 숨김(`bubble.onHidden`)되어도 화면 위 그림은 유지된다.
- **닫는 법**:
  - `screen`: 오른쪽 위 작은 floating 버튼 **`✕ 그림 지우기`**(`ScreenDrawDismissView`, non-activating `NSPanel`, `.statusBar + 1` — 그림 자체는 `ignoresMouseEvents = true`라 뒤 앱 클릭 통과)
  - `board`: 칠판 창 오른쪽 위 `✕` 버튼
  - 공통: **`Esc`** 키(듣기/작업/텍스트 입력 중이 아닐 때), 텍스트 창 ✕ 닫기, AI 가 `"clear":true`. **새 질문(말 걸기·⌥⌘·보내기)으로는 지우지 않는다**(2026-12-07~, 사용자: "말을 걸면 그림이 지워지네 이거 불편하다") — 지시문에 '그림은 다음 질문에도 남는다, 바꾸려면 clear:true, 지워 달라면 빈 shapes + clear:true'.
- **그림판은 끌어서 옮길 수 있다**(2026-12-07~): 어디를 잡아도 됨(`BoardView` 의 `DragGesture` → `DrawingController.boardDragChanged`, 물방울 창과 같은 방식으로 `NSEvent.mouseLocation` 절대 좌표 사용). 옮긴 자리(`boardTopLeft`)는 앱을 끌 때까지 기억해서 다음 그림도 거기에 뜬다. 그 화면이 없어졌으면 기본 자리(말풍선 위 가운데).

### 8.5 물방울(음성 모드 로고) — 사용자가 많이 다듬은 부분
> **2026-12-09~ 큰 화면(음성 도우미 96pt·메인 창 64pt)은 `AideCompanion`(§5, CoreAnimation 캐릭터)으로 바뀌었다.** 아래 물방울(`LiquidOrb`·`DropletPhysics`) 설명은 옛 구조·교훈용으로 남겨 둔다.
- **Liquid Glass(`glassEffect`, `NSGlassEffectView`)는 non-activating 패널에서 회색 덩어리로 그려진다.** 쓰지 마라.
  대신 `NSVisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)`를 매 프레임 물방울 모양 `CAShapeLayer` 마스크로 오려 쓴다(`DropletBlur`, alpha 0.6).
- 위에 얹는 것: 아래쪽 로고색 빛, 테두리 그라데이션, 안쪽 굴절 그림자, 위쪽 반사광, 물속 빛무늬 4개(잡음으로 흐름), 진짜 로고(둥실거림).
- **모양은 물리 계산** (`DropletPhysics`): 테두리 `r(θ) = 1 + Σ c_n cos nθ + s_n sin nθ`, n=2…8, 각 모드는 감쇠 진동자.
  - 진동수 Rayleigh: `ω_n² ∝ n(n−1)(n+2)` (기준 ω₂ = 2π·1.1 rad/s)
  - 감쇠 Lamb: `β_n ∝ (n−1)(2n+1)` (기준 β₂ = 0.45/s)
  - 모드별·전체 한계는 tanh로 부드럽게 (모드 ±0.26, 전체 ±32%).
  - 상태별 흔드는 세기(drive): 평소 6(≈10% 일그러짐), 듣기 `min(24, 2.5 + 마이크×30)`(조용하면 ≈6%, 크게 말하면 ≈25%), 생각 9(≈12%), 조작 12(≈14%), 말하기 6+출력음량×8.
  - 마이크 소리가 갑자기 커지면(음절 시작, 직전 대비 +0.18 이상) `OrbModel.setLevel`이 무작위 각도로 tap(세기 `상승폭×4.5`, 최대 2.2). 대기 중 tap은 최근 4개만 남긴다.
  - 누르면 그 각도로 tap(1.8), 마우스가 닿으면 tap(0.7), 끌어서 옮기면 반대쪽으로 push.
- 사용자 반응 이력: "조잡하다" → 물방울 → "더 인터렉티브" → "더 복잡하게" → "진짜 물 파동 자료로" → "**강하게 출렁이게**"(현재).
- **성능·프레임레이트 최적화**(2026-12-08~):
  - `LiquidOrb` `TimelineView`는 상태에 따라 가변 FPS로 동작한다: 대기+포인터 멀 때 **12fps**, 말하기·작업·듣기·생각·호버·포인터 접근·찌르기 직후(1.5초)·드래그 중 **30fps**, 창이 숨겨지거나 가려지면(`WindowVisibilityObserver`, `occlusionState` + `isVisible` KVO) **완전 정지(`.paused`)**.
  - `DropletPhysics.step(dt:drive:)`는 `dt`를 1/60초 단위로 분할 적분하고 백색잡음 세기를 `√(refDt/chunkDt)`로 보정해 프레임레이트가 달라져도 진동 속도·감쇠·출렁임 크기가 동일하다.
  - `DropletShape` 정점 128 → 64개 + 프레임당 1회 `Path` 사전 계산 재사용, `DropletBlur`를 제외한 그라데이션·빛무늬·테두리·로고 레이어는 `.drawingGroup()`으로 Metal GPU 합성.
  - 기타 `TimelineView`도 전부 프레임 제한·가림 정지 적용: `OrbView` 작은 아이콘(size<40)은 정적 뷰(`TimelineView` 제거), `legacyBody` 12/30fps + 64점, `MainWindow.Aurora` 12fps, `ThinkingDots` 15fps, `Onboarding.FillingDrop` 24fps.
- `OrbModel.pointer` 클로저는 창이 만들어지기 전에도 불린다 → `bubble`/`session`이 nil일 수 있음(실제로 시작 즉시 죽는 버그가 있었다).

### 8.6 목소리
- 선택: 맥 / OpenAI(4o 등, MonoRouter 경유 가능) / **Gemini TTS**(flash, flash-lite, 스트리밍) / 로컬 Supertonic.
- Gemini 키: 키체인 서비스 `aide-gemini-key`, 계정 `aide`. OpenAI 키도 메뉴에서 입력 가능.
- MonoRouter 설정: `~/.monorouter.env`.
- 말소리 크기: AVAudioPlayer 미터 / Gemini 엔진 탭 (물방울 출렁임에 씀). 맥 목소리는 측정 불가.
- **로컬 Supertonic 3은 앱에 내장**(2026-12-06~): 파이썬 없음. `SupertonicService.swift`의 `SupertonicEngine`이 ONNX Runtime C API를 `dlopen`(Contents/Frameworks/libonnxruntime.dylib)으로 불러 4개 모델(duration_predictor → text_encoder → vector_estimator 8단계 → vocoder)을 직접 돌린다. 흐름은 공식 Swift 예제(github supertone-inc/supertonic/swift)를 옮긴 것. 글 다듬기는 `AideCore/LocalTTS.swift`의 `SupertonicText`(파이썬판과 결과 동일 확인).
  - 재료: ONNX Runtime 1.32.0(Microsoft NuGet, MIT), 모델 HF `Supertone/supertonic-3` 리비전 `724fb5ab…`(파이썬 1.3.1과 같은 파일, OpenRAIL-M). 라이선스는 Contents/Resources/Licenses. **OpenRAIL-M 은 재배포 시 라이선스·사용 제한을 함께 전달해야 한다** — 지우지 말 것.
  - 앱·DMG 용량이 커진 이유(앱 ≈430MB, DMG ≈370MB). Microsoft의 onnxruntime-swift-package-manager 저장소는 사라져서 쓰지 않는다.
  - 속도(M 시리즈): 엔진 준비 ~0.2s, 5초 분량 문장 ~0.75s (파이썬판 ~0.9s).
- 이어폰을 기본 마이크로 쓰게 해 달라는 요청이 있었다. Aide를 켜 두기만 해도 음질이 나빠지던 문제(블루투스 통화모드) → 마이크를 듣는 동안만 연다.

### 8.7 "하이 에이드" 음성 호출어 (Wake Word) — 최신 기능
- **사용 흐름**:
  - **한 번에 말하기**: `"하이 에이드, 지금 화면 설명해줘"` → 호출어 감지 즉시 `Tink` 알림음·물방울 표시·앞 창 스크린샷 촬영 시작 → 말끝 침묵 `1.4초` 뒤 호출어를 뗀 질문만 자동 전송.
  - **불러서 말하기**: `"하이 에이드"` → 알림음·물방울 표시 → 잠깐 쉬고 질문하면 `1.4초` 뒤 자동 전송. `6초` 동안 말이 없으면 오류 없이 조용히 닫힘 (`Esc`로 즉시 취소).
  - 메뉴바 › **`"하이 에이드" 자동 호출`** 로 언제든 끄고 켤 수 있다 (`AideSettings.wakeWordEnabled`, 기본 `true`). 켜 둔 동안은 macOS 특성상 상단 주황색 마이크 표시등이 뜬다.
- **핵심 로직 (`Sources/AideCore/WakeWord.swift`)**:
  - `WakeWordMatcher`: `하이/헤이/하위` + `에이드/에이트/에이든/에이도/에이즈/에이디/에잇/애이드/예이드/웨이드/레이드/헤이드`, `아이` + 핵심 변형, 영어 `Hi/Hey/High Aide/Aid` 지원. **앞뒤 단어 경계 + 호격 조사(`야/아`)만 허용**해 `"하이웨이 드라이브"`·`"하이에이드가"`·`"에이드 마시고 싶어"` 오탐 차단. 여러 번 나오면 마지막 호출어 뒤만 질문으로 사용. `contextualStrings` 힌트 제공.
  - `WakeSessionStateMachine`: 시간 주입식 상태 머신 (`silenceSubmitDelay = 1.4s`, `emptyTimeout = 6.0s`, `maxCaptureDuration = 25s`, `cooldown = 1.0s`, `triggerGrace = 0.3s`, `speechLevelThreshold = 0.015`).
    - **중요**: Apple 온디바이스 `SFSpeechRecognizer`는 약 2초 침묵 뒤 `bestTranscription.formattedString`을 `"하이에이드"` 없이 새 문장으로 초기화한다. 호출 이후 `WakeWordMatcher.match`와 `stripLooseWakePrefix`(조사·오인식 접두사 제거)가 모두 `nil`이면 세그먼트 초기화로 판단해 `stripWakeWord = false`로 전환하고 원문 전체를 질문으로 받는다.
  - `VoiceActivityGate`: 적응형 바닥 소음 VAD (`minThreshold = 0.012`, `floorMultiplier = 2.5`, `idleSilenceStop = 1.8s`, `maxIdleRecognitionAge = 40s`). 무음일 때는 음성 인식기를 꺼 두고(CPU 절약), 연속 소리 시 60초 제한 전에 40초마다 재활용.
- **오디오·블루투스·충돌 방지 (`WakeWordListener.swift`, `AudioDevicePicker.swift`)**:
  - 오디오 탭은 RMS 계산과 PCM 복사만 수행하고 직렬 `feedQueue`로 넘겨 최근 `0.85초` 프리롤 버퍼를 유지 → 말소리 감지 시 프리롤과 함께 온디바이스 `SFSpeechAudioBufferRecognitionRequest`에 순서대로 주입(앞음절 유실 방지).
  - `AudioDevicePicker.builtInFallbackIfBluetooth()`: 기본 입력이 블루투스(`Bluetooth`/`BluetoothLE`)면 `engine.start()` 전에 `inputNode.audioUnit`을 내장 마이크(`kAudioOutputUnitProperty_CurrentDevice`)로 고정해 AirPods 등이 통화 모드(HFP)로 음질 저하되는 것을 막는다. 기본 입력 변경·오디오 구성 변경·잠자기 해제 시 자동 재연결.
  - ⌥ 길게 누르기 시작 시 `wake.suspend()`로 마이크 양보, 종료/취소 시 `wake.resume()`. AI 작업 중·TTS 재생 중에는 `shouldMute`로 자동 음소거(종료 후 `0.35초` 잔향 대기 뒤 해제). 자동 테스트 환경변수(`AIDE_ASK`, `AIDE_TEXTVIEW`, `AIDE_TYPE`, `AIDE_NOWAKE`, `AIDE_WAKE_AUDIO`) 설정 시 일반 상시 대기를 자동 비활성화.
- **검증 상태**:
  - 단위 테스트 20개 (`WakeWordTests.swift`) + `Aide Dev`에서 `AIDE_WAKE_AUDIO` + `say -v Yuna`로 실제 온디바이스 한국어 ASR 검증 완료(한 호흡, 1.2초/2.5초/3.5초 쉬고 질문, 일반 문장 오탐 0건, 5~6초 무음 취소).
  - 실제 사용자 목소리에서도 정식 `Aide.app`으로 15~25초 긴 질문까지 정상 인식·전송 확인 (`aide.log`).
  - **미확인**: AirPods 등 블루투스 이어폰을 실제 연결한 상태에서 내장 마이크 자동 전환 동작.

---

- **되물음 → ⌥ 없이 바로 대답 듣기 (2026-12-07~)**: 말로 물은 턴의 답이 물음표로 끝나면(`AideCore/FollowUp.asksBack`, 뒤 따옴표·이모지·마크다운 무시) 다 읽을 때까지 기다렸다가(자기 목소리 안 듣게, `speaker.isSpeaking` 0.1초 확인 + 0.3초) Tink 소리와 함께 마이크를 연다. 수집은 호출어 상태 머신을 그대로 쓴다: `WakeSessionStateMachine.beginCapture`(호출어 없이 바로 수집) → 말 끝 1.4초 뒤 전송 / 6초 말 없으면 조용히 닫힘. `WakeWordListener.listenForReply()` 는 **호출어가 꺼져 있어도 이때만 엔진을 잠깐 켜고**(`replyOnly`) 끝나면 다시 끈다. 그 사이 ⌥·호출어·텍스트 모드·Esc 가 있으면 취소(`replyToken`/`holdToken`). 방금 그린 그림은 지우지 않는다(`listeningStarted(keepDrawings: true)`). 텍스트로 물은 턴은 해당 없음(`SessionController.onVoiceAnswer` 는 음성 턴만).

### 8.8 언어 (한국어 / English)
- 메뉴 › `언어 · Language`: 맥 설정 따르기(기본) / 한국어 / English. 저장 키 `appLanguage`(UserDefaults, 없으면 `Locale.preferredLanguages` 첫 값이 ko 면 한국어, 아니면 영어).
- 코드: `AideCore/AppLanguage.swift`. **화면 글자는 `L("한국어", "English")` 로 둘 다 적는다** — 새 글자를 넣을 때 반드시 두 언어 모두. 로그(AideLog/NSLog)와 AI만 읽는 글(Chrome 도구 설명, ChromeHub 결과 문구)은 한국어 그대로 둔다.
- 언어가 바꾸는 것: 메뉴·대화 창·알림 / AI 시스템 지시문(`PromptBuilder.koreanPrompt`·`englishPrompt` — **한쪽 규칙을 고치면 다른 쪽도 같이**) / 음성 인식 로캘(ko-KR, en-US) / 맥 목소리 목록 / OpenAI 음성 지시 / 내장 Supertonic 언어 태그 / 짧은 대답(Ack) / "새 대화" 음성 명령(영어 "new conversation", "start over" 등 추가).
- 호출어는 두 언어 다 항상 알아듣는다("하이 에이드", "Hey/Hi Aide"). 영어 인식기가 "Aide"를 어떻게 받아 적는지는 실측 안 함 → 안 되면 `WakeWordMatcher.englishPatterns` 에 변형 추가.
- 언어를 바꾸면: AI 연결을 새로 띄움(대화는 이어짐), 짧은 대답 소리 다시 만듦, 음성 인식은 다음 듣기부터.
- 주의: 기존 테스트 중 한국어 문구를 확인하는 것은 맥 언어가 한국어라는 전제다(영어 맥에서 `swift test` 하면 일부 실패할 수 있음).

### 8.9 처음 설정 도우미 (Onboarding)
- `Sources/Aide/Onboarding.swift`. 처음 켤 때(`onboardingDone` 없음) 자동으로, 또는 메뉴 › `설정 도우미…`.
- 단계(2026-12-09~, `cua-driver` 단계 없앰): 필수 ① 마이크·음성 인식 ② 손쉬운 사용 ③ AI 하나 연결(설치 → 로그인 → 연결 확인, 셋 중 하나면 됨) / 선택 ④ 화면 기록 ⑤ "하이 에이드" ⑥ Chrome 확장. 1초마다 상태를 다시 읽어 ✓가 바로 뜬다.
- 설치 명령(공식, 2026-12 확인): Claude `curl -fsSL https://claude.ai/install.sh | bash`, Codex `brew install --cask codex`(brew 없으면 GitHub 안내 페이지), AGY `brew install --cask antigravity-cli`(없으면 공식 문서). 로그인: `claude` / `codex login` / `agy`. 모두 터미널 창(`.command`, 로그인 셸)에서 실행해 사용자가 진행을 본다.
- 연결 확인에 성공한 AI는 `aiVerified.<provider>`로 기억. 예전 버전 사용자는 `connectionTested`가 있으면 지금 AI를 확인된 것으로 치고, 필수 4단계가 다 돼 있으면 도우미를 띄우지 않고 `onboardingDone=true`.
- 도우미가 뜨는 첫 실행에서는 `Permissions.requestAll()`(시스템 권한 창 한꺼번에)과 첫 실행 알림을 건너뛴다. 도우미가 떠 있는 동안 `notify()`는 말풍선을 띄우지 않는다.
- 단계 5 "하이 에이드로 부르기(선택)": 스위치. **호출어는 기본 꺼짐**(2026-12-06~). 예전 사용자(`connectionTested` 또는 `onboardingDone` 있음)가 따로 설정한 적 없으면 `migrateWakeWordDefault`가 켜진 채로 저장한다.
- 디자인: 왼쪽에 `AideCompanion` + 3단계 진행 막대(청록→보라→분홍, DMG 배경과 같은 색; 예전엔 차오르는 물방울) + 언어 전환, 오른쪽은 번호 단계 목록(아이콘 카드 금지 — 사용자 취향).
- 모양 확인: `.build/debug/Aide --render-setup out.png [ko|en]` → 화면 밖 창을 `screencapture -l`로 찍는다(사용자 화면에 안 뜸). `cacheDisplay`는 버튼·반투명을 잘못 그려서 쓰지 않는다. 끝나면 `defaults delete Aide appLanguage`.

### 8.10 업데이트 알림·자동 업데이트
- 코드: `AideCore/Updates.swift`(버전 비교 `AppVersion`, Release 읽기 `UpdateCheck.parseLatest`, 하루 한 번 판단 — 테스트 있음), `Aide/Updater.swift`(확인·받기·서명 확인·바꿔 끼우기·다시 켜기).
- 흐름: 켠 뒤 15초, 그 뒤 하루 한 번 `GET api.github.com/repos/whrjsgnl03/Aide/releases/latest` → 새 버전이면 말풍선 알림(버전당 한 번) + 메뉴 "⬆︎ 새 버전 설치하기". 자동 업데이트(기본 켜짐, `autoUpdate`)면 `Aide.dmg` 자산을 받아 → `hdiutil attach -mountrandom` → **지금 앱의 지정 요구사항(같은 번들 ID + 같은 인증서 leaf)을 `SecStaticCodeCheckValidity`로 확인** + 버전 일치 확인 → 앱 옆 숨은 폴더 `.Aide-update/`에 복사 → 2분 동안 안 쓰고(`noteActivity`) 답·말풍선·대화창·도우미가 없을 때 바꿔 끼우고(이전 앱은 `.Aide-update/Aide-old.app`, 다음 실행 때 지움) 작은 셸이 종료를 기다렸다가 `open -g`로 다시 켬 → "업데이트했어요" 알림.
- 지금 앱이 임시(ad-hoc) 서명이면 비교할 수 없으니 자동 설치 안 하고 Release 페이지만 연다. 개발용(.dev) 빌드는 업데이트 안 함.
- **버전은 `VERSION` 파일 하나**(build-app.sh 가 Info.plist 에 넣음, CFBundleVersion 은 커밋 수). 새 버전 올리기: `VERSION` 올리고 커밋 → `scripts/release.sh "바뀐 점"`(Aide Self Sign 인증서 없으면 거부, 태그 중복·커밋 안 한 변경 거부, `gh release create vX.Y.Z dist/Aide.dmg`).
- ⚠ **"Aide Self Sign" 인증서를 잃으면 이미 설치한 사람들은 자동 업데이트를 못 받는다**(서명이 달라져 거부) → 키체인에서 인증서+개인 키를 .p12 로 백업해 두라고 사용자에게 안내함.
- 시험 훅: `AIDE_UPDATE_TEST=1 AIDE_UPDATE_FEED=file:///…/feed.json` → 개발용 앱에서도 돌고 1초 만에 확인·설치. feed 는 GitHub Release JSON 모양(`tag_name`, `assets[{name:"Aide.dmg", browser_download_url:"file://…"}]`). DMG 안 앱 이름은 `Aide.app` 이어야 한다.

### 8.11 웹사이트
- 주소 **https://aide-mauve.vercel.app** (Vercel 프로젝트 `aide`, 계정 팀 `chogunwy`; `aide.vercel.app`은 남이 써서 자동 주소). `site/index.html` + `site/aide-web.js` + `site/story-canvas.js` + `site/assets/`. 빌드 도구·외부 라이브러리 없음(2026-12-07 three.js·`drop3d.js`·`story3d.js`·`vendor/` 삭제 — 옛 3D 는 git 기록에).
- **추가 사용 사례 = HTML-in-Canvas 애니메이션 (`site/cases-canvas.js`, 2026-12-07~)**: 기존 `story-canvas.js`는 그대로 두고 `#cases` 섹션에 4가지 다른 실사용 사례를 추가(장면당 3.3 화면 스크롤, `BAND=3.3`, `dt×2` — `story-canvas.js`와 동일한 속도·감도, `html.hic-cases-on`으로 2×2 폴백 카드 숨김): ① Chrome 논문 3줄 요약(직접 읽기 스캔 빛 + 요약 항목 순차 점등) ② Aide 그림판 TCP 3-Way Handshake(`Client`↔`Server` 사이 `① SYN`/`② SYN-ACK`/`③ ACK` 캔버스 벡터 화살표 순차 드로잉 + 연결 완료 배지) ③ Finder 다운로드 폴더 날짜별 자동 정리 ④ 코드 오류(`items[index]`) 빨간 테두리 하이라이트 + `guard` 수정 코드 표시. 한/영 전환(`window.aideCases.relang()`), `auto-scroll.js` 속도 연동(`0.78H`/s).
- **스크롤 연동 등장 애니메이션 (`site/scroll-reveal.js`, 2026-12-07~)**: `#compare`("뭐가 달라요?")를 데스크톱에서 sticky 고정(`145vh+100vh`)으로 만들어 스크롤에 따라 제목 → Siri → AI 챗봇 앱 → Aide(강조 빛 `.me.lit` + 앞 두 카드 살짝 어둡게)가 하나씩 뜨며, `window.aideCompare.top()`으로 이 페이지 Aide("Siri랑 뭐가 달라?")와 연동. `#need`·`#faq`·`.final`의 **글래스 배경 패널 자체**(`dy: 72, scale: 0.92 → 1, opacity: 0 → 1`)가 동일하게 스크롤로 떠오르며 안쪽 항목이 뒤따라 나타나고, `footer`도 같이 떠오른다(하단 220px 보정, `prefers-reduced-motion`이면 즉시 표시).
- **기본 자동 스크롤 (`site/auto-scroll.js`, 2026-12-07~)**: 페이지가 열리면 0.7초 뒤 자동으로 아래로 스크롤(`behavior: "instant"` + `rAF` 부동소수 누적). 일반 구간은 235px/s, `#compare` 고정 구간 `0.40H`/s, HTML-in-Canvas 구간(`#story`/`#cases`/`#install`)은 화면 높이 비례(`0.78H`/`0.78H`/`0.685H`/s, 모두 장면당 약 4.2초로 통일)로 자동 조절. 사용자가 휠·터치·스크롤 키·스크롤바 드래그·체험판 조작·메뉴 이동을 하면 즉시 멈추고 오른쪽 아래(`.autoscroll.glass`)에 **`▶ 자동 스크롤`** / **`Auto-scroll`** 버튼이 나타난다(누르면 현재 위치에서 재개, 맨 아래면 처음부터; `prefers-reduced-motion`이면 자동 시작 없이 버튼만 표시).
- **배포: `cd site && vercel deploy --prod --yes`** (자동 배포 아님 — 사이트를 고치면 직접 실행). `site/.vercel`(프로젝트 연결)·`site/.env.local`(Vercel 이 만든 OIDC 토큰 — **비밀, 커밋·업로드 금지**)은 `site/.gitignore`·`site/.vercelignore`로 제외. GitHub Pages 는 2026-12-07 에 껐다(워크플로 삭제, Pages 비활성화).
- **이 페이지에서 직접 움직이는 Aide (`site/aide-web.js`, 2026-12-07~)**: 첫 화면 오른쪽 `.try` 카드(⌥ 키캡 `#aideKey` + 예시 칩 `#aideChips` + 입력칸 `#aideForm`)와 화면 아래 가운데 고정 `#aideDock`(말풍선 `#aideBubble` + 아이콘 `#aideIcon`, 첫 화면을 벗어나면 "⌥ 길게 눌러 이 페이지에 물어보기"로 남음). 키보드 ⌥ 를 **0.25초 넘게** 누르면(그 전엔 마이크도 안 건드림, ⌥+다른 키면 취소) 브라우저 음성 인식(`webkitSpeechRecognition`, ko-KR/en-US)으로 듣고, 떼면 `ask()`. 키캡·아이콘 길게 누르기도 같음(휴대폰). 음성 인식이 없거나 권한이 없으면 글로 묻게 안내.
  - `ask()`: 낱말 매칭(`INTENTS`, 위에서부터 첫 일치) → 실제 페이지에서 `go()`(부드러운 스크롤 후 멈출 때까지 기다림) · `point()`(가짜 커서 `#aideCursor` 이동) · `press()`(물결 + 진짜 `click()`) · `draw()`(손그림 동그라미, 가로가 길면 둥근 네모) · `number()`(빨간 번호) → 답을 한 글자씩. 그림(`#aideMarks`, 고정 층)은 매 프레임 요소 위치를 따라가서 스크롤해도 제자리. 할 수 있는 것: 다운로드 버튼·설치 단계·FAQ 펼치기(무료/인텔/업데이트/그래도 열기)·Siri 비교·권한과 안전·필요한 것·설정 도우미 그림·예시 데모 틀기·여섯 가지 기능·만든 사람·요약(번호 3개)·맨 위로·언어 바꾸기(실제로 버튼 누름)·인사. GitHub 열기는 **먼저 묻고**(`pending`, 말풍선의 열기/아니요 버튼이나 "응/아니") 새 탭. 모르는 말 → "이 페이지 안에서만" + 예시 칩 3개. Esc = 멈추고 그림 지움. 새 질문마다 그림 지움.
  - 새 명령은 `INTENTS` 에 `{ k: [낱말…], async run() { …; return T(한, 영) } }` 하나. 낱말은 소문자·공백·문장부호를 뺀 질문에 부분 일치(짧은 영어 낱말은 다른 단어에 섞이니 조심).
  - 배경은 CSS `.aurora`(빛 4개)만.
- **할 수 있는 일 = HTML-in-Canvas 설명 애니메이션 (`site/story-canvas.js`, 2026-12-07~)**: Chrome 157+ 의 `<canvas content="drawable">` + 자식마다 `drawable` + 2D `ctx.drawElementImage(el, sx,sy,sw,sh, dx,dy,dw,dh, {preserveElementGeometry:true})` 를 `paint` 이벤트 안에서 호출(`canvas.requestPaint()` 를 rAF 마다, 섹션 근처일 때만). **진짜 HTML**(장면 글 6개 — `.chap` 내용을 복사해서 언어 전환도 그대로, 맥 메일 화면 모형, ⌥ 키캡, 말풍선 6개, AI 이름 3개, 안내 글)을 캔버스 안에 두고 **가로 띠로 잘라** 그려서 글자가 띠마다 시간차로 생기고(`appear`), 다음 장면에서 흩어지고, 말풍선은 한 글자씩 DOM 을 바꿔 쓰이고, AI 이름은 Claude→Codex→Antigravity 로 바뀐다. 마우스 근처 **제목(h2)과 AI 이름 띠만** 물처럼 밀림(`wobble`, `strips(…, wob)` 구간; 테두리 있는 상자는 띠가 어긋나면 선이 끊겨 보여서 안 흔듦). 다 멈춰 있으면 띠로 자르지 않고 통째로 한 번에 그림. 누르면 물결은 사용자 요청으로 삭제. **캔버스 안 요소의 바깥 CSS 그림자(box-shadow 바깥쪽)는 네모로 잘려 그려진다** → 메일 화면 그림자·눌린 ⌥ 빛은 캔버스에 직접 그림, ⌥ 키 두께는 `border-bottom`. 캔버스 그림: 메뉴바 Aide 빛, 2번 장면 훑는 빛, 커서(답장칸 → 보내기 → 톱니바퀴), 손그림 동그라미, 진행 점. 스크롤 = 진행(`BAND` 3.3 화면/장면, sticky `.hic-pin`; 진행도는 `smoothProg()` 로 dt×2 속도로 따라감, 3장면 넘게 점프하면 바로). 지원 감지: `canvas.setAttribute("content","drawable"); canvas.content === "drawable"` + `drawElementImage` 존재. **안 되면(Safari·Firefox·옛 Chrome) 또는 움직임 줄이기면 아무것도 안 하고 여섯 칸 카드(`.story-pin .chaps`)가 그대로** — 켜지면 `html.hic-on` 이 카드를 숨김. 이 페이지 Aide 의 "뭘 할 수 있어?"는 켜져 있으면 `aideStory.top(4)`(5번 장면)으로 스크롤.
- 다운로드 버튼은 브라우저에서 `api.github.com/repos/whrjsgnl03/Aide/releases/latest`를 읽어 `Aide.dmg` 주소·버전·크기를 채운다 → **새 Release를 올리면 사이트는 고칠 필요 없음.** Release가 없으면 "곧 공개"로 저장소를 가리킨다. DMG(370MB+)는 Pages 파일 한도(100MB) 때문에 사이트에 넣지 않는다.
- 디자인(2026-12-07~): **검은 바탕 + 리퀴드 글래스**. 뒤에 물방울 색(청록·보라·분홍+파랑) 빛 4개가 천천히 떠다니고(`.aurora`, 고정 배경), 섹션마다 큰 유리판(`.glass.panel`: `backdrop-filter: blur+saturate`, 빛 받는 테두리 `::before`, 마우스 따라가는 반사광 `::after` + `--mx/--my`). Chromium 에서만 메뉴 막대·버튼·안내줄에 SVG 굴절 필터(`.lq` → `backdrop-filter: url(#liquid)`; 사파리·파이어폭스는 이 값을 못 읽어 블러가 통째로 빠지므로 JS로 Chromium 일 때만 붙인다). ⚠ `body`에 배경색을 주면 뒤의 빛 층(z-index 음수)을 덮는다 — 검정은 `html`에만.
- **"이렇게 시켜요" 데모는 2026-12-07 삭제**(사용자: "이제 의미가 없어" — 설명 애니메이션과 이 페이지 Aide 가 대신함). 옛 `site/demo.js` 는 git 기록에.
- 리뷰 반영(2026-12-07): 이야기 6장면으로 축소(`ORDER` 와 `.chap` 개수가 같아야 이야기가 켜진다), 비교 섹션 `#compare`(Siri / AI 챗봇 앱 / Aide), "권한과 안전"(권한별 이유·먼저 묻기·Esc·서명 상태), Release 없으면 버튼이 "GitHub에서 출시 알림 받기 · Watch › Releases" + 설치 섹션 위 "출시되면 이렇게 설치해요" 배지(`#prerelease`), 공유 미리보기 `assets/og.png`(1200×630, puppeteer 로 첫 화면 캡처) 절대 주소 + `twitter:card`, 작은 글씨 대비 올림(`--soft` .76, `--faint` .58), 움직임 줄이기면 3D 이야기 대신 글 목록(이야기 3D CSS 는 `.story-3d` 클래스에만), 코어 4개 이하 기기는 구슬 4200개.
- **설치 안내 = HTML-in-Canvas 애니메이션 (`site/install-canvas.js`, 2026-12-07~)**: `#install` 안에 sticky 캔버스(`.hic-cv`), 단계당 화면 높이 2.9배 스크롤(`BAND`), 진행도 dt×2 로 따라감. 왼쪽: 머리글(출시 전 배지·제목·설명을 설치 패널에서 복사, 2.5초 뒤 한 번 더 — Release 확인이 늦게 끝나서) + 네 단계 목록(지금 단계만 밝게·오른쪽으로 10px·보라 막대). 오른쪽: 단계마다 진짜 HTML 맥 화면 — ① GitHub Releases(커서가 Aide.dmg 누름 → 받기 알림 막대가 374MB 까지) ② DMG 창(Aide 아이콘이 화살표 지나 Applications 로 날아감, 폴더 밝아짐) ③ 시스템 설정 개인정보 보호 및 보안(커서가 "그래도 열기" 누름) ④ 설정 도우미 그림(`setup-ko/en.png`) + 아래 진행 막대가 끝까지 차면 초록. 좁은 화면은 목록 대신 지금 단계 글 하나를 장면 아래에. 안 되면 원래 설치 패널(`html.hic-install-on` 이 숨김). 이 페이지 Aide 의 "설치 어떻게 해?"·"설정 도우미"는 `aideInstall.top(i)` 로 스크롤.
- **폰 앱 소개 애니메이션 (`site/phone-anim.js`, 2026-12-14~)**: `#android` 바로 위 `#phone` 섹션(메뉴 "폰 앱"). **HTML-in-Canvas 가 아니라 보통 HTML + CSS** 라 사파리·파이어폭스에서도 돈다(움직임 줄이기면 섹션을 숨기고 메뉴 링크를 `#android` 로). 무대 700×500 을 화면에 맞춰 `scale`. 왼쪽 글 + 오른쪽 폰 ↔ 중계 서버 ↔ 집 맥(점선 SVG 길, 자물쇠 달린 암호문 알약이 길을 따라 이동 `getPointAtLength`). 5장면: ① QR 찍기(맥 설정 QR·폰 뷰파인더 → 연결됨, 선이 켜짐) ② 폰에서 한 글자씩 입력 → 보냄 ③ 암호문이 중계를 지남(중계 "내용은 못 봐요" 분홍 강조) → 맥 도착 ④ 맥: 에이전트 커서 → 파일 › PDF로 내보내기 → 막대 → "보냈어요" ⑤ 맥 → 폰 돌아옴, 알림 "작업이 끝났어요" → 답·PDF 파일·맥 화면. `BAND=2.9`, dt×2, `html.ph-on`, `window.aidePhone.{relang,top}`, auto-scroll `0.685H`/s, 이 페이지 Aide "폰/안드로이드/apk…" 질문이 1장면으로. 장면 상태는 진행도로 매 프레임 계산(되감기 됨).
- 한국어/English: 한국어는 HTML에, 영어는 스크립트의 `EN` 표에 (`data-t` 키). **글을 고치면 두 언어 다.** 설정 도우미 그림은 `--render-setup site/assets/setup-ko.png ko`/`en`으로 다시 만든다.
- 확인 방법: `cd site && python3 -m http.server 8765` + **puppeteer-core**(설치된 Chrome)로 스크롤·`window.aideWeb.ask("…")`·칩 누르기까지 시험(스크래치에 `npm i puppeteer-core`). 단순 캡처는 headless Chrome `--screenshot`(**`--disable-gpu` 필수** — 없으면 캔버스가 비어 찍힌다. 창 높이를 아주 크게(2000+) 잡아도 물방울이 안 찍힐 때가 있다). ⚠ headless 에선 `requestAnimationFrame`이 안 돌아 물방울이 정지 화면으로 찍히고, iframe 안 캔버스는 비어 보인다(실제 브라우저 문제 아님). 그래서 첫 장면을 바로 그리게 해 두었다.

### 8.12 루틴 · 예약 · 선택한 글/파일 · 최근 한 일 (2026-12-07~)
- **AI 도구로 저장**: `aide-chrome` MCP 도우미(`Aide --chrome-mcp`)가 Chrome 도구와 함께 `aide_routine`(save/list/delete), `aide_schedule`(add/list/cancel)도 내놓는다(`ChromeMCP.allTools`). 이 둘은 Chrome·통로를 거치지 않고 **도우미가 바로 파일을 고친다** — `~/Library/Application Support/Aide/routines.json`, `schedules.json`(개발용은 `-dev.json`). 시간 계산·말 이해는 AI 가 하므로 질문 머리에 `[지금 시각: …]`을 붙인다(`PromptBuilder.userTurn(now:)`). 시스템 지시문에 언제 쓰는지 한 줄씩(한/영 둘 다).
- **루틴 실행은 앱이 직접**: `SessionController.send` 가 말을 `Routines.match` 로 확인 — 루틴 이름 + "해 줘/실행/돌려/루틴/을·를/run…" 만 있으면 저장된 요청(`Routines.prompt`)을 보내고, 화면에는 사용자가 한 말이 보인다. 다른 말이 섞이면("아침 정리 어떻게 해?") 안 맞음. 메뉴 › 루틴 › 지금 실행/지우기.
- **예약 실행**: `AppDelegate.checkSchedules` 10초마다 파일을 읽음. 사용자가 듣기·답 받기·읽기 중이거나 텍스트 창에 키보드가 있으면 다음 확인으로 미룸. `remind` = Glass 소리 + 말풍선 `⏰ …` + 읽기, `task` = `session.runInstruction`(음성 턴처럼 답을 읽음). 반복(daily/weekdays/weekly)은 다음 시각으로 옮기고, 놓친 `task` 는 3시간 넘게 늦으면 안 함(알림은 "늦은 알림"으로라도). 한 번에 하나씩. 맥이 켜져 있고 Aide 가 실행 중일 때만. 메뉴 › 예약 › 취소.
- **선택한 글·파일**: `ScreenGrab.start` 가 스크린샷과 함께 `SelectionReader.read` — 맨 앞 앱의 초점 요소 `kAXSelectedTextAttribute`(손쉬운 사용 API, 클립보드·키보드 안 건드림, 0.3초 제한), Finder 면 `osascript` 로 선택 항목 경로(1.5초 제한, 처음 한 번 "Finder 제어" 허락 창 — Info.plist `NSAppleEventsUsageDescription`). `take` 가 `(URL?, SelectionContext?)` 를 넘기고 질문 머리에 `[사용자가 선택해 둔 글]`(6000자까지) / `[Finder 에서 선택한 파일]`(20개까지). 관계없으면 무시하라고 지시문에 있음.
- **최근 한 일**: 백엔드 파서가 도구 입력을 짧게 요약해 `.toolUse(name:detail:)` 로 넘김(Claude `input`, Codex `arguments`·`commandExecution`·`fileChange`, AGY `parameters`). `ActionLog.isAction` = 바꾸는 도구만(cua 클릭·입력, chrome_click/type, Bash/Write/Edit, AGY run_command/write…; 읽기·보기·스크롤·aide_* 제외; Codex 셸 명령이 읽기만이면 `Read`). 그런 턴이 끝나면(멈춤·오류 포함) `actions.json` 에 40개까지. 메뉴 › 최근 한 일 › 각 항목 › **되돌리기 (AI 에게 부탁)** = `ActionLog.undoPrompt` 를 AI 에 보냄(진짜 되돌리기 기능이 아니라 AI 가 할 수 있는 만큼 — 보낸 메일 등은 못 한다고 말하게 함). 말로 "방금 거 되돌려 줘"도 대화가 이어져 있어 된다.

### 8.13 메인 창 (2026-12-07~)
- `Sources/Aide/MainWindow.swift`. 여는 법: 메뉴 맨 위 **Aide 열기…(⌘O)** / **설정…(⌘,)**, Finder·Spotlight 로 Aide 를 다시 열 때(`applicationShouldHandleReopen`). 창이 떠 있는 동안만 `.regular`(Dock·⌘Tab 에 보임), 닫으면 `.accessory` 로 돌아간다. 크기·자리 기억(`AideMainWindow`).
- 디자인: 항상 다크, 검정 + 물방울 색 빛 4개(`Aurora`, 웹사이트 `.aurora` 와 같은 색) + 유리판(`.glass()`), 강조는 청록→보라→분홍 그라데이션(`Tone.flow`). 아이콘 카드 금지 — 이동은 글자 목록 + 왼쪽 그라데이션 막대. 왼쪽 위에 **진짜 물방울**(`OrbView`, 지금 AI 로고, 상태 따라 출렁임) + 상태 점.
- 화면: ① 대화 — 대화방 목록(진짜 로고) + 메시지 + 입력칸(Enter 보내기, 바쁠 땐 멈춤 버튼). 메인 창에서 물으면 스크린샷 없이 `submitTyped`. 메인 창이 앞에 있으면 아래 말풍선은 안 띄움(`refreshBubble`, 알림·듣기는 예외) ② 루틴·예약 — 목록·실행·지우기, **직접 만들기/직접 예약** 폼(시각만 고르고 지났으면 내일) ③ 한 일 — 시간순 타임라인 + 되돌리기 ④ 설정 — AI(로고 선택·모델·생각 수준·도구), 목소리(읽기·목소리 고르기=미리 듣기·API 키), 호출어·언어, 연결·권한(상태 점 + 열기/설치), 업데이트. 메뉴바 메뉴의 설정은 그대로 둠.
- **메뉴바 아이콘 켜고 끄기** (`AideSettings.showMenuBarIcon`, 기본 켜짐): 메인 창 › 설정 › 부르는 법 의 스위치, 또는 메뉴 › "메뉴바에서 숨기기"(누르면 숨기고 메인 창 설정을 바로 연다). 끄면 `statusItem.isVisible = false` + 활성화 정책 `.regular`(Dock 에 보임) — 켤 때부터(`main.swift`) 그렇게 시작하고, 메인 창을 닫아도 `.accessory` 로 안 돌아간다. Dock 아이콘 누르기 = `applicationShouldHandleReopen` → 메인 창. ⌥·⌥⌘·호출어는 아이콘과 상관없이 그대로 된다.
- `MainModel` 이 1.5초마다 파일·상태를 다시 읽는다(창 열린 동안만).
- 모양 확인: `.build/debug/Aide --render-main out.png [chat|auto|activity|settings] [ko|en] [--sample]` — 화면 밖 창을 찍는다(사용자 화면에 안 뜸, 포커스 안 뺏음). `--sample` 은 루틴·예약·한 일 예시를 메모리에만 넣는다(**진짜 파일을 건드리지 말 것** — 설치된 Aide 가 읽는다). 끝나면 `defaults delete Aide appLanguage`.

### 8.14 폰 원격 — 안드로이드 앱 + 중계 서버 (2026-12-12~)
- **왜**: 밖에서 집 맥의 Aide 를 폰으로 부리기. 설계 `docs/superpowers/specs/2026-12-11-aide-mobile-remote-design.md`, 계획 `docs/superpowers/plans/2026-12-11-aide-mobile-remote.md`. 원칙: 끝까지 암호화, QR 한 번, 로그인 없음.
- **구조**: `[폰 앱] ⇄ wss ⇄ [중계 aide-relay.aide-remote.workers.dev (Durable Object 방 하나 = 짝 하나)] ⇄ wss ⇄ [맥 RemoteBridge → SessionController]`. 중계는 암호문만 넘긴다(+ presence·fcm·notify 같은 평문 제어 글).
- **암호**: QR `aide://pair?k=<32바이트 비밀>&r=<중계 주소>` → HKDF-SHA256(salt "aide-remote-v1", info room/mac/phone/key) → 방 id·맥 토큰·폰 토큰·AES-GCM 열쇠. 프레임 `[보낸 쪽 1][순번 BE 8][nonce 12][암호문+태그]`, 앞 9바이트는 AAD. 순번은 연결마다 `ms<<10` 부터 + 되풀이 막기(`RemoteReplayGuard`). 메시지 JSON 은 `"t"` 로 구분, 키 정렬(스위프트·코틀린 바이트까지 같게 — 공용 벡터 `Tests/AideCoreTests/Fixtures/remote-vectors.json`). 파일은 180KB 조각, 한 프레임 256KB, 파일 하나 100MB 까지.
- **중계**: 첫 접속 토큰을 해시로 기억(TOFU), 같은 역할이 새로 붙으면 옛 연결을 4000 으로 끊음, 짝이 붙거나 떨어지면 presence 를 상대에게 밀어 줌. 맥이 `notify` 를 보냈는데 폰이 안 붙어 있으면 FCM 푸시("Aide · 작업이 끝났어요"). 비밀 `FCM_SERVICE_ACCOUNT`(wrangler secret, 원본 `~/.aide-android/fcm-service-account.json` 0600 — **커밋·출력 금지**). 배포: `cd relay && npx wrangler deploy`. workers.dev 이름은 이메일이 안 드러나게 `aide-remote` 로 바꿨다(2026-12-13).
- **맥**: `RemoteBridge` — URLSessionWebSocketTask, 25초 핑, 끊기면 점점 늘려 다시, 네트워크·잠 깨기 감지. hello 받으면 대화 기록 + 맥 상태 + 못 받은 것(outbox) 다시 보냄. 폰 질문은 `session.submitRemote`(바쁘면 busy), **폰 턴은 맥에서 소리·말풍선 없음**(`silentTurn`). 화면 사진 JPEG 0.7·긴 변 2000px. AI 도구 `aide_send_to_phone`(aide-chrome 도우미 안) → 파일 보내기. 짝 정보는 키체인 `aide-remote`(개발용 `aide-remote-dev`) 계정 `pairing`, `/usr/bin/security` 로만. 개발 훅: `AIDE_RELAY=ws://127.0.0.1:8787`(로컬 `npx wrangler dev`), `AIDE_REMOTE_PAIR=1`(짝짓기 QR 을 stdout 에만 — 로그에 남기지 말 것).
- **⚠ AGY**: 도구를 실행 인자로 못 받아 전역 설정이 **설치된 Aide** 를 가리킨다 → `aide_send_to_phone` 은 이 기능이 든 정식 Aide 를 설치해야 AGY 에 보인다(개발 시험은 Claude 로).
- **안드로이드** (`android/`, 패키지 `app.aide.mobile`, minSdk 29·targetSdk 37, AGP 9.5.1·Kotlin 2.2.10·Compose): `protocol/`(Pairing·Crypto·Chunker·Message), `net/RelayClient`(OkHttp), `data/RemoteRepository`(연결 상태·대화·파일 받기·ack), `data/SecretStore`(Keystore AES-GCM), `ui/`(음성 화면·채팅·QR 스캔 CameraX+ML Kit·잠금 BiometricPrompt·`T(한, 영)`), `push/`(FCM), `update/UpdateChecker`(Release 의 `Aide-android-<버전>.apk`). 앱이 앞에 있을 때만 연결, 밖에선 푸시가 깨움. 개발용 딥링크 `aide://pair?…`(debug 빌드만, 카메라 없이 에뮬레이터 짝짓기).
- **푸시 설정**: `android/app/google-services.json`(Firebase 프로젝트 `aide-a262b`, git 무시)이 있으면 Gradle 이 값을 BuildConfig 로 넣고 `Push.init` 이 Firebase 를 직접 켠다. **google-services 플러그인은 안 쓴다**(파일 없으면 빌드가 깨져서) — 없으면 푸시만 꺼진 앱.
- **빌드·시험**: `JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`, `cd android && ./gradlew :app:testDebugUnitTest`(17개) / `:app:connectedDebugAndroidTest`(5개, 에뮬레이터 `Pixel_4` 를 `-no-window` 로). 중계 `cd relay && npx vitest run`(9개). 가짜 폰 `node relay/test/phone-stub.mjs "<QR>" "질문" [screenshot|file-ask]`(첫 글자 시간·왕복 시간 출력). 정식 APK: `scripts/release-android.sh`(서명 키 `~/.aide-android/`, 처음 실행 때 만듦 — **잃으면 업데이트 불가, 백업**), `--upload` 는 시킬 때만(지금 맥 Release 에 APK 를 붙임 — 따로 Release 를 만들면 맥 자동 업데이트의 latest 가 바뀌어 안 됨).

### 8.15 윈도우·리눅스판 (2026-12-14~, 진행 중)
- 계획: `docs/superpowers/plans/2026-12-14-windows-linux.md` (Swift 두뇌 AideCore + OS 별 껍데기, **윈도우 먼저** — 사용자 결정).
- **0단계 끝**: AideCore 와 시험 361개가 윈도우·리눅스에서 통과 (`.github/workflows/core.yml`, AideCore·시험·Package.swift 를 바꿔 main 에 올리면 자동으로 돔).
- `Package.swift` 는 `#if os(macOS)` 로 둘로 나뉨: 맥은 예전 그대로(외부 패키지 없음), 그 밖은 AideCore + 시험 + `swift-crypto`(CryptoKit 대신 `import Crypto`).
- AideCore 에서 OS 차이를 다루는 곳: `Portability.swift`(Combine 없는 OS 용 `ObservableObject`/`@Published` 대역 — 값만, 변화 알림 없음 / `secureRandomBytes` / `isAbsolutePath` 윈도우 `C:/`·`\\서버`), `AidePaths.support`(맥 Application Support, 윈도우 `%APPDATA%\Aide`, 리눅스 `$XDG_DATA_HOME/Aide`), 네트워크 쓰는 파일은 `#if canImport(FoundationNetworking)`. **AideCore 에 맥 전용 API(Security·AppKit·SecRandom·`/tmp` 고정 경로 등)를 새로 넣지 말 것 — CI 가 깨진다.**
- `AIDE_LANG=ko|en` 환경변수가 OS 언어보다 앞선다(CI 는 ko). 영어 맥에서 `swift test` 하려면 `AIDE_LANG=ko swift test`.
- 맥에서만 도는 시험: `Tests/AideCoreTests/Platform.swift` 의 `isMac` (유닉스 경로 프로세스·메인 런루프) — 1단계에서 OS 별로.
- CI 함정: 리눅스는 호스트에 툴체인을 깔면 libxml2 가 안 맞아 `swift:6.3-noble` 컨테이너, 윈도우는 Swift 6.4 + `-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH`(최신 MSVC STL 이 Clang 22 요구), 시험 재료는 `.gitattributes` 로 LF 고정(윈도우 CRLF 면 `"\r\n"` 이 글자 하나라 줄 나누기가 안 됨).
- **1단계(글로 묻기판) 동작함** — 진짜 윈도우(GitHub Actions)에서 설치 파일 만들고 켜서 질문 → 답이 창에 옴까지 확인. 사용자 결정: 윈도우 PC 시험은 귀찮다 → **CI 로 확인**, 서명 인증서는 **안 삼**(처음 실행 때 경고).
  - 구조: `[desktop/ Electron 창] ⇄ 표준입출력 JSON 한 줄 ⇄ [aide-core.exe (Sources/aide-core) → CoreServer → SessionController → CLI]`. 메시지 모양은 폰 원격과 같음(`RemoteMessage`): 창→ `hello`/`ask`/`stop`/`new`, ←창 `history`/`status`/`delta`(지금까지 답 전체)/`done`/`error`/`busy`. 폰 안내 줄(`remoteLine`)은 안 붙임(`submitRemote(fromPhone: false)`), 멈춤 문구 "멈췄어요."(맥에서 X).
  - **Tauri 대신 Electron**(계획과 다름): 이 맥에 Rust 가 없어 Tauri 는 CI 로만 확인 가능 → Electron 은 창 로직을 node 로 시험 가능. 설치 파일 143MB.
  - `desktop/`: `main.js`(트레이: AI 고르기·새 대화·로그인 때 켜기·끝내기 / 단축키 `Alt+Space` / 창은 마우스 있는 화면 아래 가운데, 항상 위, 닫기=숨김 / aide-core 죽으면 5번까지 다시 / AI 바꾸면 aide-core 를 `AIDE_PROVIDER` 로 다시 띄움), `core.js`(프로세스·줄 나누기), `settings.js`, `ui/state.js`(화면 상태, 시험됨), `ui/app.js`·`style.css`(맥 메인 창과 같은 검정+청록·보라·분홍). 시험 `cd desktop && npm test`(12개). 개발 훅: `AIDE_SHELL_SHOT=png AIDE_SHELL_ASK=질문 AIDE_USER_DATA=폴더` → 포커스 없이 창 띄워 묻고 찍고 끝냄.
  - aide-core 환경변수: `AIDE_PROVIDER`, `AIDE_STORE`(대화 파일), `AIDE_LANG`. 맥에서 시험하면 `conversations-core.json`(맥 앱 대화와 안 섞임).
  - CI `.github/workflows/windows-app.yml`: aide-core 릴리스 빌드 → Swift 런타임 DLL 36개(79MB, `Get-Command swiftCore.dll` 폴더) 모음 → **깨끗한 PATH 에서 hello 응답 확인** → `npm test` → `electron-builder --win nsis` → 실제로 켜서 "안녕" 묻고 창 찍기 → 아티팩트 `aide-windows`(설치 파일 + `aide-window.png`). 받기: `gh run download <id> -n aide-windows`.
  - **윈도우 함정(실제로 겪음)**: ① `setvbuf(stdout, nil, _IOLBF, 0)` → 윈도우 CRT 가 잘못된 인자로 보고 즉시 종료(0xC0000409) — 줄마다 `fflush` ② `FileManager.isExecutableFile` 이 없는 `.cmd` 에도 true → `ExecutableLocator.runnable`(윈도우는 파일 존재로) ③ CLI 찾기: PATH 키가 `Path`, 구분자 `;`, 모든 폴더에서 `.exe` 먼저 그다음 `.cmd`(npm), 사용자 폴더 `.local\bin`·`AppData\Roaming\npm`·`.bun\bin` ④ `.cmd` 실행은 Foundation `Process` 로 됨(CI 확인), 출력 `\r` 은 `LineProcess` 가 뗌 ⑤ `dispatchMain()` 은 메인 스레드를 없애 `MainActor.assumeIsolated` 가 죽음 → `RunLoop.main.run()` ⑥ objdump 로 DLL 점검 시 `api-ms-win-*` 는 가상 DLL(빠진 것 아님).
  - 이 맥에서 Electron 을 직접 켜 보지는 못함: npm 이 설치 스크립트를 막아 Electron 본체가 안 받아졌고, 직접 받는 것은 권한 확인에서 막힘. 창 모양은 브라우저 + 가짜 다리로 확인.
- **2단계(화면 조작) 동작함** — `desktop/win-tools/` C#(.NET Framework 4.8, 윈도우 10/11 기본 내장이라 설치 필요 없음) MCP 서버 `aide-win.exe`. 맥 `aide-mac` 과 같은 생각: UI 자동화(접근성) 트리 읽기 → 요소 번호로 조작.
  - 도구 13개: `win_apps`(launch), `win_windows`, `win_read`(snapshot_id + e1…, interactive/full, find), `win_press`(Invoke→Toggle→Select→Expand 순), `win_set_value`(ValuePattern, 한글), `win_scroll`(ScrollPattern, 없으면 휠), `win_window`, `win_batch`(30단계), `win_click`/`win_type`(SendInput 유니코드)/`win_hotkey`(폴백, `dwExtraInfo`=0x41494445 "AIDE" 표시), `win_screenshot`(PrintWindow, PNG), `win_clipboard`. 좌표는 실제 화면 픽셀(Per-Monitor DPI aware).
  - 연결: `WindowsTools.helperPath`(aide-core.exe 옆 `aide-win.exe` 또는 `AIDE_WIN_MCP`) → Claude `--mcp-config` 의 `aide-win`, Codex `-c mcp_servers.aide-win.command='경로'`(**작은따옴표 TOML 리터럴 — `\` 가 이스케이프로 읽히지 않게**), AGY 전역 설정 병합(`AgyMCPConfigMerger.merge(winExecutable:)`, 아직 윈도우 쪽에서 부르는 곳 없음). 맥에선 helperPath 가 nil 이라 동작 그대로.
  - 지시문: `PromptBuilder.systemPrompt(lang:windows:)` — 윈도우용은 aide-win·PowerShell·Ctrl+Z, 그리기·Chrome 확장·Finder·루틴 안내 없음(윈도우에 아직 없는 기능). 질문 머리는 `[기본 작업 대상 창: pid, hwnd …]`. 맥 지시문을 확인하는 옛 시험 12개는 `.enabled(if: isMac)`.
  - 대상 창: 창이 앞으로 오기 전에 `desktop/target.js` 가 `aide-win.exe --foreground <Aide pid>` 로 사용자가 보던 창을 알아 두고, 묻기에 `target:{app,title,pid,hwnd}` 로 붙임 → `CoreServer` → `submitRemote(frontApp:windowTitle:pid:windowId:)`.
  - 시험: `desktop/win-tools/test/e2e.mjs` + `form.ps1`(WinForms 시험 창) — CI 에서 진짜 창으로 18단계(읽기 0.9초·한글 넣기·버튼·체크·배치·스크롤·클립보드·사진·창 옮기기·foreground·메모장 열고 닫기·Alt+F4) 전부 통과(run 49238253649). 이 맥엔 .NET 이 없어 C# 은 CI 로만 빌드됨 — `desktop/.gitignore` 가 `win-tools/bin|obj|out` 무시, electron `files` 에 새 js 를 넣는 것 잊지 말 것(`target.js` 빠지면 설치본이 켜지자마자 죽음).
- **3단계(맥과 같게 — 진행 중)**: 루틴·예약·한 일·대화방·설정을 윈도우에도.
  - 두뇌(`CoreServer`): 창→ `rooms`/`room{id}`/`delete{id}`/`provider{provider}`(그 AI 의 최근 방, 없으면 새 방 — 두뇌를 다시 띄우지 않음), `lists`, `tool{name,args}`(aide_routine/aide_schedule 를 창 폼이 직접), `run{id, routine|undo|prompt+shown}`, `config`, `set{key: model|effort|path|fullTools, value}`. ←창 `rooms`, `lists`(예약 시각은 ISO8601 + `when` 글), `toolResult`, `config`(models·efforts·찾은 CLI 경로 `found`), `turn{id,text}`(두뇌가 시작한 턴 — 예약 task·루틴·되돌리기), `remind{text,late}`. 10초마다 `tick()` = 맥 `checkSchedules` 와 같은 규칙. 작업 기록 `actions.json`. 파일은 `%APPDATA%\Aide`.
  - AI 가 루틴·예약을 저장하는 도구: `aide-core --tools-mcp`(서버 이름 `aide-tools`, 윈도우·리눅스에서만 `WindowsTools.toolsServerPath`) → Claude·Codex 에 붙음. 윈도우 지시문에도 루틴·예약 줄.
  - CLI 를 못 찾을 때 문구: 맥 밖에선 "Aide 설정 › AI 에서 프로그램 경로"(`BackendFactory.notFoundMessage`).
  - 창(`desktop/`): 빠른 대화 창(`ui/index.html`, Alt+Space) + **메인 창**(`ui/home.html|js|css`: 대화방 목록·대화 / 루틴·예약 폼 / 한 일 타임라인·되돌리기 부탁 / 설정 AI·모델·생각 수준·도구·경로·단축키·로그인 때 켜기·언어). 트레이 › Aide 열기·설정, 트레이 두 번 클릭, 처음 켤 때 메인 창. 두 창이 같은 대화를 받는다(`broadcast`). 예약 알림은 윈도우 알림 + 빠른 창(포커스 없이). 창→두뇌 명령은 `bridge.js` 가 아는 것만 통과(시험 있음). 시험 훅 `AIDE_SHELL_HOME=chat|auto|activity|settings` 이면 메인 창을 찍음(CI 가 세 장).
  - 모양 확인: 이 맥엔 Electron 이 없어 headless Chrome + 가짜 `window.aide` 로 네 화면을 찍어 봄.
- **3단계 나머지 (2026-12-14, 맥과 같게)** — 창 쪽 시험 `cd desktop && npm test`(55개).
  - **말하기**: whisper.cpp **BLAS판** `whisper-server.exe`(릴리스 b5907 `whisper-blas-bin-x64.zip`, 모델 `ggml-small-q8_0` → `ggml-model.bin`)를 127.0.0.1 에 계속 켜 두고 POST `/inference`(`stt.js`, `-bs 1 -bo 1 -nt -fa -ac 768`). `-ac 768` 은 오디오 15초 창이라 14.5초 넘는 녹음은 `splitWav` 가 조용한 곳에서 잘라 차례로 받아씀. 조합 비교는 `desktop/test/stt-bench.mjs`(CI 에서 돌릴 땐 임시 워크플로를 만들어 씀). 마이크는 창의 `getUserMedia` + 16kHz `AudioContext`, 읽기는 `speechSynthesis`. 말하기 키 감시는 `aide-win.exe --keys`(AI 가 보낸 입력은 `dwExtraInfo` 0x41494445 라 무시). CI 가짜 마이크 `AIDE_FAKE_MIC`(Chromium fake-device).
  - **그리기**: 두뇌가 `<draw>` 를 읽어 `{"t":"draw",target,clear,shapes}` 로 보냄. `find` 는 `aide-win.exe --ocr <Aide pid>`(Windows.Media.Ocr, Aide 창 안 글자 뺌, `Microsoft.Windows.SDK.Contracts`) → `ScreenText.find`(앞부분 다시 찾기·hint 가까운 것), 한 답 안 4초 재사용. 창: `drawctl.js`(투명 클릭 통과 화면층 + 720×474 그림판), Esc 로 지움. 지시문 `windowsDrawingGuide`.
  - **하이 에이드**: 창 `ui/segmenter.js`(적응형 소음 바닥 VAD, 0.85초 프리롤, 0.8초 침묵 끝) → whisper → 두뇌 `wake`(WakeWordMatcher) → `none|wakeup|ask`. 설정 `wake` 기본 꺼짐.
  - **자동 업데이트**: `updater.js` — GitHub Release 의 `Aide-Windows-Beta-<버전>.exe`(베타 뒤엔 `Aide-Windows-<버전>.exe` 도 받음), 크기 + sha256(GitHub `digest`) 확인, 끝낼 때 `/S` 조용히 설치 후 다시 켬. 설치본·윈도우에서만. CI 는 `VERSION` 을 package.json 버전으로.
  - **처음 설정 도우미**: 메인 창 `시작하기` — CLI 설치(공식 PowerShell 설치 명령을 보이는 창에서)·로그인·다시 확인(`envpath.js` 가 레지스트리 PATH 를 다시 읽고 두뇌 재시작), 마이크 시험, 하이 에이드, 브라우저 확장.
  - **캐릭터**: 음성 창 눈이 마우스를 봄(`gaze`), 올리면 `^ ^`, 누르면 물결.
  - **브라우저 확장(Chrome·Edge)**: 맥과 같은 확장(`Resources/ChromeExtension`)을 `%APPDATA%\Aide\ChromeExtension` 에 깔고(`extinstall.js`, `config.js` 에 포트·토큰·지문) 창이 127.0.0.1:47821 허브(`chromehub.js`, 작은 WebSocket 서버 + AI 용 POST `/call`)를 엶. 두뇌 `--tools-mcp` 가 `chrome_*` 도구를 내놓고 허브로 넘김(`BrowserHub.swift`). 토큰 `%APPDATA%\Aide\chrome-token`. 맥에선 허브를 안 켬(47821 은 맥 Aide 것).
  - **폰 연결**: 규칙은 두뇌 `RemoteLink`(맥 RemoteBridge 에서 네트워크만 뺀 것 — 암호·되풀이 막기·outbox·busy·푸시), WebSocket 은 창 `wsclient.js`(Authorization 머리) + `relay.js`(다시 붙기·핑). 짝 정보는 `safeStorage`(윈도우 DPAPI)로 `remote-pairing.bin`, 두뇌가 켜질 때마다 넘김. 비밀·암호문은 화면 창으로 안 보냄. 폰이 화면을 달라면 `desktopCapturer`. 설정 › 폰 연결(QR). 이 맥에서 배포된 중계 + 가짜 폰으로 화면 300KB·질문→답 확인.
- 남은 것: 진짜 AI 로그인된 윈도우에서 대화·조작·그리기(사용자 PC 필요), 리눅스(AT-SPI).

## 9. 보안·비밀 정보

- **키체인 접근은 `/usr/bin/security` CLI로만**. Security 프레임워크를 직접 쓰면 accessory 앱에서 비밀번호 창이 반복해서 뜬다.
- 사용자가 예전에 채팅에 Gemini 키를 붙여 넣은 적이 있다 → 교체(rotate)를 권했다. 키를 로그·커밋·외부 요청에 넣지 마라.
- CLI는 환경변수의 API 키를 지우고 **구독**으로 돌린다(`Environment.swift`). 새 환경변수를 추가할 때 이 원칙을 깨지 마라.
- Chrome 확장은 "모든 사이트 읽기·변경" 권한을 가진다 → 통로는 127.0.0.1 + 토큰으로만 연다. 포트를 외부에 열거나 토큰 확인을 빼지 마라.

---

## 10. 사용자 컴퓨터에 해 둔 변경 (Aide 바깥)

| 항목 | 상태 |
|---|---|
| `~/.gemini/config/mcp_config.json` | `aide-chrome` 항목 추가됨 (정식 Aide가 켜질 때 자동). `cua-computer-use` args는 원래대로 `["mcp"]` |
| `~/.claude.json`, `~/.codex/config.toml` | cua args 원래대로 `["mcp"]` (한때 `--grant existing-profile`을 넣었다가 되돌림) |
| 설정 백업 | `~/Developer/Aide/.config-backup-20261206-164918/` |
| CuaDriver.app | 사용자가 **전체 디스크 접근** 권한을 줌 (cua 브라우저 시도 때). 지금은 꼭 필요하지 않다 |
| 사용자 Chrome | 사용자가 `chrome://inspect/#remote-debugging`의 **원격 디버깅 허용**을 켰다. aide-chrome 에는 필요 없으니 꺼도 된다(보안상 끄는 걸 권장) |
| 예전 파이썬 로컬 음성 | `~/Library/Application Support/Aide/supertonic/venv`(169MB), `~/.cache/supertonic3`(385MB) — 내장 후 안 쓴다. 사용자 허락 없이 지우지 말 것 |
| 정리했던 것 | TEK_Damon 제거, Codex 관련 백그라운드 프로세스 정리 (Claude·AGY는 건드리지 않음) |

---

## 11. 지금까지의 교훈 (같은 실수 반복 금지)

- **"고쳤다"고 했는데 사용자가 옛 빌드를 쓰고 있었다** → 설치 후 항상 재시작하고 pid 확인.
- **AI가 스스로를 과하게 제한**(대상 창 변경 거부, 이미지 교체 전 확인)해서 사용자가 화를 냈다 → 프롬프트를 "묻지 말고 해라"로 완화했다. 다시 조이지 마라.
- 프롬프트 문자열에 따옴표를 넣다 깨진 적 있음 → raw string 유지.
- 대화 파일이 개발용 실행으로 오염됨 → 파일 분리(§7.3).
- 텍스트 창이 스스로 닫힘 → `restingPhase`로 해결.
- 매 빌드마다 macOS 권한 초기화 → 자체 서명 인증서.
- 화면 캡처에 창 뒤 배경이 안 찍힘 → `screencapture -R`로 창 영역만.
- 시험용 앱을 반복 실행하면서 foreground 동작으로 사용자의 Chrome을 여러 번 앞으로 띄운 적이 있다 → **반복 재시도 루프에 foreground 동작을 넣지 마라.**
- **재시작 시 `--chrome-mcp` 도우미까지 죽이지 마라**: `pgrep -f "Applications/Aide.app/Contents/MacOS/Aide"`는 CLI가 띄운 `--chrome-mcp` 프로세스도 잡는다 → 경로 끝이 `MacOS/Aide`인 본체 PID만 골라 종료한다 (§7.2).
- **Apple 온디바이스 `SFSpeechRecognizer`는 약 2초 침묵 뒤 `formattedString`을 새 문장으로 초기화한다**: 호출어 뒤 잠깐 쉬고 질문하면 앞의 `"하이에이드"`가 사라지므로, 호출 이후 접두사가 없어진 문장을 버리지 말고 새 세그먼트 질문으로 받아야 한다.
- **옛 DMG 볼륨이 마운트돼 있으면 새 DMG는 `/Volumes/Aide 1`로 붙는다.** `/Volumes/Aide/...`를 가정하고 새 플래그로 실행했다가 옛 앱이 통째로 켜진 적이 있다 → 시험 전 `/Volumes/Aide*`를 모두 떼고, 마운트 경로는 `hdiutil attach` 출력에서 읽어라.
- **`installTap` 은 Swift 로 못 잡는 ObjC 예외를 던진다**: 마이크가 바뀌는 순간(에어팟 연결·해제 등) 형식이 안 맞으면 `Failed to create tap due to format mismatch` → 앱이 통째로 죽었다(12-07 12:12·16:36). → `ObjCCatch` 타깃의 `AideTryObjC { … }` 로 감싼다(호출어: 1.5초 뒤 최대 5번 다시, ⌥ 듣기: '마이크 없음'으로). 새로 `installTap` 을 쓰면 꼭 감쌀 것. 호출어 탭은 `format: nil`.
- **블루투스 이어폰일 때 호출어 마이크** (`WakeWordListener` + `BuiltInMicCapture`, 설정 `AideSettings.earbudsWake` **기본 꺼짐** = 메인 창 › 설정 › "이어폰으로도 부르기"): 이어폰 마이크를 열면 이어폰이 통화(HFP) 모드로 바뀌어 음악 음질이 망가진다. 그래서 **다른 앱이 소리를 내는 중이면 내장 마이크, 3초 넘게 조용하면 이어폰 마이크**(멀리서도 부르기). 0.5초마다 `AudioDevicePicker.otherAppsPlayingAudio()`(macOS 14.2+ 프로세스별 `kAudioProcessPropertyIsRunningOutput`, Aide 자기 pid 는 뺌, 옛 macOS 는 항상 true) 로 확인, 듣는 중엔 안 바꿈. 내장 마이크는 **AVCaptureSession 으로 장치를 직접 연다** — 예전의 AVAudioEngine inputNode 에 `kAudioOutputUnitProperty_CurrentDevice` 를 넣는 방식은 갤럭시 Buds FE 에서 형식 불일치·`-10868`·'구성 변경 → 다시 연결' 무한 반복으로 실패해서 없앰. 설정을 끄면 항상 내장 마이크.
- **메뉴바 앱(LSUIElement)은 편집 메뉴가 없어 ⌘C/⌘V/⌘A 가 입력칸에서 안 먹는다**: macOS 는 이 단축키를 메인 메뉴의 편집 항목(copy:/paste:)으로 보낸다. → `EditKeys.installMainMenu()`(숨은 편집·윈도우 메뉴) + 떠 있는 패널 `BubbleNSPanel.performKeyEquivalent` 가 직접 `NSApp.sendAction`. 새 창·패널을 만들면 이걸 잊지 말 것.
- **물방울 안에 제스처(끌기 등)를 넣으면 바깥 `Button`이 눌리지 않는다**: 물방울을 끌어 옮기는 `DragGesture`를 넣은 뒤 "누르면 대화 창" 기능이 조용히 사라졌고 사용자가 나중에 발견했다 → 대화 창 열기는 `OrbView(onTap:)`에서 탭 제스처로 직접 부른다. 물방울 제스처를 고칠 때 누르면 대화 창이 열리는지 꼭 확인하라.
- **사용자가 "잘 작동해"라고 하면 시험을 멈춰라.** 확인용 화면 캡처를 반복하다 사용자가 짜증을 내며 중단시킨 적이 있다. 시각 확인이 꼭 필요하지 않으면 테스트 통과 + 짧은 보고로 끝낸다.
- **ObjC 예외가 SwiftUI 갱신 중에 빠져나가면 SwiftUI 내부 잠금(`_MovableLock`)이 안 풀려 앱 전체가 영원히 멈춘다** (12-13 ⌥ 멈춤: 메인 스레드가 `BubblePanel.layout → NSHostingView.cancelAsyncRendering → __psynch_mutexwait`, 잠금 주인 스레드는 없음, `HIE: … SOME_OTHER_THREAD_SWALLOWED_AT_LEAST_ONE_EXCEPTION` 스레드가 ⌥ 누른 그 순간 생김). TERM 도 안 먹어 KILL 해야 함. 그래서 앱이 켜질 때 `AideLogThrownExceptions` 로 **던져지는 모든 ObjC 예외를 `~/Library/Logs/Aide/exceptions.log`(개발용 `exceptions-dev.log`)에 호출 스택과 함께** 남긴다 — 다시 멈추면 여기부터 볼 것. 멈춘 앱은 `sample <pid> 2 -file …` 로 스택부터 떠 두고 끈다.
- **Aide 자기 자신을 뒤 스레드에서 접근성(AX)으로 읽지 마라.** 같은 프로세스에 AX 요청을 하면 AppKit·SwiftUI 코드가 부른 스레드에서 바로 돈다 → "main thread only" 예외가 삼켜지고 SwiftUI 잠금이 새서 앱이 영원히 멈춘다. 12-13 멈춤의 진짜 원인: 메인 창이 맨 앞일 때 ⌥/글로 묻기 → `ScreenGrab` 프리-스냅샷이 Aide 창을 뒤 스레드에서 읽음 (`exceptions.log` 에 `NSWindow geometry should only be modified on the main thread!` ← `MacAutomationEngine.readRawTree` ← `ScreenGrab.startPreSnapshot`). 대상 pid 는 `OwnProcess.externalTarget` 로 거른다. 재현은 Aide 창이 **진짜 맨 앞(활성)**이어야 해서, 창을 화면 밖에 조용히 띄우는 개발 훅으로는 안 났다.
- **AI 도구가 보내는 키·마우스에는 `SyntheticInput.tag` 를 붙이고(`CGEventSource.userData`), 단축키 감시(`HotkeyMonitor`)는 그 이벤트를 무시한다.** 안 붙이면 AI 가 누른 Esc 가 "사용자가 멈춤"으로 읽혀 AI 가 자기 작업을 끊는다(12-13 "(중단됨)" 연속). 새 이벤트 소스를 만들 땐 꼭 붙일 것.
- **메인 스레드에서 `Process.waitUntilExit` 금지.** 기다리는 동안 메인 런루프를 돌려서, SwiftUI 버튼 동작·body·바인딩 setter 도중에 다른 화면 갱신이 끼어든다 (12-12 설정 화면 안 바뀜, 12-13 폰 연결하기 뒤 멈춤의 유력 원인). 짧은 도구는 `BlockingProcess.run`(세마포어로만 기다림, 테스트 `doesNotSpinMainRunLoopWhileWaiting`), 오래 걸리는 것(관리자 암호 창 등)은 뒤 스레드에서 돌리고 끝나면 메인으로 알린다.
- **화면 위 그림을 물방울 자동 숨김(`bubble.onHidden`)에 묶지 마라**: 답 완료 몇 초 뒤 물방울이 숨겨지면서 사용자가 보고 있던 화면 그림까지 사라지는 사고가 있었다 → `✕ 그림 지우기` 버튼·`Esc`·새 질문으로만 닫는다.
- **릴리즈 때 윈도우 exe 는 VERSION 커밋 뒤 다시 빌드**: exe 이름과 자동 업데이트 비교에 VERSION 이 들어간다. VERSION 만 바꾼 커밋은 windows app 워크플로가 자동으로 안 돌므로 `gh workflow run windows-app.yml` 로 돌려서 새 exe 를 올린다(#92).
- **CLI 를 못 찾으면 PATH 부터**: Finder 로 켠 앱은 셸 설정(nvm 등)을 모른다. 찾을 폴더는 `CleanEnvironment.extraPaths`·`nodeManagerPaths` 에 넣는다(#93).
- **Codex `thread/resume` 은 `-c` 모델·effort 를 무시한다**: 요청 params 의 `model`·`config` 로 넘긴다(#94).
- **느리면 도구가 아니라 왕복 수를 봐라**: Aide 도구는 0.1초 미만, 모델 왕복이 1번에 1.5~3초. 도구 답은 AI 가 다시 확인하러 가지 않게 이유까지 적고, MCP 도구는 처음부터 보이게 한다(#96).

---

## 12. 남은 일 / 아이디어

1. ~~설치된 Aide에 반영~~ — 2026-12-06 21시대에 설치·재시작 완료(물방울 클릭 수정 확인 요청 때).
2. **사용자 Chrome에 확장 설치 확인** 후 실제 사용 점검, Codex·AGY로 aide-chrome 시험.
3. 배포 개선: DMG는 arm64 전용·자체 서명이라 다른 맥에서 Gatekeeper 경고가 뜬다. 유니버설 빌드, Developer ID 서명·공증은 아직 안 함.
4. effort 자동 선택, 실시간 음성 모델 — 제안만 했음.
5. ~~내장 음성 빌드를 설치된 Aide에 반영~~ — 됨. 예전 파이썬 음성 파일 정리는 사용자에게 물어볼 것(§10).
6. 영어 모드 실사용 확인: 영어 호출어 인식률, 영어 답 읽기(맥/내장 목소리) 귀로 확인.
7. 설정 도우미 실사용: 새 맥(또는 새 사용자 계정)에서 처음부터 따라가 보기. Codex·AGY brew 설치, Claude 설치 스크립트, 로그인 터미널 흐름은 실제로 돌려 보지 않았다.

8. **리눅스판** (윈도우·리눅스 계획 5단계) — 두뇌 시험만 리눅스 CI 에서 통과. 창(Electron)은 거의 그대로, 화면 조작(AT-SPI)·키 감시·AppImage 는 새로. Wayland 는 기능을 줄여서.
9. **AI 로그인된 실제 윈도우에서 끝까지 써 보기** — 대화·화면 조작·그리기·말하기·폰 연결. CI·가상 윈도우(UTM, ARM64)에선 설치·켜기·창까지만 확인. 윈도우 코드 서명은 안 사기로 함(SmartScreen 안내로 대신).
10. **폰 원격 실기기** — 사용자 갤럭시(LTE)에서 설치·짝짓기·시키기, 뚜껑 닫아도 깨어 있기 (HISTORY #68 미확인).
11. 윈도우 "안 켜져요" 신고 — 새 빌드(직접 켜면 늘 창, `aide.log`)로 그 PC 에서 다시 확인 (HISTORY #85).
12. 윈도우 가상 데스크톱: #87 고침은 효과 없음(숨긴 창은 늘 "지금 데스크톱"으로 답함, CI 에선 재현 안 됨, HISTORY #88). 실제 증상(어느 단축키·화면이 넘어가는지) 확인부터. 임시 CI `vdesk-probe` 는 끝나면 지울 것.
13. "core (Windows · Linux)" CI 의 `CoreDrawTests` 3개가 윈도우·리눅스에서만 실패(맥은 통과) — 원인 미조사 (HISTORY #90).
14. 윈도우 내장 목소리: 실제 화면에서 받기·재생 확인, ARM64 용 dll (HISTORY #90).

---

## 13. 커밋 규칙

- 사용자가 원하면 커밋한다(지금까지 기능마다 커밋해 왔다). 메시지는 영어 한 줄 요약 + 필요하면 본문.
- 사용 중인 AI의 공동 작성자 표기를 끝에 붙인다 (예: `Co-Authored-By: Claude … <noreply@anthropic.com>`).
- `.config-backup-*/`, `build.noindex/`, `.build/` 는 커밋하지 않는다(.gitignore 처리됨).

---

## 14. 작업 이력

- **전체 이력은 [`docs/HISTORY.md`](docs/HISTORY.md)** — 매 작업이 끝나면 그 파일 **끝에** 번호를 이어 추가한다(무엇·왜·검증·미확인). AGENTS.md 의 관련 장(§4 시험 수, §8 기능 지식, §11 교훈, §12 남은 일)도 함께 고친다.
- 계획서 진행은 `docs/superpowers/plans/*.md` 맨 위 "상태" 줄과 체크박스로 표시한다.
- 최근 작업 (자세한 건 HISTORY):
  - #85 윈도우 "GUI 가 안 켜져요" 신고
  - #86 에이전트 문서 정리 (이력 → docs/HISTORY.md)
  - #87 윈도우 가상 데스크톱 2 에서 단축키 → 지금 데스크톱에 창 (#88: 실제론 효과 없음 확인)
  - #88 AGY 답 중에 새로 물으면 새 질문도 interrupted → 새 프로세스로
  - #89 사이트 방문 집계 스크립트 · #90 윈도우 내장 목소리(Supertonic, 처음 켤 때 받기)
  - #91 AGY 에 Gemini Helium 추가(기본 모델) · #92 v1.4.1 릴리즈(맥·윈도우)
  - #93 nvm 등으로 깐 CLI(Codex) 찾기 · #94 Codex 모델 고르기(`CodexCatalog`), 이어 가는 대화에 모델·effort 적용
  - #95 v1.4.2 릴리즈(맥·윈도우)
  - #96 속도: Codex 도구 사용법 미리 주기·Claude `alwaysLoad`(도구 찾기 왕복 제거)
  - #97 속도: AGY 첫 지시에 맥 도구 사용법(`AgyBackend.toolGuide`)
  - #98 ⌥ 짧게 눌러 계속 듣기(`tapToTalk`), 쉬었다 말해도 앞말 유지(`TranscriptJoiner`)
