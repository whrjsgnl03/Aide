# Aide — 다른 AI 에이전트를 위한 인계 문서

> 이 문서는 Claude·Codex·Gemini(AGY) 등 **어떤 AI가 이어받아도** 바로 작업할 수 있도록 쓴 것이다.
> 작업을 시작하기 전에 **끝까지 읽어라.** 특히 「절대 하지 말 것」과 「사용자와 일하는 법」은 반드시 지켜라.
> 이 문서는 2026-12-06에 처음 썼고 계속 고친다(마지막 대조: 2026-12-11, v1.3.2). 코드와 다르면 **코드가 맞다** — 확인하고, 이 문서도 고쳐 둬라.

---

## 1. Aide가 뭔가

Aide는 사용자가 직접 만든 **macOS 메뉴바 음성 비서**다. "자비스" 같은 걸 원해서 시작했다.

- **⌥ Option을 0.4초 길게 누른 채 말하고 떼거나, "하이 에이드"라고 부르면**, AI가 듣고 답한다(소리로도 읽어 준다).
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
| `Settings.swift` | `Provider`(claude/codex/agy), 모델·effort 목록, `AideSettings`(UserDefaults) |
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

---

## 12. 남은 일 / 아이디어

1. ~~설치된 Aide에 반영~~ — 2026-12-06 21시대에 설치·재시작 완료(물방울 클릭 수정 확인 요청 때).
2. **사용자 Chrome에 확장 설치 확인** 후 실제 사용 점검, Codex·AGY로 aide-chrome 시험.
3. 배포 개선: DMG는 arm64 전용·자체 서명이라 다른 맥에서 Gatekeeper 경고가 뜬다. 유니버설 빌드, Developer ID 서명·공증은 아직 안 함.
4. effort 자동 선택, 실시간 음성 모델 — 제안만 했음.
5. ~~내장 음성 빌드를 설치된 Aide에 반영~~ — 됨. 예전 파이썬 음성 파일 정리는 사용자에게 물어볼 것(§10).
6. 영어 모드 실사용 확인: 영어 호출어 인식률, 영어 답 읽기(맥/내장 목소리) 귀로 확인.
7. 설정 도우미 실사용: 새 맥(또는 새 사용자 계정)에서 처음부터 따라가 보기. Codex·AGY brew 설치, Claude 설치 스크립트, 로그인 터미널 흐름은 실제로 돌려 보지 않았다.

---

## 13. 커밋 규칙

- 사용자가 원하면 커밋한다(지금까지 기능마다 커밋해 왔다). 메시지는 영어 한 줄 요약 + 필요하면 본문.
- 사용 중인 AI의 공동 작성자 표기를 끝에 붙인다 (예: `Co-Authored-By: Claude … <noreply@anthropic.com>`).
- `.config-backup-*/`, `build.noindex/`, `.build/` 는 커밋하지 않는다(.gitignore 처리됨).

---

## 14. 작업 이력 (매 작업 후 여기에 추가)

### 2026-12-06 (Gemini 4 Neon)
1. **"하이 에이드" 음성 자동 호출 기능 추가**
   - 추가 파일: `Sources/AideCore/WakeWord.swift`, `Sources/Aide/WakeWordListener.swift`, `Sources/Aide/AudioDevicePicker.swift`, `Tests/AideCoreTests/WakeWordTests.swift`
   - 수정 파일: `Sources/AideCore/Settings.swift` (`wakeWordEnabled`), `Sources/Aide/AppDelegate.swift` (호출어 연결·옵션 홀드 양보·TTS/작업 중 음소거·`Esc`/`⌥⌘` 취소·`AIDE_WAKE_AUDIO` 테스트 훅), `Sources/Aide/MenuBarController.swift` (`"하이 에이드" 자동 호출` 토글)
   - 구현 내용: 온디바이스 `SFSpeechRecognizer(ko-KR)` + 적응형 VAD + 0.85초 프리롤 + 블루투스 음질 보호(기본 입력이 블루투스일 때 내장 마이크 사용) + 한 호흡/두 단계 호출 지원.
   - 검증: 단위 테스트 통과, `Aide Dev` + `say -v Yuna` 실제 온디바이스 ASR 검증, 정식 `~/Applications/Aide.app` 설치·재시작 확인.
2. **호출어 뒤 쉬고 질문할 때 인식이 무시되던 버그 수정**
   - 원인: Apple 온디바이스 `SFSpeechRecognizer`가 `"하이에이드"` 뒤 약 2초 쉬면 `formattedString`을 `"하이에이드"` 없는 새 문장으로 초기화하는데, 기존 상태 머신이 호출어 접두사가 없는 문장을 버려서 5초 타임아웃으로 닫힘 (`aide.log` + `Aide Dev` 2.5초/3.5초 휴지 테스트로 재현 확인).
   - 수정: `WakeWord.swift`에 `stripLooseWakePrefix` 및 세그먼트 초기화 감지(`stripWakeWord = false` 전환) 추가, 대기 시간 조정(`emptyTimeout` 5→6초, `silenceSubmitDelay` 1.2→1.4초, `speechLevelThreshold` 0.025→0.015), `WakeWordListener.swift` 수집 중 종료 로그 보강, `WakeWordTests.swift`에 2초 휴지·`'하'` 시작 질문·접두사 변형 테스트 추가 (243개 / 54개 스위트 통과).
   - 검증: `Aide Dev` 2.5초/3.5초 휴지 실제 ASR 재검증 통과 + 정식 앱 실사용에서 16~25초 긴 질문까지 정상 전송 확인.
3. **화면 위 그림(`target: "screen"`)이 몇 초 뒤 자동으로 사라지던 버그 수정**
   - 원인: 답 완료 6초 뒤 음성 물방울이 숨겨질 때 `AppDelegate`의 `bubble.onHidden`이 `drawing.clearScreen()`을 호출해 화면 그림까지 지워 버림.
   - 수정: `AppDelegate.swift`에서 `bubble.onHidden`의 `clearScreen()` 제거 및 `Esc`로 그림 지우기 추가; `Drawing.swift`에 `hasDrawings`와 화면 오른쪽 위 non-activating **`✕ 그림 지우기`** 버튼(`ScreenDrawDismissView`, `dismissPanel`) 추가.
   - 검증: 단위 테스트 243개 통과, 정식 `~/Applications/Aide.app` 빌드·설치·재시작 확인 (PID `33998`). 실제 그림 + `✕ 그림 지우기` 버튼 시각 배치는 사용자 확인 필요.

### 2026-12-06 (Claude Opus 5.5)
1. **Antigravity 작업 커밋** (`e75662c`): "하이 에이드" 호출어·그림 유지 변경을 `swift test` 243개 통과 확인 후 커밋.
2. **마이크 음량에 따라 물방울이 출렁이게**
   - 수정: `Sources/Aide/LiquidOrb.swift` (듣기 drive `6+level×8` → `min(24, 2.5+level×30)`), `Sources/Aide/Orb.swift` (`setLevel`에서 급상승 감지 시 tap).
   - 왜: 말할 때 출렁임 차이가 잘 안 보였다(사용자 요청 "마이크 음량에 따라서 출렁임이 변하게").
   - 검증: 테스트 243개 통과. `AIDE_WAKE_AUDIO`로 시각 확인하려다 사용자가 "잘 작동해"라며 중단 → 화면 확인은 안 함. 설치된 앱에는 아직 미반영(§12-1).
3. **DMG 만들기**
   - 추가: `scripts/make-dmg.sh`, `scripts/build-app.sh --no-install` 옵션, `.gitignore`에 `dist/`.
   - 결과: `dist/Aide.dmg` (처음엔 Aide-1.0.dmg, 사용자 요청으로 이름 변경) (1.8MB). 마운트해서 내용(Aide.app + Applications 바로가기)과 `codesign --verify --deep --strict` 통과 확인. 다른 맥 실설치는 미확인.
   - 주의: 자체 서명이라 다른 맥에서는 우클릭 › 열기 필요. arm64 전용. 상대방은 cua-driver와 CLI(최소 하나 로그인) 필요, 음성 API 키는 따로 입력.
4. **DMG 설치 창 꾸미기**
   - 추가: `scripts/dmg/background.py`(배경 그리기), `scripts/dmg/settings.py`(dmgbuild 창 배치). 수정: `scripts/make-dmg.sh`(hdiutil → dmgbuild).
   - 디자인: 아이콘의 소리 막대가 왼→오로 커지며 화살표가 되고, 색은 아이콘 유리 테두리의 무지갯빛(청록→보라→분홍). 젖빛 밝은 배경 + 은은한 빛 번짐, 아래 "Aide를 Applications 폴더로 끌어다 놓으세요". 창 660×420, 아이콘 128, 자리 (175,200)/(485,200) — 두 파일의 좌표를 함께 바꿀 것.
   - 왜 dmgbuild: AppleScript로 Finder를 조작하면 창이 뜨고 포커스를 뺏는다(§3-3). dmgbuild는 .DS_Store를 직접 쓴다.
   - 검증: DMG 마운트 → `.background.tiff`, `.DS_Store`, Aide.app, Applications 확인, 서명 통과. 배경+아이콘 합성 미리보기로 모양 확인. 실제 Finder 창 모습은 사용자 확인.
   - 주의: Finder가 다크 모드면 아이콘 이름이 흰 글자라 밝은 배경에서 잘 안 보일 수 있다.
5. **DMG 아이콘** (요청: "dmg 파일 앱 프로필도 넣어줘")
   - `scripts/dmg/settings.py`에 `icon` → 열었을 때 디스크 아이콘(`.VolumeIcon.icns`). `scripts/make-dmg.sh`에서 `NSWorkspace.setIcon`(osascript JXA)으로 `.dmg` 파일 자체에도 Aide 아이콘.
   - 검증: DMG 안 `.VolumeIcon.icns` 확인, `NSWorkspace.iconForFile(dist/Aide.dmg)`가 Aide 아이콘을 돌려줌.
   - 주의: 파일 아이콘은 확장 속성(리소스 포크)에 저장된다 → 웹 업로드·메신저로 보내면 받는 쪽에선 일반 DMG 모양으로 보일 수 있다(열면 디스크 아이콘·배경은 그대로).
6. **Supertonic 로컬 음성을 앱에 내장** (요청: "그냥 이 슈퍼토닉을 내장시킬 수는 없어?" → "DMG에 넣자")
   - 추가: `Sources/COnnxRuntime/`(C 헤더·modulemap), `scripts/fetch-supertonic.sh`. 다시 씀: `Sources/Aide/SupertonicService.swift`(파이썬 도우미 → Swift 엔진 + `--tts-test`), `Sources/AideCore/LocalTTS.swift`(`SupertonicText` 전처리·문장 나누기, 설치 스크립트 제거). 수정: `Package.swift`, `main.swift`, `MenuBarController.swift`("로컬 음성 설치하기" 메뉴 제거), `scripts/build-app.sh`(엔진·모델·라이선스 복사). 삭제: `Resources/aide_supertonic.py`.
   - 왜: 다른 사람에게 줄 때 python3·설치 과정 없이 바로 자연스러운 한국어 목소리가 나오게. 사용자가 DMG에 통째로 넣는 쪽을 골랐다.
   - 검증: 테스트 245개 통과. 모델 4개가 파이썬판 캐시와 바이트 동일. 전처리 결과 파이썬판과 동일. 같은 문장에서 길이 4.95s vs 5.02s, 음량 비슷(RMS 1530 vs 1636). DMG를 마운트해 그 안의 앱으로 `--tts-test` 성공(2.2s 소리를 0.34s에). `codesign --verify --deep` 통과.
   - 미확인: 귀로 듣는 품질 확인, 실제 앱 안에서 대화 중 읽기(SystemSpeaker 쪽 코드는 그대로라 같은 경로), 다른 맥. 설치된 `~/Applications/Aide.app`에는 아직 안 넣음.
7. **앱 언어를 한국어/English 중 고를 수 있게** (요청: "앱을 영어/한글로 자유롭게 선택 할 수 있도록")
   - 추가: `Sources/AideCore/AppLanguage.swift`(언어 설정, `L()`), `Tests/AideCoreTests/AppLanguageTests.swift`(7개).
   - 수정: `PromptBuilder`(영어 지시문·그리기 안내·질문 머리말), `Ack`, `NewConversationCommand`, `ConversationStore`(새 대화 제목), `SessionController`·`BackendFactory`·`Agy/Codex`(안내·오류 문구, 백엔드 지시문), `VoicePicker`(언어별 목소리), `RemoteVoice`(OpenAI 음성 지시), `WakeWord`(영어 변형 추가), 앱 쪽 `MenuBarController`(언어 메뉴 + 전 메뉴 번역), `ChatView`, `Orb`, `Drawing`, `Keychain`, `Permissions`, `Connections`, `AppDelegate`, `ChromeHub`(설치 안내), `SpeechInput`·`WakeWordListener`(인식기 로캘을 언어 따라), `SystemSpeaker`(맥 목소리·로컬 음성 조각 길이 ko 25 / en 60자), `SupertonicService`(언어 태그, `--tts-test` 언어 인자).
   - 검증: 테스트 252개 통과. 개발용 앱에서 `--tts-test` 영어(3.35s 소리를 0.61s에)·한국어 합성 성공. 개발용 앱을 영어 설정으로 백그라운드 실행 → 정상 실행 확인 후 종료(설정 되돌림).
   - 미확인: 메뉴·대화 창 영어 화면을 눈으로 보지 않음, 영어 음성 인식·호출어 실사용, 영어 소리 품질. 설치된 앱에는 아직 미반영.
8. **물방울을 누르면 대화 창이 다시 열리게** (요청: "물방울 누르면 원래 텍스트 대화창 나왔었는데 … 누락")
   - 원인: `41e4166`(물방울 끌어 옮기기)에서 `LiquidOrb`에 `DragGesture`가 들어가면서 바깥 `VoiceView`의 `Button(action: onTap)`이 눌리지 않게 됨. 누르면 튀는 효과(SpatialTapGesture)만 남았다.
   - 수정: `Sources/Aide/Orb.swift` — `OrbView`에 `onTap` 추가, 탭 제스처 끝에서 0.12초 뒤 호출(튀는 모습을 보여 준 뒤 대화 창). `VoiceView`의 Button 제거, 손쉬운 사용 버튼 동작은 `accessibilityAction`으로 유지.
   - 검증: 빌드·테스트 252개 통과. 실제 클릭은 시험 안 함(물방울은 답하는 중에만 떠서 자동 클릭 시험이 번거롭고, 사용자가 반복 화면 시험을 싫어함). 설치된 앱에는 아직 미반영.
9. **DMG 다시 만듦** (`dist/Aide.dmg`, 370MB): 내장 음성 + 언어 선택 + 물방울 클릭 수정까지 포함. 마운트해 확인: 새 영어 문구가 실행 파일에 있음, 그 안의 앱으로 영어 `--tts-test` 성공, 서명 통과.
10. **GitHub에 올림** (`https://github.com/whrjsgnl03/Aide`, 공개 저장소): `README.md`(영어)·`README.ko.md`(한국어) 새로 작성 — 기능, 필요한 것, 설치·처음 설정, 쓰는 법, 메뉴, 개인정보, 직접 빌드, 라이선스. 원격에 있던 README 한 줄 커밋은 합치고(unrelated histories) 새 README로 대체. 푸시 전 전체 기록에서 API 키·토큰·이메일 검사 → 없음. README를 고치면 두 언어 다 고칠 것.
11. **설치된 Aide 업데이트**: 사용자가 "눌러도 대화창 안 나온다"고 함 → 실행 중인 앱이 19:24 빌드(수정 전)였다. `scripts/build-app.sh`로 설치, 본체 PID만 종료 후 `open -g`로 재시작(새 PID 46879). 새 실행 파일에 수정 문구 포함 확인. 내장 음성·언어 선택·마이크 출렁임도 이제 설치본에 들어감. 클릭 동작은 사용자 확인 대기.
12. **처음 설정 도우미** (요청: "친절한 안내창을 하나 만들자" — 설치를 쉽게)
   - 추가: `Sources/Aide/Onboarding.swift`(상태·창·화면·`--render-setup`). 수정: `AppDelegate`(처음이면 도우미, 권한 일괄 요청·첫 알림 건너뜀, `showSetupGuide`, 끝나면 호출어 듣기 켜기), `MenuBarController`(`설정 도우미…`), `main.swift`(플래그).
   - 검증: 빌드·테스트 252개 통과. `--render-setup`으로 한국어·영어 화면 확인(실제 창 렌더). 설치 후 재시작 → 이 맥은 필수 단계가 다 돼 있어 자동으로 건너뜀(`onboardingDone=1`, `aiVerified.agy=1`).
   - 미확인: 아무것도 없는 새 맥에서 처음부터 따라가기, 설치·로그인 터미널 명령 실제 실행(Codex·AGY brew, Claude 설치 스크립트), 버튼 눌러 권한 창이 뜨는 흐름.
13. **DMG 다시 만듦 + GitHub 푸시**: 설정 도우미 포함 (`dist/Aide.dmg` 375MB, 서명 통과, 도우미 문구 포함 확인).
14. **배포 전 정리** (요청: "2번 넣고 4번 넣고 3번 MIT")
   - 호출어 기본 꺼짐 + 설정 도우미 5단계 스위치(`AideSettings.migrateWakeWordDefault`, `Onboarding.swift`, `AppDelegate`). 이 맥은 설치 후 `wakeWordEnabled=1` 유지 확인.
   - 목소리 메뉴의 "MonoRouter" 글자는 `~/.monorouter.env`가 있는 맥에서만(다른 사람은 "내 키").
   - `LICENSE`(MIT, 저작권자 표기는 GitHub 아이디 `whrjsgnl03`) + 제3자 라이선스 안내. README 두 개에 라이선스 항목·설정 도우미·호출어 기본 꺼짐 반영.
   - 번들 ID `com.chogunhwy.Aide`는 맥 사용자 이름이 들어 있지만 바꾸면 사용자 권한·설정이 초기화돼서 그대로 둠.
   - 검증: 테스트 252개 통과, `--render-setup`으로 새 단계 확인, 설치·재시작.
15. **업데이트 알림 + 자동 업데이트** (요청: "업데이트 알람이랑 자동 업데이트 같은거 만들어줘")
   - 추가: `AideCore/Updates.swift`, `Tests/AideCoreTests/UpdatesTests.swift`(5개), `Aide/Updater.swift`, `VERSION`(1.0.0), `scripts/release.sh`. 수정: `Settings`(`autoUpdate`), `MenuBarController`(업데이트 확인·새 버전 설치·자동으로 업데이트·버전 표시), `AppDelegate`(시작·활동 기록·다시 켜도 되는지), `build-app.sh`(버전), README 두 개(업데이트 항목, 새 버전 올리는 법).
   - 왜 Sparkle 안 씀: 따로 서명 키·appcast 호스팅이 필요하고 이미 GitHub Releases·자체 서명 인증서가 있어서 그걸로 충분.
   - 검증: 테스트 257개 통과. **실제 끝까지 시험**: 임시 폴더에 1.0.0 개발용 앱 → 가짜 1.0.1 Release(file://) → 10초 만에 받기·서명 확인 통과·바꿔 끼우기·다시 켜짐(버전 1.0.1 확인). **다른 서명(ad-hoc) 1.0.2는 "서명이 지금 앱과 달라서 설치하지 않았어요"로 거부**, 버전 그대로. 시험 뒤 개발용 설정·파일·마운트 정리. 설치된 앱(1.0.0, 인증서 서명 확인)에 반영·재시작. GitHub 에 아직 Release 가 없어 실제 GitHub 경로(404 → 조용히 넘어감)만 확인, 진짜 Release 로는 아직 안 해 봄.
16. **DMG 다시 만듦**: 업데이트 기능 포함 (`dist/Aide.dmg` 372MB, 버전 1.0.0, Aide Self Sign 인증서 서명·검증 통과).
17. **웹사이트 + DMG 다운로드** (요청: "Aide 웹사이트를 만들어줘 거기에 DMG파일을 다운로드 할 수 있도록")
   - 추가: `site/index.html`, `site/assets/`(아이콘·파비콘·설정 도우미 그림 ko/en), `.github/workflows/pages.yml`. GitHub Pages 켬(build_type workflow). README 두 개에 사이트 주소·`site/` 폴더 설명.
   - 구성: 첫 화면(제목·다운로드·움직이는 물방울 ⌥ 체험) → 부르는 법 3가지 → 시킬 수 있는 일(대화 모양) → 기능 → 설치 4단계 + 도우미 그림 → 필요한 것·개인정보 → 자주 묻는 질문. 다크/라이트 자동, 휴대폰 화면 대응.
   - 검증: headless Chrome으로 데스크톱·좁은 화면 캡처 확인(물방울 정지 화면). 움직임·⌥ 체험·영어 전환은 실제 브라우저로 안 봄. Release가 없어 버튼은 지금 "곧 공개".
18. **웹사이트를 검은 바탕 리퀴드 글래스로** (요청: "블랙 베이스에 리퀴드 글래스모피즘으로 만들어줘")
   - `site/index.html` 스타일 전부 교체(구조·글은 그대로): 검정 고정 + 떠다니는 색 빛 + 잡음 결, 떠 있는 유리 메뉴 막대(스크롤 따라옴), 섹션 = 큰 유리판, 유리 다운로드 버튼·키캡·말풍선·설치 그림 액자, 마우스 반사광, Chromium 굴절 필터. 라이트 모드 없앰(항상 검정).
   - 검증: headless Chrome(1280×800, 1280×2600, 600×1300) 캡처로 확인. 움직임(빛 흐름·반사광·굴절)은 실제 브라우저로 안 봄. 사파리에서 블러가 제대로 나오는지 미확인.
19. **three.js 3D 애니메이션 + Vercel 배포** (요청: "three.js를 통해서 … 애니메이션 넣어줘 그리고 github.io 말고 vercel로 배포해줘")
   - 추가: `site/drop3d.js`, `site/vendor/`(three 0.187 + LICENSE), `site/vercel.json`(캐시 헤더), `site/.vercelignore`, `site/.gitignore`. 수정: `site/index.html`(`window.aideDrop` 다리, `.stage3d` CSS, importmap). 삭제: `.github/workflows/pages.yml`. GitHub Pages 끔, 저장소 홈페이지 링크·README 주소를 Vercel 로.
   - 검증: puppeteer + SwiftShader 로 첫 화면·⌥ 누른 상태·스크롤 상태 캡처, 3D 켜짐 확인, 오류는 Release 없음 404 하나뿐. 배포 주소 200, `/.env.local` 404 확인. 실제 GPU 에서의 부드러움(초당 프레임)·사파리·휴대폰 실기기는 미확인(소프트웨어 렌더링은 7fps).
20. **스크롤하면 입자가 모양을 바꾸며 설명** (요청: "글로 설명하지 말고 스크롤 하면 입자 같은 것들이 뭉치고 풀어지며 형체를 바꾸면서 인터렉티브하게")
   - 추가: `site/story3d.js`. 수정: `site/drop3d.js`(이야기 연결, 물방울 숨기기), `site/index.html`(`#call`·`#do`·`#features` 섹션 → `#story` 10장면 + CSS + 영어 문구, 메뉴 링크 `#story`). 설치·필요한 것·FAQ 유리판은 그대로.
   - 검증: puppeteer + SwiftShader 로 10장면 각각, 옮겨 가는 중간, 영어 전환(글자 모양 다시 만듦), 휴대폰(390×844) 캡처 확인, 페이지 오류 없음. 영어 문구에 `it's` 아포스트로피가 따옴표로 바뀌어 JS 가 깨질 뻔한 것 고침(json.dumps 로 다시 씀). 실제 GPU 부드러움·터치 기기 실사용은 미확인. Vercel 배포.
21. **이야기 천천히 + 물방울이 직접 설명** (요청: "너무 빨리 변해 그리고 물방울도 움직이면서 설명해주면 좋을거 같아 진짜 에이전트 에이드처럼")
   - 수정: `site/story3d.js`(부드러운 진행, 장면별 물방울 자리·동작, 자막식 글자 나오기, 소리로 읽기), `site/drop3d.js`(이야기 상태로 물방울 위치·크기·말하기·클릭 물결), `site/index.html`(장면당 150vh, `.ch` CSS, 소리로 듣기 버튼 + 영어 문구).
   - 검증: puppeteer + SwiftShader 로 10장면 + 옮겨 가는 중 + 영어 캡처, 오류 없음. 브라우저 읽어 주기 소리·실제 GPU 부드러움은 미확인. Vercel 배포.
22. **물방울과 입자 질감 맞추기** (요청: "둘다 너무 그냥 붕 떠있어 질감이 겁나 안맞아")
   - 원인: 물방울은 굴절·반사하는 유리인데 입자는 더해지는 빛 점이라 다른 세상처럼 보였고, 서로 영향이 없었다.
   - 수정: `site/story3d.js` 입자를 유리 구슬 인스턴스로 교체, 물방울을 거쳐 모양이 바뀌는 경로, 물방울 주변 밀림·물결·밝아짐. `site/drop3d.js` 물방울 위치·크기를 구슬에 전달, 빨아들이는 동안 부풀고 출렁임, 빛 먼지 절반 밝기.
   - 검증: puppeteer + SwiftShader 로 장면 캡처(구 안의 물방울, 눈동자, 커서 끝, 동그라미, 물방울 모양), 오류 없음. 실제 GPU 프레임은 미확인(구슬 9000×80 삼각형). Vercel 배포.
23. **사이트 리뷰 반영** (사용자가 붙여 넣은 리뷰: 사용 장면 없음·버튼이 안 눌림·예시 없음·신뢰 장치 약함·비교 숨음·og 이미지·대비)
   - 추가: `site/demo.js`(명령 5개 재현 데모), `site/assets/og.png`. 수정: `site/index.html`(데모·비교·권한과 안전·출시 전 버튼/배지·메타·대비·6장면), `site/story3d.js`(6장면, 저사양 구슬 수), `site/drop3d.js`(움직임 줄이기면 이야기 끔).
   - 하지 않은 것: 진짜 사용 녹화(사용자 화면을 녹화해야 함 — 사용자가 찍으면 넣기로), 첫 Release 올리기(사용자가 새 계정 시험 후 하기로 함), 이메일 출시 알림(서버 필요 — GitHub Watch 로 대신).
   - 검증: puppeteer + SwiftShader 로 첫 화면·데모 재생(요약/동그라미/양식 확인 질문)·비교·설치 배지·권한·휴대폰 데모 캡처, 페이지 오류 없음, 인라인 스크립트 `node --check` 통과. Vercel 배포.
24. **이야기 입자 → 물** (사용자: "입자 말고 물로 할까")
   - 구슬 대신 이어진 물(밀도장 → 수면 합성). `story3d.js` 입자 셰이더를 밀도 출력으로, `drop3d.js` 에 rtBG/rtD/rtComp 합성 파이프라인. 안내 문구 "물을 건드려 보세요 · 누르면 튀어요". 10→6장면 때 남아 있던 `#story` 높이(10장면분)도 6장면분으로 고침.
   - 디버깅: 처음엔 우윳빛·주름진 젤리처럼 보임 → 원인은 밀도 미분값이 커서 법선이 다 누운 것(디버그 출력으로 확인). 높이로 눌러서 해결, 점 크기 키우고 밀도를 1/3 해상도로 그려 표면을 매끈하게.
   - 검증: puppeteer + SwiftShader 로 6장면·전환 중 캡처, 페이지 오류 없음. 실제 GPU 속도·Safari·휴대폰 실기기는 미확인.
25. **사이트 두 번째 리뷰 반영** (사용자가 붙여 넣은 리뷰)
   - 문구 맞추기: 요금("API 키 없이, 기본 목소리까지 추가 요금 없음" — FAQ의 Gemini·OpenAI 목소리 API 요금과 맞춤), macOS("13 이상에서 돌아가게 만들었지만 시험은 27뿐, 문제 있으면 GitHub에"), 설치 1단계("GitHub Releases에서 Aide.dmg", 위 버튼이 출시 후 다운로드로 바뀐다는 설명). 출시 전 버튼 아이콘은 다운로드 화살표 대신 종.
   - 만든 사람 줄(`foot.maker`): 공개 GitHub 계정 @whrjsgnl03 + Issues 링크 + "첫 버전은 직접 시험을 마치는 대로". **이메일·실명 등 개인정보는 넣지 않음.** 출시 날짜도 정해지지 않아 쓰지 않음.
   - 파비콘·apple-touch-icon 을 `icon-512.png` 로 새로 만듦(`sips`).
   - 860px 이하: 물방울을 제목·버튼 아래로(3D 물방울은 `#drop` 위치를 따라감), 햄버거 메뉴(`#menuBtn`, aria-expanded, Esc·바깥 클릭으로 닫힘), 500px 이하 버튼 보조 글자 숨김.
   - 접근성: `<main id="main">`, "본문으로 바로 가기" 링크, `:focus-visible` 포커스 링.
   - 검증: puppeteer 로 1280/740/390 폭 첫 화면·메뉴 열림, Tab 으로 바로가기·포커스 링, 바닥글 한/영, 영어 문구 확인. 페이지 오류 없음.
   - 남은 것: 실제 사용 녹화(사용자), 첫 Release(사용자).
26. **사이트 세 번째 리뷰(디자인) 반영**
   - 이야기 장면당 150vh → 85vh(전체 약 13,000px → 10,000px), 장면마다 예시 한 줄(`s.Ne`, `.chap .ex`). "소리로 듣기" 버튼을 왼쪽 아래 작게 → 왼쪽 위 크게.
   - 첫 화면: 제목 그라데이션 줄은 줄바꿈 안 함(`white-space: nowrap`, 글자 조금 작게), 주 버튼을 채운 그라데이션으로(출시 전 흐린 스타일 제거), 보조 글자 진하게, 물방울 안내 알약을 물방울 쪽으로 붙임.
   - GitHub API: `/releases/latest` 는 릴리스가 없으면 404 라 콘솔 오류가 남 → `/releases?per_page=10` 목록에서 draft·prerelease 아닌 첫 항목.
   - 대비: 물 안내·바닥글·데모 설명을 `--soft`·14px 로. 아래 섹션 간격(18→36px)·본문 글자 키움, 비교 섹션은 큰 유리판 없이 카드만(섹션 종류 구분).
   - 빈 상자: 데모는 재생 전에도 첫 장면 화면을 깔아 둠, 설치 스크린샷 지연 로드 끔(크기 지정).
   - **소프트웨어 WebGL(SwiftShader/llvmpipe 등)이면 3D 를 켜지 않음** → 2D 물방울 + 글 목록 이야기. **puppeteer(SwiftShader)로 3D 를 시험하려면 주소에 `?force3d`** 를 붙여야 한다.
   - **버그 수정**: 2D 물방울이 영영 안 그려지는 문제 — 첫 프레임을 `performance.now()` 로 그린 뒤 rAF 시각이 그보다 이르면 dt 가 음수 → `Math.sqrt(h)` NaN → 모양 전부 NaN. dt 를 0 이상으로 묶고 NaN 이면 초기화. (WebGL 없는 실제 브라우저에도 해당하던 버그)
   - 검증: 1440 폭 영어 첫 화면, 이야기 장면(예시 줄), 비교·설치·권한 섹션, 소프트웨어 WebGL 폴백(3D 꺼짐 확인), GPU 끈 상태 2D 물방울 그려짐(캔버스 픽셀로 확인). 페이지·콘솔 오류 없음.
   - ReadPixels GPU stall 경고: 리뷰 환경(소프트웨어 WebGL)에서 나는 것으로 보임 — 이제 그 환경에선 3D 가 아예 안 켜짐.
27. **설치 스크린샷 세로로 늘어남 수정** (사용자 캡처로 발견): 26번에서 `<img width height>` 를 넣었는데 `.shot` 에 `height: auto` 가 없어 높이 904px 가 그대로 적용됨 → `height: auto` 추가. 검증: 화면 비율 0.754 = 원본 0.753, 1440 폭 캡처 확인.
28. **"이렇게 시켜요" 데모에서 스크롤이 멈춰 다섯 장면을 다 보게** (사용자: "스크롤을 하다 이렇게 시켜요서 걸려서 애니메이션 다 보도록 해줘")
   - `#demo` 를 165vh 로 늘리고 안쪽 `.demo-pin` 을 sticky. 섹션 맨 위에 닿으면 `lock()`: 그 자리로 맞추고 **아래로만** 막음(wheel·touchmove·Space/PageDown/↓/End 막기 + scroll 이벤트에서 넘치면 되돌림), 첫 장면부터 다시 재생, 장면 사이 대기 1.5초, 다섯 장면 다 보면 풀리고 살짝 아래로 내려 줌. 위로는 언제든 나갈 수 있고(다시 오면 또 멈춤), 다 본 뒤에는 다시 멈추지 않음. "건너뛰기 ↓ · n/5" 버튼과 Esc 로 바로 빠져나감. 메뉴 링크(#...)로 건너뛸 때는 멈추지 않음. 움직임 줄이기면 고정 없음.
   - 화면보다 패널이 크면 `transform: scale` 로 줄여 한 화면에 맞춤 → 커서·동그라미 좌표는 `kScale()`(화면상 폭 / offsetWidth)로 나눠 맞춤.
   - 검증: puppeteer 실제 휠 이벤트로 1440×900(멈춤 → 1/5부터 → 다섯 장면 후 풀림 → 계속 스크롤), 1280×720(패널 축소, 동그라미 위치 맞음, Esc 로 풀림), 390 폭 휴대폰(멈춤·1/5). 페이지 오류 없음. 실제 트랙패드 관성 스크롤·Safari 는 미확인.
29. **AI 가 되물으면 바로 음성으로 대답 듣기** (사용자: "음성모드 사용시 뭔가 나한테 되물어 볼 때 바로 음성 인식으로 되물으면 좋을 듯")
   - 추가: `Sources/AideCore/FollowUp.swift`, `Tests/AideCoreTests/FollowUpTests.swift`(물음표 판정 10가지, 바로 수집 3가지, 음성/텍스트 턴 구분·그림 유지 3가지). 수정: `SessionController`(`onVoiceAnswer`, `listeningStarted(keepDrawings:)`), `WakeWord.swift`(`beginCapture`), `WakeWordListener`(`listenForReply`, `replyOnly`), `AppDelegate`(`listenForReplyIfAsked`, `startReplyListening`, Esc 가 대기 취소). 설정 메뉴는 안 만듦(단순하게).
   - 검증: `swift test` 265개 통과. Aide Dev 에서 `AIDE_ASK`(답 소리 끔)로 "좋아하는 색이 뭐예요?" 답 → 0.5초 뒤 `listening`(호출어 꺼진 상태라 마이크 잠깐 켬) → 6초 말 없음 → 조용히 닫힘 로그 확인. 정식 Aide 설치·재시작(본체 pid 65259).
   - 미확인: 실제로 말로 대답해서 전송되는 것(소리를 내야 해서 시험 안 함 — 수집·전송 로직은 호출어와 같은 상태 머신이고 단위 테스트로 확인), 블루투스 이어폰에서 내장 마이크로 바뀌는 것, 맥 목소리 읽기 끝 감지 타이밍.
30. **DMG 새로 만들고 GitHub 커밋** (사용자: "바로바로 dmg랑 git에 올려" → "DMG도 업데이트를 하고, git허브에도 커밋을 해라")
   - 처음에 Release 로 올리라는 뜻으로 잘못 알아듣고 `scripts/release.sh` 를 돌렸으나, 스크립트가 버전 확인에서 멈춰 **Release·태그는 만들어지지 않았다**(확인함). 사용자가 Release 가 아니라고 정정.
   - 그 과정에서 찾은 `release.sh` 버그: `make-dmg.sh` 가 끝에 `build.noindex/Aide.app` 을 지우는데 그 뒤에 그 앱으로 버전을 확인함 → 항상 실패. DMG 를 Finder 없이 읽기 전용으로 붙여 안의 앱으로 버전·서명 확인하도록 고침.
   - `dist/Aide.dmg`(380MB): 버전 1.0.0, 빌드 86(= 커밋 96d5e8b), "Aide Self Sign" 서명 검증 통과, 되물음 기능 코드 포함 확인.
   - §3 에 규칙 10 추가(작업마다 DMG + 커밋·푸시, Release 는 시킬 때만).
31. **불편한 점 점검** (사용자: "뭔가 더 불편하거나 귀찮아서 수정해야하는 부분이 있는지 조금 체킹해봐")
   - 실사용 로그(`aide.log` 807줄) 분석: ⌥ 길게 누름 80번 중 24번이 "No speech detected". 전부 **짧거나(소리 묶음 ≤20) 조용했다(최대 크기 대부분 <0.06)** — 진짜 질문은 모두 20묶음 이상·0.1 이상. 즉 인식 실패가 아니라 **⌥ 를 다른 용도로 누른 것**인데, 그때마다 띵 소리 + 물방울 + "못 알아들었어요"(13번)가 떴다.
   - 고침 1: `AccidentalHold.isAccidental`(`OptionHoldDetector.swift`) — 받아쓴 말이 없고 (최대 크기 <0.08 또는 묶음 <15) 이면 오류 없이 조용히 닫음(`SpeechInput.lastPeak/lastBuffers`, 미리 찍던 스크린샷 취소). 소리가 컸는데 못 알아들은 경우만 기존 안내.
   - 고침 2: 답 말풍선 자동 닫힘을 6초 고정 → 글 길이에 맞춰 6~30초(`ReadingTime.seconds`, 1초에 약 9글자). 소리로 안 읽을 때 긴 답이 사라지던 문제. (읽는 중·마우스 올림 연장은 원래 있음)
   - 이미 돼 있던 것: ⌥ 누른 채 다른 키·마우스 클릭하면 듣기 취소.
   - 테스트 269개 통과. 정식 설치·재시작. 실제 ⌥ 눌러 보는 시험은 안 함(키 입력을 흉내 내면 사용자 키보드에 영향 → 단위 테스트로 대신).
   - 남은 관찰: 호출어 상시 대기가 계속 소리 나는 환경(음악·영상)에서 40초마다 인식기를 재활용(12-06 저녁 28번) — 배터리 영향 가능, 아직 손대지 않음.
32. **그림판 끌어서 옮기기** (사용자: "그림판도 움직일 수 있도록 해줘")
   - `Sources/Aide/Drawing.swift`: `BoardView` 전체에 끌기 제스처(✕ 는 그대로 눌림), 머리줄에 손잡이 표시, `boardTopLeft` 로 옮긴 자리 기억, `placeBoard` 가 그 자리를 우선.
   - 검증: 빌드·테스트 269개 통과, Aide Dev 에서 AI 가 그림판에 동그라미·화살표를 그리는 것 확인. **끌어 옮기기 자체는 시험 못 함**(실제 마우스를 움직여야 해서) — 물방울 창과 같은 코드 방식. 정식 설치·재시작, DMG 새로 만듦.
33. **"이렇게 시켜요" 데모를 스크롤로 넘기게** (사용자: "동영상 같이 기다리는 게 아니라 스크롤로 빠르게 넘어갈 수 있도록 해줘") — 28번의 "다 볼 때까지 스크롤 잠금"을 없앰.
   - `site/demo.js` 다시 씀: 시간 재생(async/await) 대신 **스크롤 위치 → (장면 i, 진행도 t)** 로 매 프레임 상태를 처음부터 계산(`render(i, t)`, 멱등). 장면 하나 = 화면 높이 80% 스크롤(`BAND`), 섹션 높이 = 장면 수×80vh + 100vh(JS 가 정함), 안쪽은 sticky. 시간표 `TL`: 말하기 0.04–0.28 / 행동 0.34–0.66 / 답 0.70–0.94. 각 장면 `act(c, a)` 는 진행도 a 로 상태를 맞춤(줄 읽기 수, 동그라미 선 길이, 입력 글자 수, 이름 바뀐 파일 수). 왼쪽 명령의 막대가 진행도.
   - 빨리 내리면 빨리 지나가고 올리면 되감김. 명령을 누르면 그 장면 처음으로 가서 2.6초 동안 끝까지 자동 스크롤(휠·터치·키 입력 시 바로 멈춤). **페이지가 `scroll-behavior: smooth` 라 자동 스크롤은 `behavior: "instant"` 로** — 안 그러면 매 프레임 부드러운 스크롤끼리 싸워 느려진다.
   - 건너뛰기 버튼·Esc·스크롤 잠금 코드 삭제. 움직임 줄이기면 고정 없이 완성 화면만.
   - 검증: puppeteer 로 장면별 위치(0.15/0.5/1.6/2.5/4.98) 상태, 되감기, 빠른 휠(1.6초에 다섯 장면 통과·막힘 없음), 명령 클릭 자동 재생, 페이지 오류 없음. Vercel 배포.
34. **데모 "오류 뭐야" 장면의 길쭉한 타원 → 글자에 맞는 둥근 네모** (사용자: "여기 길쭉한거 이거 개밤티"): 오류 줄 전체(`<p>`, 창 폭 가득)를 재서 납작한 타원이 창 끝까지 그려졌음. 오류 글자만 `<span class="err">` 로 감싸 재고, `circle()` 은 가로/세로 > 2.2 이면 둥근 네모(`rect rx=9`), 아니면 동그라미. 캡처로 확인, 배포.
35. **배경 3D 물방울을 차분하게** (사용자: "동적 물 저거 개짜쳐 조금 진중하면 좋을듯 너무 장난스러움 둥글둥글해가"), `site/drop3d.js` 만:
   - 출렁임: 기본 진폭 0.045→0.014, 듣기·소리 반응도 절반 이하, 노이즈 속도 약 1/3, 누른 자리 물결 0.05→0.02.
   - 재질: 무지개빛(iridescence) 0.8→0.18, 분산 0.35→0.12, 환경 반사 1.35→1.1 — 비눗방울 느낌을 빼고 유리 렌즈 쪽으로.
   - 움직임: 자체 회전·흔들림·로고 둥실거림·마우스 시차 모두 1/3 수준.
   - 스크롤 뒤 자리: 화면 오른쪽 가장자리에 크게 걸쳐 있던 것(히어로 크기 ×1.3, 높이 55%) → 작게(×0.62) 오른쪽 아래(가로 90%, 높이 78%).
   - 검증: SwiftShader 강제 3D(`?force3d`)로 히어로·데모·FAQ 캡처, 페이지 오류 없음. 배포.
36. **둥근 3D 물방울·물 효과 삭제 → 이 페이지에서 진짜로 움직이는 Aide** (사용자: "인터렉티브 한건 좋은데 사실 별로 의미 없어보여 … 못생기고 불편하고 시선 뺏는 … 조금 의미가 있고 오히려 ㅈㄴ 인터렉티브해서 시선을 가져가게 해줘")
   - 추가 `site/aide-web.js`. 삭제 `site/drop3d.js`, `site/story3d.js`, `site/vendor/`(three.js). `site/index.html`: 히어로 캔버스·캡션·2D 물방울·가짜 ⌥ 체험 스크립트·importmap·이야기 3D CSS(`.story-3d`, 손잡이 점, 소리로 듣기, "물을 건드려 보세요") 삭제 → `.try` 카드, `#aideDock`·`#aideCursor`·`#aideMarks` 와 CSS, `#story` 를 3열 카드(960px↓ 2열, 600px↓ 1열), EN `t.k`/`t.how`. 자세한 구조는 §8.11.
   - 앱과 같은 규칙: 0.25초 이상 눌러야 듣기, 빈 소리면 조용히 닫기, 페이지를 벗어나는 일은 먼저 묻기, Esc 로 멈춤, 그림은 다음 질문까지 남음.
   - 검증: puppeteer 로 칩·입력 15가지(다운로드 동그라미, 설치 단계 표시, FAQ 무료 펼침+네모, Siri 비교, GitHub 되묻기 → "아니", 기능 5번 동그라미, 모르는 말 → 예시, 영어 전환, Esc, 요약 번호 3개, ⌥ 짧게 → 아무 일 없음, 휴대폰 390×844), 페이지·콘솔 오류 없음. **실제 마이크 음성 인식은 미확인**(headless 는 마이크 없음).
37. **할 수 있는 일을 HTML-in-Canvas 설명 애니메이션으로** (사용자: "누가 … 지우라고 했냐 … three말고 html in canvas 써서 아예 새롭게 설명하는 애니메이션 만들어 … 애니메이션 안에서 텍스트가 생기고 바뀌고 없어지고 하면서 인터렉티브하게"). **교훈: 36번에서 묻지 않고 3D 를 통째로 지운 것에 사용자가 화냄 — 큰 삭제는 먼저 물을 것.**
   - 추가 `site/story-canvas.js`(구조는 §8.11). `site/index.html`: `.hic-*`/`.hm-*`/`#hicCanvas` CSS, 스크립트 태그, `applyLang` 에서 `aideStory.relang()`. `site/aide-web.js`: "뭘 할 수 있어?"가 애니메이션 5번 장면으로.
   - API 확인: 웹 검색(gabs.app 2026-11 글, WICG/html-in-canvas README, html-in-canvas.dev) — Chrome 157+ 기본 켜짐, `layoutsubtree` 는 옛 이름. 이 맥 Chrome 158.
   - 검증: puppeteer(Chrome 158 headless)로 장면 11곳(들어오기, 6장면, 바뀌는 중간, 입력 중, 동그라미, AI 이름 셋, 되돌아가기) + 마우스 물결 + 휴대폰 캡처, 글자 선명함 확인, 페이지 오류 없음. Safari 에서 카드로 떨어지는 건 실기기 미확인(감지 코드로만).
38. **설명 애니메이션이 스크롤에 너무 민감** (사용자: "스크롤에 너무 민감하다"): `site/story-canvas.js` 장면당 스크롤 0.9 → 1.5 화면, 진행도를 바로 쓰지 않고 부드럽게 따라가게(`smoothProg`, dt×4; 3장면 넘는 점프는 즉시). `node --check` 통과, 배포. 실제 트랙패드 느낌은 사용자 확인 필요.
39. **설명 애니메이션 더 둔감하게 + "이렇게 시켜요" 삭제** (사용자: "조금 더 둔감하게 그리고 그 앞에 나와있는 이렇게 시켜 그냥 없애자 이제 의미가 없어")
   - `site/story-canvas.js`: 장면당 1.5 → 2.2 화면, 따라가는 속도 dt×4 → dt×2.5.
   - 삭제: `#demo` 섹션, `site/demo.js`, 데모 CSS(같은 이름 `@keyframes blink` 가 말풍선 것을 덮어쓰던 것도 함께 사라짐), EN `d.*`. 첫 화면 "작동 모습 보기 ↓" → `#story`. 이 페이지 Aide 의 "보여 줘"는 설명 애니메이션 4번 장면(메일 답장)으로.
   - 검증: puppeteer 로 `#demo` 없음, "작동하는 거 보여 줘" → 4번 장면 스크롤·답, 페이지 오류 없음. 배포.
40. **설명 애니메이션 검수** (사용자: "애니메이션 검수 한번만 해줘"): puppeteer(Chrome 158)로 장면 전체를 0.25 간격 28장(1440×900), 영어, 휴대폰 390×844, 작은 화면 1280×700, 태블릿 900×1000 캡처 + 지나가며 초당 프레임(headless 60fps). 찾아서 고친 것(`site/story-canvas.js`):
   - 안내 글("글자를 건드려 보세요")이 화면 아래 떠 있는 Aide 알약과 겹침 → 왼쪽 글 아래(`tx`, `H/2+170`)로.
   - 태블릿 폭에서 진행 점이 메일 화면 오른쪽 끝과 겹침 → 화면 모형 오른쪽 여백 최소 56px, 휴대폰 글 폭도 점을 피하게.
   - 3번 장면 훑는 빛이 장면이 끝나도 화면 아래에 남음 → 2.7~2.82 에서 사라지게(빛·띠 흔들림 둘 다).
   - ⌥ 키가 말풍선을 덮음 → 넓으면 말풍선 왼쪽, 좁으면 화면 모형 가운데.
   - 이상 없음: 띠 등장·흩어짐, 말풍선 타자, 답장 입력·보내기 눌림, 톱니바퀴 동그라미, AI 이름 바뀜, 영어 줄바꿈, 페이지 오류 없음. 남은 것: 1번 장면(부를 때만)은 움직임이 메뉴바 빛뿐이라 스크롤이 길어진 뒤 조금 심심함. 배포.
41. **설명 애니메이션 고침** (사용자: "누르면 물결나오는건 왜 넣은거야 빼", "option키 끝에 사각형 모서리가 튀어나와있어", "예 : ~~ … 이상한 선이 있어"): `site/story-canvas.js` 누르면 물결 삭제, 안내 글 "제목에 마우스를 대 보세요". ⌥ 키 모서리: CSS 바깥 그림자(`0 6px 0`, 눌림 빛 `0 0 30px`)가 요소 상자 밖이라 네모로 잘려 보였음 → `border-bottom` 두께 + 캔버스 빛, 메일 화면 그림자도 캔버스로. "예:" 상자 선: 마우스 흔들림이 띠마다 달라 테두리가 끊겨 보였음 → 흔들림은 제목·AI 이름만, 멈춰 있으면 통째로 그림. 흔들림 세기 16→10. 2배 해상도 캡처로 확인, 배포.
42. **설명 애니메이션 더 둔감하게 + 설치 안내도 HTML-in-Canvas 애니메이션** (사용자: "조금 더 스크롤 둔감하게 해주고 하단에 설치 방법 안내 여기에도 html in canvas로 애니메이션 넣어줘")
   - `site/story-canvas.js`: 장면당 2.2 → 2.8 화면, 따라가기 dt×2.5 → dt×2.
   - 추가 `site/install-canvas.js`(구조는 §8.11). `site/index.html`: `.hic-cv`/`.ic-*`/`.w-*` 등 CSS, 스크립트, `applyLang` 에서 `aideInstall.relang()`. `site/aide-web.js`: 설치·설정 도우미 질문이 애니메이션 단계로.
   - 검증: puppeteer(Chrome 158)로 1440×900 장면 11곳(들어오기, 받기 누름·막대, 끌기 중간·끝, 그래도 열기 전·후, 도우미 막대 중간·끝, 나가기) + 휴대폰 390×844 네 단계 캡처, 페이지·콘솔 오류 없음. 배포.
43. **이 페이지 Aide 말풍선이 두 겹으로 보임** (사용자 캡처: "말풍선이 2개가 겹쳐있지?"): 생각 중 "···"를 `.abubble::after` 로 붙였는데 `.glass::after` 가 마우스 반사광 층이라, 그 층이 글자를 품고 말풍선 모양으로 하나 더 보였음 → `<span class="dots">` 로 바꿈(**`.glass` 요소의 `::before/::after` 는 건드리지 말 것**). 말풍선에서 `lq`(굴절 필터)도 뺌. 캡처로 한 겹 확인, 배포.
44. **말풍선이 아직 두 겹** (사용자 캡처: "아직도 겹치는데?"): 43번은 진짜 원인이 아니었음. 질문 글을 `<span class="you">` 로 감쌌는데, 옛 대화 예시 섹션용 **전역 `.you`/`.aide` 스타일**(패딩·배경·테두리·둥근 모서리)이 남아 있어서 말풍선 안에 작은 말풍선이 생겼음. 설명 애니메이션 말풍선(`hc-say you/aide`)도 같은 스타일을 받고 있었음. → 클래스 이름 `aq`(이 페이지 Aide), `s-you`/`s-aide`/`s-ask`(설명 애니메이션)로 바꾸고, 쓰는 곳이 없는 `.talk`·`.turn`·`.you`·`.aide` CSS 삭제. 생각 중 상태에서 `.aq` 계산된 스타일이 배경·패딩·테두리 0 인 것 확인, 배포. **교훈: 43번에서 캡처를 '생각 중' 순간에 못 찍고 답 상태만 보고 고쳤다고 함 — 사용자가 말한 그 순간을 재현해서 확인할 것.**
45. **스크롤 조금 더 둔감하게** (사용자: "조금만 더 둔감하게"): 설명 애니메이션 장면당 2.8 → 3.3 화면, 설치 안내 단계당 2.4 → 2.9 화면. `node --check` 통과, 배포.

46. **Aide 새 기능 4개: 루틴·선택한 글/파일 넘기기·예약·최근 한 일과 되돌리기** (사용자: "Aide에 뭔가 더 추가할만한 기능이 있나" → 제안 6개 중 "1,2,3,4 ㄱㄱ")
   - 추가: `AideCore/Routines.swift`, `Schedules.swift`, `ActionLog.swift`, `AideTools.swift`, `Tests/AideCoreTests/RoutineScheduleTests.swift`(17개). 수정: `Agent.swift`(`toolUse` 에 `detail`), 세 파서, `ChromeBridge.swift`(aide_* 도구 연결), `PromptBuilder.swift`(지시문 두 줄 한/영, 지금 시각, `SelectionContext`), `SessionController.swift`(`routines`, `onActions`, `runInstruction`, selection), `Aide/ScreenGrab.swift`(`SelectionReader`), `AppDelegate.swift`(예약 타이머, 메뉴 실행·되돌리기), `MenuBarController.swift`(루틴·예약·최근 한 일 메뉴), `scripts/build-app.sh`(Info.plist Finder 허락 문구). 설계는 §8.12.
   - 왜 AI 도구로: 한국어 시간·이름 표현("30분 뒤", "매일 밤 11시", "방금 거 ○○로")을 직접 파싱하면 크고 잘 틀림 → AI 가 이해하고 도구로 파일에 쓰고, 앱은 실행만.
   - 검증: `swift test` 286개 통과. Aide Dev + Claude 실제 실행: "1분 뒤에 물 마시라고 알려 줘 + '시간 확인' 루틴 저장" → 두 파일에 저장됨 → 1분 뒤 `⏰ 물 마실 시간이에요` 뜨고 목록에서 빠짐(로그 확인). "시간 확인 해 줘" → 저장된 요청으로 답. "작업 폴더에 파일 만들어 줘" → `actions-dev.json` 에 `Write — …` 기록 → 되돌리기 부탁 문구 → AI 가 휴지통으로 옮김(파일 사라짐 확인). 선택 글 읽기는 뒤에 열어 둔 TextEdit 로 같은 AX 호출 확인(포커스 안 뺏음). MCP 도우미 `tools/list` 에 aide_* 확인. 정식 설치·재시작(본체 pid 83506), DMG 새로 만듦(374MB).
   - 미확인: Finder 선택 파일(허락 창이 떠야 해서 안 해 봄), Chrome 에서 선택한 글이 AX 로 읽히는지, 메뉴 클릭(루틴 실행·예약 취소·되돌리기 버튼) 자체, Codex·AGY 로 aide_* 도구 사용, 반복 예약이 실제로 다음 날 다시 울리는지(단위 테스트로만), 예약 소리·읽기를 귀로.

47. **메인 창** (사용자: "메인 GUI가 있으면 좋을 듯 없으니까 굉장히 싼티나 설정이나 대화 같은 그런 기능을 하는 메인 GUI로 다가 쌈뽕하게")
   - 추가 `Sources/Aide/MainWindow.swift`(구조는 §8.13). 수정: `AppDelegate`(`openMain`, 다시 열기, 메인 창 앞일 때 말풍선 숨김, 예약 울리면 창 새로고침), `MenuBarController`(Aide 열기·설정 메뉴), `main.swift`(`--render-main`), `Routines.key` 공개.
   - 검증: 빌드·테스트 286개 통과. `--render-main` 으로 네 화면(빈 상태 + `--sample` 채운 상태) 캡처해 확인. 정식 설치·재시작(본체 pid 85009), DMG 새로 만듦.
   - 미확인: 실제로 창을 열어 눌러 보기(창이 앞으로 오며 포커스를 가져가서 안 함 — §3-3), 창 안 물방울이 실제로 출렁이는지(캡처는 정지 화면), 대화 입력·멈춤, 설정 바꾸기·목소리 미리 듣기, 직접 예약 폼, Dock 아이콘 전환, 영어 화면.
   - 시험하다 배운 것: 예시 데이터를 진짜 `routines.json` 등에 쓰려다 막힘 → 설치된 Aide 가 그 파일을 읽어 실제로 울릴 수 있으니 스냅숏 안 메모리로만(`--sample`).

48. **메뉴바 아이콘 켜고 끄기** (사용자: "그 상단바에 넣는걸 on/off해서 쓸 수 있게 해줘"): `Settings.swift`(`showMenuBarIcon`), `main.swift`(시작 정책), `MenuBarController`(`applyIconVisibility`, "메뉴바에서 숨기기"), `AppDelegate.setMenuBarIcon`, `MainWindow`(설정 스위치, 닫을 때 정책, 스냅숏 `--tall`). 끄면 Dock 으로 — 아이콘이 없어도 다시 열 수 있게. 검증: 빌드·테스트 286개, `--render-main … --tall` 로 스위치 확인, 정식 설치·재시작, DMG. 미확인: 실제로 껐다 켜기(메뉴바·Dock 이 바뀌는 것)는 눈으로 안 봄.

49. **떠 있는 대화 창에서 ⌘C/⌘V 안 됨** (사용자: "이 떠있는 창에 왜 command c command v가 안되냐"): 원인 — 메뉴바 전용 앱이라 메인 메뉴(편집)가 없어서 단축키가 갈 곳이 없었다. `BubblePanel.swift` 에 `EditKeys`(⌘C/V/X/A/Z, ⇧⌘Z → 표준 동작) + 패널 `performKeyEquivalent`, `AppDelegate` 시작 때 숨은 편집·윈도우 메뉴(⌘W 닫기·⌘M 최소화·⌘Q). 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제로 창에 붙여 넣기(키를 쳐야 해서 사용자 확인).

50. **v1.1.0 출시** (사용자: "업데이트ㄱㄱ"): `VERSION` 1.0.0 → 1.1.0 커밋 후 `scripts/release.sh` → https://github.com/whrjsgnl03/Aide/releases/tag/v1.1.0 (Aide.dmg 389MB, 서명·버전 확인은 스크립트가 함). `releases/latest/download/Aide.dmg` 200 확인 → 사이트 다운로드 버튼도 자동으로 1.1.0. 1.0.0 을 깐 사람은 자동 업데이트(하루 한 번 확인)로 받는다. 이 맥의 정식 Aide 도 1.1.0 으로 다시 설치·재시작.

51. **Aide 가 혼자 꺼짐** (사용자: Chrome 확장 오류 화면 `ws://127.0.0.1:47821 … ERR_CONNECTION_REFUSED`): 확장 문제가 아니라 본체가 죽어 있었다. 충돌 보고서 `Aide-2026-12-07-163603.ips`·`-121220.ips` 둘 다 `WakeWordListener.startEngineIfPermitted` → `installTap` 의 NSException(기본 입력 장치 변경 → 다시 연결 중). 고침: 새 타깃 `Sources/ObjCCatch`(`AideTryObjC`), 호출어 듣기·⌥ 듣기의 `installTap` 을 감쌈, 호출어는 다시 시도. 검증: 따로 만든 실행 파일에서 틀린 형식 `installTap` 의 실제 예외를 잡고 살아 있음 확인, 빌드·테스트 286개, 정식 설치·실행(47821 다시 열림), DMG. 이어서: 고친 앱을 켜자 블루투스 이어폰(추의 Buds FE)이 연결돼 있어 내장 마이크 바꾸기가 형식 불일치 → 다시 → 구성 변경 … 무한 반복, 다음엔 `-10868` 시작 실패 → 바꾸기 실패 시 기본 입력으로 바로 돌아가게. 결과: '호출어 대기 시작 — 추의 Buds FE (16000Hz 1ch)' 후 안정, 확장 다시 연결. 미확인: 이어폰 연결·해제를 반복할 때, 이어폰 마이크로 "하이 에이드"가 잘 들리는지.

52. **이어폰으로 부르기 + 음질 지키기** (사용자: 고친 뒤 "지금 노래 음질 개지랄 났어" → 방법 고르기에서 "2번 ㄱㄱ" = 음악이 안 나올 때만 이어폰 마이크). #51 의 '바꾸기 실패하면 기본(이어폰) 마이크' 가 이어폰을 통화 모드로 만들어 유튜브 뮤직 음질을 망가뜨렸다. 구조는 §위 '블루투스 이어폰일 때 호출어 마이크'. 새 파일 `BuiltInMicCapture.swift`. 검증: 유튜브 뮤직(Chrome) 재생 중 감지(`com.google.Chrome.helper out 1`) → '호출어 대기 시작 — MacBook Pro 마이크 (이어폰 음질 보호)', `pmset -g assertions` 에서 Aide 는 BuiltInMicrophoneDevice 만, 이어폰은 Chrome 의 output 만 잡음(통화 모드 아님). 빌드·테스트 286개, DMG. 미확인: 음악을 멈추면 3초 뒤 이어폰 마이크로 바뀌는지·다시 틀면 돌아오는지(사용자 음악이라 내가 못 멈춤), 내장 마이크(AVCaptureSession)로 "하이 에이드" 인식, 사용자 귀로 음질 확인.

53. **그래도 먹먹함** (사용자: "...아직도 먹먹하냐"): 로그를 보니 이어폰 마이크 모드에서 Buds FE 가 통화 모드로 바뀌며 '오디오 구성 변경 → 다시 연결'을 1초마다 반복(09:50:24~40) → 음악이 나와도 늦게 빠져나옴. 고침: `earbudsWake` 기본 **꺼짐**(사용자 값도 꺼 둠), 이어폰 모드에서 20초에 3번 다시 연결되면 `earbudsUnstable` → 이어폰을 다시 끼울 때까지 맥 마이크만. 검증: 끈 직후 '이어폰으로 부르기 꺼짐 → 마이크 바꿈 … MacBook Pro 마이크', `pmset` 에 Aide 는 BuiltInMicrophoneDevice 만. 미확인: 사용자 귀로 음질.

54. **v1.1.1 출시** (사용자: "어쩔 수 없지 일단 지금 이대로 수정사항 올리자"): #51~53(마이크 바뀔 때 꺼짐, 이어폰 음질). 주의 — 앞서 사용자가 중단시킨 출시 명령이 VERSION 1.1.1 커밋(e5c1855)과 **빈 초안 릴리스**(수정 전 커밋 대상, 파일 없음)까지 만들어 둔 상태였다 → 초안 지우고 `scripts/release.sh` 다시. 결과: https://github.com/whrjsgnl03/Aide/releases/tag/v1.1.1 (대상 c164d65, Aide.dmg 388.9MB), API latest = v1.1.1, `latest/download` 리디렉트도 v1.1.1(처음엔 캐시로 1.1.0 이 보였음). 이 맥 정식 Aide 도 1.1.1. 남은 한계: Buds FE 에선 이어폰으로 멀리서 부르기 불가(맥 근처만).

55. **글로 물은 것도 읽기 + 떠 있는 창 음소거 버튼** (사용자: "텍스트로 친것도 말로 들을 수 있게 해줘 그리고 위에 새창 왼쪽에 음소거 버튼 만들어줘"): `SessionController.speakNew` 에서 `!currentTurnTyped` 조건 뺌(되물음 듣기 `onVoiceAnswer` 는 여전히 말로 물었을 때만). `ChatView` 머리의 새 대화 버튼 왼쪽에 스피커 버튼 — 누르면 `AideSettings.speakAnswers` 를 끄고(메뉴 "답 읽어 주기"와 같은 값) 읽던 것도 `speaker.stop()`, 음소거면 주황 `speaker.slash.fill`. 테스트 `typedAnswerIsNotSpoken` → `typedAnswerIsSpoken`. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 버튼 모양(스냅숏 없음)·실제로 눌러 보기·글 질문 답이 소리로 나오는 것(사용자 확인).

56. **문장마다 끊겨 읽음** (사용자: "왜 문장 문장을 끊어서 읽냐 킹받게"): 내장 목소리(Supertonic, 사용자 목소리 `local:M1`)가 만든 wav 마다 앞 581ms·뒤 546ms 무음 → 문장 사이 1.1초 끊김. `WAV.trimSilence`(앞 30ms·뒤 180ms만 남김)를 `SupertonicService.synthesize`·`--tts-test` 에 적용. 검증: 같은 문장 `--tts-test` 로 앞 29ms·뒤 180ms(길이 3.63→2.73초), 테스트 286개, 정식 설치·재시작, DMG. 미확인: 사용자 귀로 자연스러운지(말 끝이 잘리지 않는지).

57. **텍스트 창 → 물방울로 줄이기** (사용자: "텍스트 모드에서 음성 모드 에이드로 최소화 할 수 있도록 해줘"): `ChatView` 머리 ✕ 왼쪽에 `minus` 버튼 → `AppDelegate.minimizeTextMode`(`orbPinned = true`, `SessionController.minimizeTextMode` = textMode 끔, 하던 일·읽기는 안 멈춤 — ✕ 닫기와 다름). 줄여 둔 동안 `refreshBubble` 이 hidden/answered/error 에서도 물방울을 계속 띄움. 물방울 누르기 = 대화 창 다시(`openChat` 에서 unpin), 한가할 때 Esc = 물방울 치움. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제 눌러 보기(물방울이 뜨는 자리, 일하는 중 줄였을 때 진행 표시).

58. **음성 대화 뒤 물방울 계속 띄우기** (사용자: "음성 모드에서 대화에 성공했으면 그냥 계속 켜지게 해줘 끄고 싶으면 누르고 x 누르게 만들자"): `refreshBubble` 에서 음성 모드 답이 끝나면(`answered`, 글 있음, 알림 아님) `orbPinned = true` → #57 의 줄인 물방울과 같은 동작(계속 떠 있음, 누르면 대화 창, 거기서 ✕ 로 끔, 한가할 때 Esc 도 치움). 오류·⏰ 알림은 예전처럼 잠시 뒤 사라짐. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제 음성 대화 후 남아 있는지.

59. **텍스트 창 크기 조절** (사용자: "크기조정도 가능하게 해줘 텍스트 창"): 패널은 테두리 없는 `fittingSize` 방식이라 창 자체를 resizable 로 하지 않고 `ChatView` 오른쪽 아래에 끌기 손잡이(사선 3줄). 크기는 `@AppStorage` `chatWidth`(380~1400)·`chatHeight`(260~1100, 접힌 창은 너비만) 로 기억. 끌기 시작 때 `BubblePanel.pinTopLeft()` 로 왼쪽 위를 고정해 오른쪽 아래로 커지게. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제로 끌어 보기(부드러운지, 손잡이 위치).

60. **그림 빨리 그리기** (사용자: "어떻게 하면 AI가 그림을 더 빨리 그릴 수 있을까" → "일단 알잘해서 적용해봐"): §8.4 '빨리 그리기'. 고친 파일: `Draw.swift`(스트리밍 추출, `DrawLayout.flow/seq`), `PromptBuilder`(한·영 지시), `AppDelegate`(그림 로그), 테스트 6개 추가(292개). 검증(Aide Dev, Claude, 새 세션): "TCP 3-way handshake 그림판에" → `seq` 한 블록(도형 12개)이 질문 뒤 약 3초에 그려짐, 캡처로 겹침 없이 깔끔 확인(세로선은 마지막 메시지 아래에서 끊기게 고침). "커피 내리는 과정 순서도" → `flow` 7단계, 처음엔 줄바꿈 화살표가 대각선으로 길게 → 지그재그로 고쳐 다시 캡처 확인. 옛 세션(좌표 그림 많은 70개 대화)에선 AI 가 계속 좌표로 그렸다 → 그 경우도 도형 하나씩 바로 나타남(첫 도형 약 3초, 14개 다 그리는 데 +2초). 시험용 dev 세션·대화는 백업에서 되돌림. 정식 설치·재시작, DMG. 안 한 것: 화면 위 그림을 좌표 대신 요소 이름/글자로 가리키기(OCR·AX) — 다음 단계 후보.

61. **화면 그림이 글자와 안 맞음** (사용자 캡처 + "ㄱ지랄 아니 이거 안맞냐", AGY 가 통합과학 노트에 형광펜·번호를 그렸는데 왼쪽으로 밀림): §8.4 '화면 위 그림은 글자로 가리킨다'. 새 파일 `Sources/Aide/TextAnchor.swift`, `Sources/AideCore/TextMatch.swift`, `Draw.swift`(`AnchoredShape`), `Drawing.swift`(apply 에서 find 도형은 찾은 뒤 그림), `PromptBuilder`(screen 은 find 쓰라고), 테스트 5개(297개). 검증: ① 사용자 캡처 이미지로 오프라인 OCR — '강한 빛을 받는 잎은'·'개체 → 개체군 …'·'고산지대 주민의 많은 적혈구 수' 등 7개 상자가 글자에 정확히 붙음(이미지로 확인) ② Aide Dev(Claude, 새 세션) 실제 화면: "중요한 단어에 형광펜 + 설명" → 'localStorage' 에 형광펜·옆에 설명이 정확히 붙은 것 화면 캡처로 확인, 3번 연속 글자 읽기 약 1초·97줄·찾음. 고치며 만난 것: 창만 찍기는 Chrome 에서 1:1 아님 → 화면 전체, 늦은 이미지 풀기로 0줄, Vision 하위 상자 이상값. 시험용 dev 세션·대화 되돌림. 정식 설치·재시작, DMG. 미확인: AGY·Codex 가 find 를 잘 쓰는지(Claude 만 시험), 보조 모니터(주 화면만 읽음), 스크롤 중인 페이지(찍은 뒤 움직이면 어긋남).

62. **v1.2.0 출시** (사용자: "배포ㄱ"): #55~61(글 답 읽기, 음소거, 물방울로 줄이기·유지, 창 크기, 문장 끊김, 그림 빠르게·자동 배치·글자로 가리키기). https://github.com/whrjsgnl03/Aide/releases/tag/v1.2.0 (Aide.dmg 389MB), API latest = v1.2.0, `latest/download` → v1.2.0. 이 맥 정식 Aide 도 1.2.0 으로 다시 설치·재시작.

63. **말을 걸면 그림이 지워짐** (사용자: "말을 걸면 그림이 지워지네 이거 불편하다 수정해줘"): `SessionController` 의 `listeningStarted`(인자 `keepDrawings` 없앰)·`startTyping`·질문 보내기에서 `onClearDrawings` 뺌. 지우는 길: ✕ 그림 지우기·Esc·텍스트 창 ✕·AI 의 clear. 지시문(한·영)에 그림이 남는다는 것과 clear 쓰는 법. 테스트 2개 바꿈(`listeningKeepsDrawings`, `newQuestionKeepsDrawings`), 297개 통과. 정식 설치·재시작, DMG. 미확인: 실제로 그림 띄운 채 말 걸기, AI 가 바꿀 때 clear:true 를 잘 쓰는지.

64. **이어폰 연결 순간 또 먹먹** (사용자: "씨벌꺼 또 먹먹하네"): 이어폰 연결 전엔 호출어가 '기본 입력'(그때 내장 마이크)을 따라가는 AVAudioEngine 이었는데, Buds 가 붙자 기본 입력이 Buds 로 바뀌며 엔진이 **다시 연결되기 전 2초 동안 저절로 Buds 마이크로 옮겨 감** → 통화 모드(16kHz)로 바뀐 뒤 마이크를 놔도 16kHz 에 머묾. 고침: `AudioDevicePicker.builtInForWake()` — 기본 입력이 내장이거나 블루투스면 **항상 내장 마이크를 장치 지정으로**(`BuiltInMicCapture`) 연다(USB 마이크 같은 걸 기본으로 골랐을 때만 기본 입력). 이어폰 없을 때 '조용하면 이어폰으로' 전환 반복 막음. 검증: 테스트 297개, 정식 설치·재시작 후 'MacBook Pro 마이크 (내장 마이크 직접, 이어폰 음질 보호)', `pmset` 에 Aide 는 BuiltInMicrophoneDevice 만, Buds 출력 16000→44100Hz 로 돌아옴. 참고: ⌥ 누르고 말하기는 사용자 뜻대로 누르는 동안만 기본(이어폰) 마이크 — 떼고 1~2초 먹먹할 수 있음. 미확인: 이어폰을 새로 연결하는 순간 실제로 안 먹먹해지는지(사용자 확인).

### 2026-12-07 (Gemini 4 Neon)
1. **배포 사이트 첫 화면 레이아웃·다운로드 버튼·스크롤 안내 추가** (사용자 요청: 알림 받기 → 다운로드 버튼, 첫 화면 요소 조금 내리기, 아래 "스크롤을 통해 설명 듣기" + 화살표)
   - 수정: `site/index.html`
     - `.dl` 버튼이 Release 미확인 시 "GitHub에서 출시 알림 받기"로 바뀌지 않고 항상 **`Mac용 다운로드` / `Download for Mac`**(직접 다운로드 주소 `releases/latest/download/Aide.dmg` 또는 최신 Release 에셋 URL, `download="Aide.dmg"`)을 유지하도록 변경, `#prerelease` 배지 숨김 및 설치 1단계 문구 일치화.
     - `.hero-screen`(`min-height: calc(100svh - 70px)`, `flex-direction: column`, `.hero { margin: auto 0; }`, 좌우 패딩 24px 유지)으로 첫 화면 요소를 세로 중앙 쪽으로 내림.
     - 첫 화면 하단에 `.scroll-cue`(`"스크롤을 통해 설명 듣기"` / `"Scroll to see how it works"` + 부드럽게 위아래로 움직이는 화살표 SVG, 클릭 시 `#story` 이동, `prefers-reduced-motion` 존중) 추가.
   - 검증: 인라인 JS `node --check` 통과, headless Chrome 1440×900·모바일 캡처로 중앙 배치·다운로드 버튼·스크롤 안내·좌우 여백 확인, Vercel 프로덕션 배포 및 GitHub 커밋·푸시. (GitHub Release `v1.0.0` 자체는 규칙 §3-10에 따라 사용자 확인 후 올리기로 보류)
2. **스크롤 안내 화살표 다듬기** (사용자: "화살표가 조잡하냐")
   - 수정: `site/index.html` — 일반 두꺼운 화살표 아이콘을 얇은 1px 세로 그라데이션 선(`.scroll-stem`) 위로 청록→보라 빛줄기가 흐르고 아래에 가느다란 V 꺾쇠(12×7, `stroke-width 1.4`)가 이어지는 미니멀 디자인으로 교체.
   - 검증: headless Chrome 1440×900 캡처로 확인, Vercel 배포 및 GitHub 커밋·푸시.
3. **GitHub 첫 Release `v1.0.0` 공개 및 직접 다운로드 활성화** (사용자 요청: "누르면 그냥 다운로드 할 수 있게")
   - 실행: `scripts/release.sh` → `dist/Aide.dmg`(389MB, 버전 1.0.0, `Aide Self Sign` 서명 검증 통과)를 `https://github.com/whrjsgnl03/Aide/releases/tag/v1.0.0` 로 발행.
   - 수정: `site/index.html` 바닥글에서 "첫 버전 준비 중" 문구 제거(한/영) 후 Vercel 재배포 및 GitHub 커밋·푸시.
   - 검증: `curl -sI -L .../releases/latest/download/Aide.dmg` → `HTTP/2 200`, `content-disposition: attachment; filename=Aide.dmg`, `388519424 bytes` 확인; GitHub API `/releases?per_page=10` 에서 `v1.0.0`·`389 MB` 정상 응답 확인.
4. **GitHub `README.md` / `README.ko.md` 전면 리디자인** (사용자 요청: "md파일 더 꾸며줘 좀 조잡하다")
   - 수정: `README.md`, `README.ko.md` — 앱 아이콘(`site/assets/icon-512.png`) 중앙 히어로 + `Aide.dmg` 원클릭 다운로드·웹사이트·플랫폼/Swift/MIT/언어 배지, 이모지 10줄 표 → 깔끔한 2열 하이라이트 그리드, GitHub 알림 콜아웃(`[!IMPORTANT]`/`[!NOTE]`), 설정 도우미 실제 스크린샷(`site/assets/setup-en.png`, `setup-ko.png`), `<kbd>` 단축키 표, 메뉴·빌드/폴더 구조는 접히는 `<details>`로 정리.
   - 검증: GitHub 푸시 완료 (`README.md`, `README.ko.md`, `AGENTS.md`). 실제 GitHub 웹 렌더링은 저장소 페이지에서 확인.
5. **웹사이트 자동 스크롤 기능 추가** (사용자 요청: 기본 자동 스크롤, 직접 스크롤 시 멈추고 옆에 자동 스크롤 버튼 생성)
   - 추가: `site/auto-scroll.js`. 수정: `site/index.html` (`.autoscroll` 유리 알약 버튼 CSS·HTML·`applyLang` 연동·스크립트 로드).
   - 동작: 페이지 로드 1.4초 뒤 자동 스크롤 시작(HTML-in-Canvas 구간은 장면당 7~8초 비례 속도, 일반 구간 115px/s, `behavior: "instant"`). 휠·터치·키·드래그·체험판/메뉴 클릭 시 즉시 멈추고 오른쪽 아래에 `▶ 자동 스크롤`(`Auto-scroll`) 버튼 표시, 클릭 시 재개(맨 아래면 맨 위부터).
   - 검증: Chrome DevTools Protocol 실브라우저 테스트로 ① 자동 시작·스크롤 진행 ② 휠 이벤트 시 즉시 정지+버튼 표시 ③ 한/영 전환 ④ 버튼 클릭 시 버튼 숨김+스크롤 재개 및 1440×900 캡처(겹침 없음) 확인. Vercel 배포 및 GitHub 커밋·푸시.
6. **자동 스크롤 속도 약 2.3배 빠르게 조정** (사용자: "야 너무 느리다")
   - 수정: `site/auto-scroll.js` — 시작 대기 1.4초 → 0.6초, 일반 구간 115 → 280px/s, `#story`/`#install` 애니메이션 구간 `0.44H`/`0.42H` → `0.95H`/`0.9H`/s (장면당 약 3.2~3.5초), 가속 응답 `dt×3.2 → dt×6`. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
7. **"뭐가 달라요?" 하나씩 등장 + 나머지 전 요소 스크롤 애니메이션 적용** (사용자 요청)
   - 추가: `site/scroll-reveal.js`. 수정: `site/index.html` (`.cmp-pin`, `.me.lit`, `.sr-ready [data-sr]` CSS 및 스크립트 로드), `site/auto-scroll.js` (`#compare.cmp-pinned` 구간 속도 `0.45H`/s), `site/aide-web.js` (`"Siri랑 뭐가 달라?"`가 `window.aideCompare.top()`으로 이동).
   - 동작: `#compare`는 데스크톱 sticky 고정 구간에서 제목 → Siri → AI 챗봇 앱 → Aide(빛 강조 + 앞 카드 살짝 눌러 대비)가 스크롤에 맞춰 하나씩 등장(모바일은 고정 없이 순차 등장). `#need` 각 항목, `#faq` 각 질문, `.final`, `footer` 및 폴백 카드까지 모든 요소가 스크롤 진행도에 맞춰 부드럽게 떠오름.
   - 검증: Chrome DevTools 실브라우저 검증으로 단계별 opacity(0 → Siri → Siri+챗봇 → 3장+Aide `.lit` → 하단 1.00) 및 1440×900 캡처 3장 확인, `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
8. **글래스 배경 패널 자체 스크롤 등장 강화 + 추가 사용 사례 4종 HTML-in-Canvas 애니메이션** (사용자 요청: 필요한 것/권한과 안전·아래 글래스 배경 자체가 똑같이 나타나게, 기존 애니메이션 건드리지 말고 다른 케이스 추가)
   - 추가: `site/cases-canvas.js` (4개 장면: Chrome 논문 3줄 요약, 그림판 TCP 3-way 화살표 드로잉, Finder 다운로드 날짜별 정리, 코드 오류 빨간 테두리+`guard` 수정).
   - 수정: `site/scroll-reveal.js` (`#need`·`#faq`·`.final` 글래스 패널 자체를 `dy: 72, scale: 0.92 → 1, opacity: 0 → 1`로 통일), `site/index.html` (`#cases` 섹션·CSS·한/영 문구·`aideCases.relang()`), `site/auto-scroll.js` (`#cases` 구간 속도 `0.9H`/s). 기존 `story-canvas.js`·`install-canvas.js` 미수정.
   - 검증: `node --check` 통과, Chrome DevTools 실브라우저에서 4개 장면 모두 1440×900 캡처 및 `#need` 글래스 패널 `opacity 0.289 / scale 0.943` → `1.0 / 1.0` 전환 확인(예외 0건). Vercel 배포 및 GitHub 커밋·푸시.
9. **자동 스크롤 속도를 중간 지점으로 미세 조정** (사용자: "요거는 너무 빠르다")
   - 수정: `site/auto-scroll.js` — 시작 대기 0.6초 → 0.9초, 일반 구간 280 → 180px/s, `#story`/`#cases`/`#install` `0.95/0.9/0.9H` → `0.62/0.56/0.58H`/s (장면당 약 5초), `#compare` `0.45H → 0.34H`/s. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
10. **자동 스크롤 속도 한 단계 올림 (장면당 ~4초)** (사용자: "아잇 또 너무 느려")
    - 수정: `site/auto-scroll.js` — 시작 대기 0.7초, 일반 구간 235px/s, `#story`/`#cases`/`#install` `0.78/0.74/0.74H`/s (장면당 약 4초), `#compare` `0.40H`/s. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
11. **1번(`#story`)·2번(`#cases`)·설치(`#install`) 애니메이션 속도·감도 완전 통일** (사용자: "1번 애니메이션이랑 2번 애니메이션이랑 왜 속도가 다르냐")
    - 원인: 2번(`cases-canvas.js`)이 `BAND=2.9`·`dt×2.4`였고 1번(`story-canvas.js`)은 `BAND=3.3`·`dt×2`여서 수동/자동 스크롤 모두 2번이 더 빨랐음.
    - 수정: `site/cases-canvas.js`를 `BAND=3.3`·`dt×2`로 1번과 완전히 맞추고, `site/auto-scroll.js`도 `#story`/`#cases` `0.78H`/s, `#install` `0.685H`/s로 세 애니메이션 모두 장면당 `4.23초`로 통일. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
12. **v1.1.0 새 기능(메인 창·루틴·예약·선택 글/파일·한 일/되돌리기·메뉴바 아이콘 토글) 웹사이트 및 README 반영** (사용자: "음 반영 ㄱㄱ")
    - 추가: 실제 앱 오프스크린 렌더(`--render-main ... --sample`, 1280px 리사이즈) 6장 — `site/assets/main-{auto,activity,settings}-{ko,en}.png` (`chat` 탭은 실제 사용자 대화가 포함돼 제외·삭제).
    - 수정: `site/index.html`(`#workspace` v1.1 유리판 섹션 + 3탭 실제 스크린샷 전환 + 2×2 핵심 설명 + 한/영 문구), `site/scroll-reveal.js`(`#workspace` 글래스 패널 동일 등장 적용), `site/aide-web.js`(루틴/예약·한 일/되돌리기·메인 창/메뉴바 숨기기 질문 응답 추가), `site/auto-scroll.js`(`#wsTabs` 클릭 시 자동 스크롤 정지), `site/assets/og.png`(v1.1.0 최신 첫 화면 1200×630으로 갱신), `README.md` / `README.ko.md`(v1.1 하이라이트·메인 창 스크린샷·단축키 `⌘O`/`⌘,`·메뉴 참고 반영).
    - 검증: `node --check` 통과, Chrome DevTools로 `#workspace` 글래스 등장·탭 전환·영어 이미지 전환·예외 0건 확인 및 캡처 육안 검수. Vercel 배포 및 GitHub 커밋·푸시.
13. **대기 상태 CPU 사용량 대폭 절감 (47% → 6~7%)** (사용자: "가만히 있는데도 CPU를 35~46% 먹는다")
    - 원인: ① `LiquidOrb.swift:101` 등 `TimelineView(.animation)`이 프레임 제한 없이 최대 120Hz로 CoreGraphics CPU 그리기를 반복(전체 샘플의 ~56.5%, `CABackingStoreUpdate_` 21.9%) ② `DropletShape` 128점 경로를 프레임당 6번 중복 계산 ③ `ChatView` 작은 아이콘·`MainWindow`·`Onboarding`도 제한 없는 `TimelineView` ④ `WakeWordListener.checkPlayback()`이 이어폰이 없거나 `earbudsWake`가 꺼진 상태에서도 0.5초마다 `AudioDevicePicker.otherAppsPlayingAudio()`를 호출(약 2.4%).
    - 수정:
      - `Sources/AideCore/DropletPhysics.swift`: `dt` 1/30s 상한 제거(최대 0.25s) + 1/60s 단위 분할 적분 + `√(refDt/chunkDt)` 잡음 분산 보정으로 12fps·30fps·60fps 속도·진폭 완전 동일화. `DropletPhysicsTests.swift`에 프레임레이트 불변 테스트 2건 추가.
      - `Sources/Aide/LiquidOrb.swift`: `WindowVisibilityObserver`(`occlusionState`·최소화·닫힘·`isVisible` KVO) 추가, 가변 FPS `TimelineView`(대기 12fps / 말하기·작업·듣기·생각·호버·포인터 접근·찌르기 직후 1.5초·드래그 30fps / 숨김·가려짐 `.paused`), `DropletShape` 128→64점 + 프레임당 1회 `Path` 캐싱, `DropletBlur` 제외 레이어 `.drawingGroup()` Metal GPU 합성.
      - `Sources/Aide/Orb.swift`, `MainWindow.swift`, `Onboarding.swift`: `ChatView` 작은 아이콘 정적 렌더(TimelineView 제거), `legacyBody` 12/30fps + 64점, `Aurora` 12fps + 가림 정지, `ThinkingDots` 15fps + 가림 정지, `FillingDrop` 24fps + 가림 정지.
      - `Sources/Aide/WakeWordListener.swift`, `BuiltInMicCapture.swift`: `BuiltInMicCapture`는 `"하이 에이드"` 호출어가 켜져 있을 때만 동작(끄면 미실행, Option 길게 누르기는 별도 `SpeechInput`으로 독립). 이어폰 호출어 꺼짐/이어폰 미연결 시 `otherAppsPlayingAudio()` 폴링 생략, `BuiltInMicCapture` `AVAudioFormat` 캐싱.
      - `Sources/Aide/AppDelegate.swift`: 개발용 `AIDE_SHOW_ORB=1` 훅 추가.
    - 검증: `swift test` 299개(68개 스위트) 통과. 설치된 정식 `Aide.app`(PID 27126, 종료 안 함)과 동일 조건(대기·물방울 보임·호출어 켜짐)에서 `Aide Dev` 측정 비교: `top -l 4` **47.1~47.6% → 6.3~7.7%**(호출어 꺼짐 4.6~5.2%, 물방울 숨김 0.0%). `sample` 3초 비교에서 `CA::Transaction::flush` 56.5%→7.0%, CoreGraphics CPU 그리기 21.9%→0.5%, `otherAppsPlayingAudio()` 2.4%→0.0%. `Aide Dev` 물방울 0.5초 간격 캡처 2장으로 외형·출렁임 유지 확인(마우스 끌림·찌르기 체감은 설치 후 직접 확인 필요). `dist/Aide.dmg` 재빌드, 커밋·푸시(Release 미생성).
14. **GitHub Release `v1.2.1` 발행 및 로컬 설치본 갱신** (사용자 요청: "ㄱㄱ")
    - 수정: `VERSION` `1.2.0 → 1.2.1` (`5fc41ee`), `scripts/release.sh` 실행 → `dist/Aide.dmg`(383MB, `Aide Self Sign` 서명·버전 검증 통과)를 `https://github.com/whrjsgnl03/Aide/releases/tag/v1.2.1`로 발행.
    - 검증: `releases/latest/download/Aide.dmg` 리다이렉트·HTTP 200 확인, 로컬 `~/Applications/Aide.app` `1.2.1`로 설치·재시작 확인.

### 2026-12-09 (Gemini 4 Neon)
1. **`cua-driver` 완전 제거 및 내장 초고속 접근성(AX) Computer-Use (`aide-mac`) 구현**
   - 설계·계획: `docs/superpowers/specs/2026-12-09-native-computer-use-design.md`, `docs/superpowers/plans/2026-12-09-native-computer-use.md`.
   - 추가: `Sources/AideCore/AXTree.swift`, `Sources/AideCore/MacMCP.swift`, `Sources/Aide/NativeScreenCapture.swift`, `Sources/Aide/MacAutomationEngine.swift`, `Tests/AideCoreTests/AXTreeTests.swift`, `Tests/AideCoreTests/MacMCPTests.swift`.
   - 수정: `Package.swift`·`scripts/build-app.sh`(최소 macOS 14.0 상향), `ChromeHub.swift`(`mac-tool` 라우트·영속 WebSocket `MacMCPRunner`·`AgyMCPConfig`), `main.swift`(`--mac-mcp`), `ScreenGrab.swift`(질문 시 접근성 프리-스냅샷), `TextAnchor.swift`(인메모리 `ScreenCaptureKit` OCR), `ClaudeBackend`/`CodexBackend`/`AgyBackend`/`BackendFactory`/`PromptBuilder`/`SessionController`/`ToolKind`, `Permissions`/`Connections`/`MenuBarController`/`Onboarding`/`MainWindow`/`AppDelegate`(`cua-driver` 설치·권한·세션 완전 제거, Aide 자체 화면 기록 선택 권한 안내), `README.md`/`README.ko.md`.
   - 검증: `swift test` **313개(70개 스위트)** 통과. `PATH=/usr/bin:/bin`(`cua-driver` 숨김) 환경에서 `Aide Dev` + `Aide --mac-mcp` 종단간 실측: `tools/list` 0.4ms(14도구), 영속 WebSocket `mac_apps` 3.9ms, `mac_windows` 26.5ms, `mac_read` 67.3ms(603자 압축 AX 트리), `mac_batch`(2단계) 4.7ms, `mac_screenshot` 67.1ms(JPEG+base64).
2. **Aide 물방울 에이전트 커서 + 파동 오버레이 (`AgentCursor`) 추가** (사용자 요청: "얘 마우스는 없는거?" → 옵션 2 선택)
   - 추가: `Sources/Aide/AgentCursor.swift` (`.nonactivatingPanel` + `ignoresMouseEvents = true` + GPU `CALayer` 커서·물방울 그라데이션 테두리·액션 뱃지·이중 파동 링·대상 요소 테두리 하이라이트·드래그 점선 궤적·멀티모니터 좌표 매핑·이중 자동 숨김).
   - 수정: `Sources/Aide/MacAutomationEngine.swift`(`mac_press`, `mac_set_value`, `mac_scroll`, `mac_click`/드래그, `mac_type`에 비차단 `DispatchQueue.main.async` 연동), `Sources/Aide/AppDelegate.swift`(`session.onTurnEnded`·`escape()`에서 즉시 숨김), `Sources/AideCore/SessionController.swift`(주석 갱신).
   - 검증: `swift test` **313개(70개 스위트)** 통과, `scripts/build-app.sh --dev` 빌드·서명 성공, `Aide Dev` 재실행(PID 확인) 후 `Aide --mac-mcp` `mac_scroll(amount: 0)` 실측 47.1ms 정상 응답 확인. 실제 화면의 움직임·색감·자동 숨김 체감은 사용자가 `Aide Dev`에서 직접 확인.
3. **물방울 → 친근한 GPU Aide 컴패니언 (`AideCompanion`) 교체** (사용자 요청: 물방울 12fps 끊김 해소 + 초저 CPU + 모델 로고 대신 친근한 Aide 고유 캐릭터)
   - 추가: `Sources/Aide/AideCompanion.swift` — SwiftUI `TimelineView`·CPU 경로 그리기를 완전히 제거하고 순수 CoreAnimation(`CALayer` · `CAGradientLayer` · `CAShapeLayer` · `CAAnimation`)으로 WindowServer GPU에서 60~120fps 부유·호흡·바닥 그림자 동기화·continuous superellipse 무지개 테두리 회전·자연스러운 눈 깜박임·마우스 시선 추적·호버/클릭 미소(`^ ^`+볼터치+파동)·평소 눈만 깔끔하게 표시하고 듣기·말하기 때만 5막대 실시간 음성 파형이 나타나는 구조로 완성(초기 이마 `A` 마크·대기 중 입 파형은 사용자 피드백으로 제거, `ca8ef20`·`9f1f404`). 창이 숨겨지거나 가려지면 `layer.speed = 0` + 타이머 정지로 CPU·GPU 0%.
   - 수정: `Sources/Aide/Orb.swift` — 큰 `OrbView`(음성 도우미 96pt · 메인 창 64pt)는 모델 로고 대신 `AideCompanion`을 표시하고, 대화방 목록·헤더의 작은 아이콘(`size < 40`)만 AI 모델 로고 유지.
   - 검증: `swift test` **313개(70개 스위트)** 통과, `--render-main` 오프스크린 캡처 2회 확대 검수(테두리 continuous 곡률·광택 경계·5막대 파형 다듬기 반영), `AIDE_SHOW_ORB=1`로 `Aide Dev`(PID 58893, 호출어 켜짐·컴패니언 표시) 실측 `top -l 4` **CPU 2.3~2.9%** 달성(기존 물방울 47% → 12fps 6.3~7.7% → 60~120fps GPU 2.3~2.9%). 실제 화면의 60~120fps 부드러움·호버 미소·시선 추적·말할 때 파형은 `Aide Dev`에서 직접 확인.
4. **`aide-chrome` v2 초고속·호환성 업그레이드** (사용자 요청: `aide-mac` 알고리즘을 Chrome 확장에도 적용)
   - 수정: `Resources/ChromeExtension/background.js`(open Shadow DOM + `allFrames` iframe 재귀 탐색 및 글로벌 ref 매핑, 고정 300/400ms 대기 → `settleSmart` 45/60ms, 클릭·입력 후 새 모달/알림 미니 요약, `chrome_batch` 최대 20단계, `compact` 프리-스냅샷 모드, 인페이지 Aide 물방울 파동), `Sources/Aide/ChromeHub.swift`(`ChromeMCPRunner` 영속 WebSocket + `captureActiveTabSnapshot`), `Sources/Aide/ScreenGrab.swift`(Chrome 활성 시 DOM 프리-스냅샷 우선), `Sources/AideCore/ChromeBridge.swift`(`chrome_batch`·`max_elements`·`wait_ms`), `Sources/AideCore/PromptBuilder.swift`(Chrome DOM 프리-스냅샷·`chrome_batch` 규칙), `Tests/AideCoreTests/ChromeBridgeTests.swift`(테스트 2건 추가).
   - 검증: `swift test` **315개(70개 스위트)** 통과, `node --check background.js` 통과, `build-app.sh --dev` 빌드·서명 및 `Aide Dev` 재실행 후 `--chrome-mcp` 영속 WebSocket 실측(`tools/list` 0.6ms, 1차 호출 26.9ms → 2차 재사용 **0.3ms**). 실제 Chrome 탭 내 Shadow DOM·iframe·리플 동작은 `Aide Dev` 확장(`ChromeExtension-dev`) 로드 또는 정식 설치 자동 리로드 후 확인 필요.
5. **v1.3.0 정식 반영 — 설정 도우미·README·웹사이트 갱신, `main` 병합, 로컬 설치 및 Release 발행**
   - 수정: `Sources/Aide/Onboarding.swift`(물방울 `FillingDrop` 제거 → 친근한 GPU `AideCompanion` + 3단계 그라데이션 진행 막대 + 내장 접근성·Chrome 안내 문구 갱신), `README.md`/`README.ko.md`(내장 `aide-mac`·에이전트 커서·`AideCompanion`·`aide-chrome` v2·macOS 14+ 반영), `site/index.html`/`site/aide-web.js`(`cua-driver` 제거·macOS 14+·새 설정 도우미/메인 창 스크린샷 8장 교체·Vercel 배포 `https://aide-mauve.vercel.app`), `VERSION` `1.2.1 → 1.3.0`.
   - 검증: `swift test` **315개(70개 스위트)** 통과, 새 `setup-{ko,en}.png`·`main-*-{ko,en}.png` 육안 검수, `node --check site/aide-web.js` 통과, Vercel 프로덕션 배포 성공, `main` 병합·정식 `~/Applications/Aide.app` 설치·재시작 및 `scripts/release.sh`로 `v1.3.0` 발행.
6. **v1.3.1 핫픽스 — Discord(`contenteditable`/Slate.js) 확장 전송 보강, 프리-스냅샷 입력칸 최우선 배치, Aside 브라우저 지원**
   - 원인: ① `ScreenGrab`·`PromptBuilder`가 `Google Chrome`만 지목해 Aside(`at.studio.AsideBrowser`)에서 프리-스냅샷이 AX로 빠지고 AI가 마우스 폴백을 택함 ② Discord 같은 대량 요소 페이지에서 `compact` 75개 상한이 맨 아래 채팅 입력칸을 잘라냄 ③ `pageType`이 Slate.js `contenteditable` 입력 직후 0ms 동기 `Enter`를 보내 전송이 무시되고 거짓 성공 반환.
   - 수정: `Resources/ChromeExtension/background.js`(`compact`에서 화면 안 입력칸 최우선 정렬, `contenteditable` 커서 보정 + 70ms Slate 반영 대기 + 완전한 `Enter`/`beforeinput`/전송 버튼 폴백 + 실제 전송 확인), `Sources/Aide/ScreenGrab.swift`(Chrome·Aside·Arc·Brave·Edge 번들 ID 지원), `Sources/AideCore/PromptBuilder.swift`(Chrome·Aside 등 브라우저 확장 우선 명시), `Tests/AideCoreTests/ChromeBridgeTests.swift`, `VERSION` `1.3.1`.
   - 검증: `swift test` **315개(70개 스위트)** 통과, `node --check background.js` 통과, 정식 `~/Applications/Aide.app` `1.3.1` 설치·재실행 후 확장 자동 리로드 및 Discord 탭 프리-스냅샷에서 `[127] textbox "@조현우에 메시지 보내기"` 2번째 줄 최우선 배치 실측 확인, GitHub Release `v1.3.1` 발행.

### 2026-12-10
1. **GitHub 기본 README를 한국어로 전환** (사용자 요청)
   - 변경: `README.md`(영어) → `README.en.md`, `README.ko.md`(한국어) → `README.md`로 교체하고 두 문서의 언어 전환 배지 링크 갱신 후 `origin/main` 푸시.
2. **웹사이트(`site/`) v1.3.1 실제 기능 동기화 및 재배포** (사용자 요청)
   - 수정: `site/index.html`(`#workspace` v1.3 6카드 그리드에 내장 접근성·에이전트 커서·Chrome/Aside 확장 v2·GPU 컴패니언 추가, `#story`·`#cases`·`#need`·`#faq` 한/영 문구에 Aside 브라우저 지원 반영, 체험판 커서 `.acursor`를 실제 물방울 그라데이션 스타일로 통일), `site/aide-web.js`(속도·에이전트 커서·접근성·Chrome/Aside 브라우저 질문 응답 추가), `site/assets/main-*-{ko,en}.png`(설치된 `Aide 1.3.1`로 6장 재렌더해 좌하단 버전 표시 `1.3.1` 동기화).
   - 검증: `node --check site/aide-web.js` 통과, `vercel deploy --prod --yes`로 `https://aide-mauve.vercel.app` 배포 및 `origin/main` 푸시.
3. **`#workspace` ("한눈에 보고, 이름 하나로 반복해요") HTML-in-Canvas 스크롤 애니메이션 추가** (사용자 요청)
   - 추가: `site/workspace-canvas.js` (4장면 · `BAND=2.9` · `dt×2` — ① 루틴·예약 `실행` 클릭+이중 파동 ② 한 일 `되돌리기` 클릭+파동 ③ 내장 접근성·Chrome/Aside 직독 `[e1]`/`[127]` 에이전트 커서 ④ 설정·AI 전환 & 좌상단 `AideCompanion` GPU 강조, 미지원·움직임 줄이기 시 기존 `.ws` 유리판 폴백 유지).
   - 수정: `site/index.html`(`.hic-ws-on` 스타일·`relang()`·스크립트 로드), `site/auto-scroll.js`(`#workspace` `0.685H`/s 속도 연동 — 전 애니메이션 장면당 4.23초 통일), `site/scroll-reveal.js`(`hic-ws-on` 폴백 분기), `site/aide-web.js`(`window.aideWorkspace.top(0..3)` 연동).
   - 검증: `node --check` 4개 스크립트 통과, Headless Chrome CDP(`--enable-blink-features=CanvasDrawElement`) 1440×900 4장면 전부 캡처·육안 검수(예외 0건, 버튼 좌표 정렬 및 샘플 텍스트 익명화 반영), Vercel 프로덕션 배포 및 `origin/main` 푸시.
4. **v1.3.2 핫픽스 — Chrome + Aside 다중 브라우저 동시 확장 연결 지원 (빨간 `!` 깜빡임 수정)**
   - 원인: Google Chrome과 Aside 두 브라우저에 모두 Aide 확장이 켜져 있는데, `ChromeHub`가 단일 `ext` 연결만 유지하고 새 연결이 올 때마다 기존 연결을 끊어(`old.cancel()`) 초당 3회 서로 밀어내는 무한 재연결 루프 발생.
   - 수정: `Resources/ChromeExtension/background.js`(프로필별 영구 `aideClientId` 전송 + `focused` 초기 상태 및 `chrome.windows.onFocusChanged` 포커스 동기화), `Sources/Aide/ChromeHub.swift`(`exts: [String: NWConnection]` 다중 동시 연결, `activeExtId` 포커스 추적, `tabOwners` 탭별 자동 라우팅, 다중 브라우저 시 `chrome_tabs` 병렬 합산), `VERSION` `1.3.2`.
   - 결과(2026-12-11 Claude 가 확인해 보탬 — 이 항목엔 검증 기록이 없었다): 커밋 `834bd67`, GitHub Release `v1.3.2` 발행(2026-12-10 14:59), 이 맥 정식 Aide 1.3.2.

### 2026-12-11 (Claude Opus 5.5)
65. **AGENTS.md 다시 대조** (사용자: "지금 AGENT.md 다시 확인해봐"): 12-07 이후 Gemini 커밋(v1.2.1~1.3.2)과 코드 대조. 내 #63·#64(그림 유지, 호출어 내장 마이크 직접)는 코드에 그대로 남아 있음 — Gemini 가 `checkPlayback` 가드 정리·`BuiltInMicCapture` 형식 캐시만 보탬(동작 같음). 문서 고침: 머리말 날짜, §3 번호 순서(9·10), §5 파일 표에 `TextMatch`·`TextAnchor`·`BuiltInMicCapture`·ObjCCatch 추가, §8.4 `find` 캡처가 `cua-driver` → `NativeScreenCapture` 로 바뀐 것, §8.5 큰 화면은 `AideCompanion` 이라는 안내, §8.9 설정 도우미 단계(`cua-driver` 단계 없음·화면 기록 선택)와 디자인, §12-5 완료 표시, §14 12-10 #4 에 빠진 결과(릴리스·설치 버전). 코드 변경 없음.

### 2026-12-12 (Claude Opus 5.5)
66. **README 에 검은망고 배지** (사용자가 검은망고에서 받은 배지 HTML 을 주며 "Aide github 페이지에 추가해줘"): `README.md`·`README.en.md` 머리의 다운로드·웹사이트 배지 줄 아래에 따로 한 줄(220×48 이라 shields 배지와 높이가 달라 같은 줄에 안 넣음). 받은 코드의 줄바꿈 공백만 지우고 처음엔 받은 주소 그대로(`ww.mangomarket.ai.kr`) 올렸다가 사용자 캡처에서 그림이 깨져 `www.mangomarket.ai.kr` 로 고침. 검증: 작업 환경에서 그 사이트에 못 닿아 그림이 뜨는지는 사용자 확인. 코드 변경 없음 → DMG 안 만듦.
67. **AI 를 바꿔도 설정 화면 모델이 그대로 → v1.3.3 핫픽스** (사용자 캡처: Claude 에서 AGY 를 눌렀는데 사이드바는 'AGY · Gemini 4 Hydrogen' 인데 설정의 AI 선택은 Claude, 모델은 'Opus'): **진짜 원인 — 설정 화면이 그릴 때(body) `Keychain.read` 로 `/usr/bin/security` 를 실행하고 `waitUntilExit()` 로 기다렸다.** 이 기다림이 그리는 도중 런루프를 돌려서 SwiftUI 가 그 뒤로 `SettingsPane` 을 다시 계산하지 않았다(`MainView`·`Sidebar`·`AutomationPane` 은 정상). 그래서 AI·모델뿐 아니라 메뉴바에서 바꾼 목소리·생각 수준, 권한 상태 점, 업데이트 상태도 설정 화면에선 안 바뀌었다. 찾은 법: `--render-main` 에 임시 출력(커밋 안 함)을 넣고 그룹을 하나씩 빼 봄 → 목소리 그룹 → 키체인 읽기를 빼면 정상. 고침: ① `Keychain` 이 없는 키도 기억(save·delete 때 지움) ② `MainModel.init` 에서 키체인을 미리 읽어 둠(그리기 전에) — 한 번이라도 그리는 도중 실행되면 망가져서 ②가 꼭 필요. 처음에 넣었던 `.id(provider)` 땜질은 뺐다. 덤: 설정 '답 읽어 주기' 설명이 #55 이후 틀려 있던 것("글로 물은 건 조용히") 고침. 검증: 같은 재현(Claude·Opus → AGY)에서 tick 마다 다시 그려지고 캡처에 AGY·'Gemini 4 Hydrogen', `swift test` 315개. **교훈: SwiftUI body 안에서 Process·`waitUntilExit`·동기 런루프 돌리기 금지 — 값은 모델에 미리 읽어 두기.** 스냅숏을 여러 개 동시에 돌리거나 `timeout` 으로 감싸면 `screencapture` 에서 멈출 때가 있다 — 하나씩.

### 2026-12-13 (Claude Opus 5.5)
68. **폰 원격 (안드로이드 앱 + 중계 서버)** — 계획 Task 1~10, 구조는 §8.14 (사용자: 밖에서 폰으로 맥 Aide 부리기, 끝까지 암호화·QR 한 번·로그인 없음). 브랜치 `feature/mobile-remote`(작업 트리 `~/Developer/Aide-mobile`). 마지막 단계에서 한 것: FCM 푸시(설정 파일 없는 빌드도 되게 플러그인 없이), 연결 뒤에 온 토큰도 바로 보내기, 앱 아이콘(없었음), 중계 배포 + 이름 `aide-remote` 로 바꿈, 맥 기본 주소, 사이트 `#android` 구역(맥 설정의 'APK 받기' 링크가 가리키던 곳이 없었음)·README 폰 앱 항목, 사이트·README 의 "서버 없음" 문구를 "내 정보를 모으는 서버 없음 + 폰 연결만 암호화 중계"로 고침, 설정 그룹 이름 "폰 연결 · Phone" → "폰 연결". 검증(배포된 중계로, Aide Dev + 가짜 폰 + 에뮬레이터): 중계 왕복 약 0.3초, 질문 뒤 첫 글자 2.8~3.4초(AGY), 화면 사진 130KB 1.3초·sha 일치, `aide_send_to_phone` PDF sha 일치(Claude), 101MB → AI 가 100MB 제한 안내, 맥이 바쁘면 busy, 앱을 밖에 두면 "Aide · 작업이 끝났어요" 알림 → 누르면 앱·답 한 번만. 테스트: 스위프트 342, 안드로이드 단위 17·화면 5, 중계 9. 미확인: 사용자 갤럭시 실기기(LTE)에서 설치·짝짓기·시키기, 뚜껑 닫아도 깨어 있기(관리자 암호 창 — 시험 안 함), 정식 APK 업로드(아직 안 함 — `dist/Aide-android-0.1.0.apk` 는 만들어 에뮬레이터에서 켜짐 확인, 서명 키 `~/.aide-android/aide.jks` 새로 생김). **이 맥 정식 Aide 를 이 브랜치로 교체**(사용자 요청, main 의 v1.3.3 핫픽스를 브랜치에 먼저 합침 `346aa7f` — 안 그러면 핫픽스가 빠지고 자동 업데이트가 1.3.3 으로 덮음): 버전 1.3.3·빌드 189, 새 중계 주소 들어 있음, 설치된 `--chrome-mcp` 가 `aide_send_to_phone` 을 내놓음(→ AGY 도 이제 씀). **설치 직후 ⌥ 를 누르자 앱이 멈춤**(사용자: "지금 멈췄는데? 원인 분석해봐" → "원인 찾아"): `sample` 결과 메인 스레드가 말풍선 크기 계산(`BubblePanel.layout`) 중 SwiftUI 내부 잠금을 영원히 기다림, 잠금 주인 스레드 없음 + ⌥ 누른 순간(15:18:04.446)에 생긴 `SOME_OTHER_THREAD_SWALLOWED_AT_LEAST_ONE_EXCEPTION` 스레드 → **어떤 ObjC 예외가 SwiftUI 갱신 도중 던져지고 삼켜져 잠금이 샜다**가 직접 원인. 그 예외가 무엇인지는 못 잡음: 시스템 로그 없음, Aide Dev 로 재현 시도(설정 열기·폰 연결하기·QR 보기/숨기기·창 닫기·짝지어진 상태 시작 + 진짜 `holdBegan` 약 40번) 전부 정상·예외 0. 폰 원격 새 코드(RemoteBridge·설정 화면)는 모두 메인 스레드라 스레드 문제는 없음 확인. 한 일: 예외 기록기(위 §11) + 개발 훅(§7.4) 추가, 정식 재설치. 멈춘 순간 스택 `~/Library/Logs/Aide/hang-2026-12-13-0618.txt`. 남은 것: 다시 멈추면 `exceptions.log` 로 예외 이름·스택 확인 → 진짜 수정.

69. **폰 연결하기 뒤 멈춤 수정 (유력 원인)** — 사용자 답: 15:16 에도 멈춰서 직접 강제 종료했고, 두 번 다 "폰 연결하기" 말고 한 게 없음. 두 번 모두 "중계 서버 연결됨" 직후. 그 버튼은 `repair()` → `Keychain.saveItem` → `/usr/bin/security` 를 `waitUntilExit` 로 기다렸는데, 이게 SwiftUI 버튼 동작 한가운데서 메인 런루프를 돌려 화면 갱신이 끼어든다 (12-12 에 같은 종류로 설정 화면이 안 바뀌던 일). 고침: AideCore `BlockingProcess.run`(세마포어로만 기다림)을 만들어 Keychain 이 쓰게 함, 뚜껑 도우미 설치(관리자 암호 창을 바인딩 setter 안에서 `waitUntilExit`)는 뒤 스레드로 옮기고 끝나면 알림(`setLidAwake(_:done:)`). 테스트: 새 테스트가 옛 방식에서 실패하는 것 확인(RED) → 고친 뒤 통과, 스위프트 344 전부 통과. Aide Dev 로 폰 연결하기 + ⌥ 3번 정상. 재현이 안 되던 문제라 "이게 확실한 원인"은 아직 증명 못 함 — 예외 기록기는 그대로 둠. → **틀렸음, 진짜 원인은 70번** (이 수정 자체는 맞는 방향이라 그대로 둠).

70. **⌥/글 묻기 멈춤 진짜 원인 잡고 고침** — 69번 설치 뒤 사용자가 메인 창(루틴·예약)을 맨 앞에 두고 글로 묻기 → Enter 에 또 멈춤. 이번엔 예외 기록기가 잡음: 0.6초 사이 뒤 스레드에서 `NSRemoteView _preSuperInit … incompatible with AppKit`, `NSWindow geometry should only be modified on the main thread!` — 둘 다 `ScreenGrab.startPreSnapshot → MacAutomationEngine.capturePreSnapshot → readRawTree → AXUIElementCopyMultipleAttributeValues` 가 **Aide 자기 창**을 읽은 것. 앞의 두 번도 폰 연결하러 메인 창을 맨 앞에 둔 채 물어서 난 것 (폰 원격 코드 탓 아님). **main(1.3.3)에도 있는 버그.** 고침: AideCore `OwnProcess.externalTarget` (자기 pid 면 nil) → `ScreenGrab.start` 에서 선택 글·프리-스냅샷 둘 다 건너뜀. 테스트 346 통과. 멈춘 순간 스택 `~/Library/Logs/Aide/hang-2026-12-13-0813.txt`. 정식 재설치함. 미확인: 실제 메인 창 맨 앞 + 묻기 재시험(포커스를 뺏어야 해서 사용자 확인 필요). **main 에도 넣고 v1.3.4 출시**(사용자 "ㅇㅇ"): main 에 이 수정만 가져옴(de098d6) → VERSION 1.3.4 → `scripts/release.sh` → https://github.com/whrjsgnl03/Aide/releases/tag/v1.3.4, `latest/download` 200. 그 main 을 이 브랜치에 다시 합쳐 설치본도 1.3.4(+폰 원격) — 안 그러면 자동 업데이트가 폰 기능 없는 1.3.4 로 덮는다.

71. **AI 가 자기 작업을 스스로 "(중단됨)" 시키던 문제** (사용자: "interrupt? 이게 무슨 오류임" — 노션 글 고치기에서 턴이 계속 중단됨): 작업 기록(`actions.json`)에 13:49~13:58 턴 5개가 `(중단됨)`, 끝 동작이 `mac_hotkey cmd f → cmd v → escape`(노션 찾기창 닫기) 등. 원인: `MacAutomationEngine` 이 보낸 Esc 를 `HotkeyMonitor` 전역 감시가 사용자 Esc 로 받아 `escape() → session.escapePressed() → interruptIfBusy` → 자기 턴을 끊음. 고침: AideCore `SyntheticInput`(tag "AIDE"), 이벤트 소스 4곳에 `userData` 붙임, `HotkeyMonitor.handle` 에서 그 이벤트 무시(⌥ 길게 누르기·⌥⌘ 감지에도 AI 입력이 안 섞임). 테스트 348 통과. 확인: 작은 이벤트 탭 프로그램으로 F19 를 HID 로 보내 userData 가 그대로 오는 것(1095320645) 확인 — Esc 로 직접 시험은 안 함(앞 창에 Esc 가 들어가니까). main(1.3.4)에도 있는 버그. 정식 재설치함. **main 에 넣고 v1.3.5 출시**(사용자 "ㅇㅇ"): https://github.com/whrjsgnl03/Aide/releases/tag/v1.3.5, 이 브랜치에 main 다시 합쳐 설치본도 1.3.5(+폰 원격).

72. **v1.4.0 — 폰 원격(안드로이드 앱) 정식 출시** (사용자: "대형 업데이트니까 1.4.0, APK 사이트에서 받게, 안드로이드도 GitHub 에"): `VERSION` 1.4.0, 안드로이드 `versionName` 1.4.0·`versionCode` 2. 합치기 전 비밀 검사(브랜치 전체 diff: `google-services.json`·`.jks`·`keystore.properties`·서비스 계정·토큰·개인 정보 없음, `android/.gitignore` 가 막음). 테스트: 스위프트 348, 중계 9, 안드로이드 단위 통과. `feature/mobile-remote` → main 합침·푸시, `scripts/release.sh` 로 v1.4.0(DMG) → `scripts/release-android.sh --upload` 로 같은 Release 에 `Aide-android-1.4.0.apk`(서명 SHA-256 2745…d760) → 사이트 `#android` 버튼이 이 APK 를 자동으로 가리킴(`site/index.html` 의 Release 자산 찾기) → `vercel deploy --prod`.

### 2026-12-14 (Claude Opus 5.5)
73. **안드로이드 앱 README·웹사이트 소개 애니메이션** (사용자: "Android 앱도 생겼으니 md 파일도 수정하고 웹사이트에 스마트폰 앱을 소개하는 애니메이션을 또 추가로 만들어서 넣어줘"):
   - README 두 개: 머리말에 안드로이드 한 줄, APK 배지(사이트 `#android` 로)·Android 10+ 배지, "중간 서버 없음" → "모으는 서버 없음 + 폰은 암호화 중계", 특징 표에 폰 앱 줄, 설치 4단계(선택), 빌드 안내(`release-android.sh --upload`, gradle·vitest·wrangler), 폴더 구조에 `android/`·`relay/`.
   - 사이트: `site/phone-anim.js`(§8.11), `index.html`(`#phone` 섹션·CSS·메뉴 "폰 앱"·EN `nav.phone`·relang), `auto-scroll.js`(속도), `aide-web.js`(폰 질문).
   - 검증: puppeteer(Chrome 158) 1440×900 10곳·390×844 5곳 캡처 확인 — 고친 것: 장면 글이 바뀔 때 두 제목이 겹침(앞 글이 다 사라진 뒤 다음 글), 암호문이 `0000` 으로만 나옴(난수 넘침 → `Math.imul`), 폰 대화가 머리줄까지 밀려 올라감, 좁은 화면에서 진행 점이 그림과 겹침(숨김). "안드로이드 앱도 있어?" → 1장면으로 스크롤·답, English 전환 시 글 바뀜, 페이지 오류 0. Vercel 배포(`phone-anim.js` 200). 미확인: 실제 사파리·휴대폰 실기기에서의 부드러움, 트랙패드 감도.
74. **단축키 바꾸기** (사용자: "단축키 본인이 원하는걸로 바꿀 수 있도록 하면 좋을 듯"): 메인 창 › 설정 › 부르는 법 에 "말하기 키"·"글로 묻기 키" 줄 + **바꾸기** 버튼(누르면 다음에 누르는 수정키를 받음, 15초 지나면 취소, 그동안 `HotkeyMonitor.recorder` 가 말하기·창 열기를 막음) + 기본으로. 말하기 키는 하나(⌃⌥⇧⌘fn, 오른쪽 키를 누르면 그쪽만 — 왼쪽 ⌥ 는 글자 입력용으로 남김), 글로 묻기는 둘 이상. `HotkeyMonitor` 가 매 이벤트 설정을 읽어 `OptionHoldDetector`·`ComboTapDetector`(일반화한 `flagsChanged(comboDown:anyComboKeyDown:others:)`)에 넘김. 화면 글자(사이드바 키 힌트, 대화 창 안내, 도우미 끝 화면, "못 알아들었어요")도 고른 키로. 테스트 `HotkeyTests` 10개, 전체 358 통과. `--render-main settings` 로 화면 확인. 정식 설치·재시작, DMG. **미확인: 실제로 키를 눌러 바꾸기·바꾼 키로 말하기**(사용자 키보드를 흉내 내야 해서 안 함 — 단위 테스트로 대신). fn 키는 macOS 설정(🌐 누르면 이모티콘/받아쓰기)과 겹칠 수 있음.
75. **윈도우·리눅스판 계획** (사용자: "계획만 해보자"): `docs/superpowers/plans/2026-12-14-windows-linux.md`. 조사: AideCore 는 Foundation 만 써서(CryptoKit 2곳 빼고) Swift 로 옮겨질 가능성이 큼, 세 CLI 모두 윈도우·리눅스 설치 있음, Wayland 는 전역 키·입력 흉내·화면 찍기가 포털 허락을 거쳐야 함. 추천: Swift 두뇌(`aide-core`) + Tauri 껍데기 + OS 별 조작 모듈(UIA / AT-SPI), 윈도우 먼저. 구현 안 함 — 문서 끝 "정해야 할 것" 5개를 사용자에게 물음.
76. **사이트 APK 버튼이 3단계 글에 붙어 있음** (사용자 캡처: "너무 붙어있네"): `#android .cta` 위 여백 36px + 단계 글 줄에 맞춰 왼쪽 50px(좁은 화면은 0). 캡처로 확인, 배포.
77. **윈도우판 0단계 — AideCore 를 윈도우·리눅스에서 빌드·시험** (사용자: "일단 윈도우부터 하자"): §8.15. GitHub Actions 7번 돌려 고침: 툴체인(리눅스 libxml2 → 공식 컨테이너, 윈도우 STL/Clang 버전) → CryptoKit·SecRandom·URLRequest·Combine → 시험의 CryptoKit → 언어(OS 영어 → `AIDE_LANG`) → 윈도우 CRLF 로 시험 재료가 한 줄이 돼 `Index out of range` → **진짜 버그: `aide_send_to_phone` 이 `/` 로 시작하는 경로만 절대 경로로 봐서 윈도우 `C:/…` 를 거절** (`isAbsolutePath`, 시험 먼저 실패 확인 후 고침). 결과: 맥·윈도우·리눅스 모두 361 통과(run 49200957512). 맥 동작은 그대로(경로·언어 기본값 같음). 정식 설치·재시작, DMG.
78. **윈도우판 1단계 — 글로 묻기판** (사용자: "ㄱㄱ 화면 쪽도 만들어", 윈도우 PC 시험은 귀찮음·서명 안 삼): §8.15. 두뇌 `aide-core`(CoreServer, 시험 7개) + Electron 창 `desktop/`(시험 12개) + 윈도우 설치 파일 CI. 실제 윈도우에서 찾은 버그 셋(setvbuf 즉시 종료, 없는 .cmd 를 있다고 봄, 옛 유닉스 경로 시험이 윈도우 규칙을 탐) — 모두 윈도우에서 실패하는 걸 본 뒤 고침. 맥에서 실제 Claude 로 aide-core 시험(답 스트리밍, 껐다 켜도 대화 이어짐). 결과: 스위프트 373(맥·윈도우·리눅스), 진짜 윈도우에서 설치 파일(143MB)로 켜서 묻기 → "Claude를 찾을 수 없어요"(AI 없는 기계라 맞음) 창 사진 확인. 실수: `import Foundation` 빠진 시험을 한 번 올려 CI 가 헛돎. 맥 앱 동작은 그대로라 DMG 안 만듦.
79. **윈도우판 2단계 — 화면 조작** (사용자: "ㄱㄱ 화면 조작도 윈도우로 옮겨"): §8.15. `aide-win.exe`(C#, UI 자동화, 도구 13개) + 세 AI 연결 + 윈도우 지시문 + 단축키 때 보던 창 기억(`desktop/target.js`, 시험 3개). 스위프트 시험 6개 추가(`WindowsToolsTests`, 먼저 실패 확인). 첫 CI: C# 문자열 붙이기 오류 1개 + 맥 지시문 시험 12개가 윈도우에서 실패 → 고침. 결과: 스위프트 379(맥·윈도우·리눅스), 창 쪽 15, 진짜 윈도우 e2e 18단계 모두 통과. 실수: 이번 작업 중 한동안 사용자에게 영어로 답함(사용자 지적). 맥 앱 동작은 그대로라 DMG 안 만듦.
80. **윈도우판 3단계 1·2 — 루틴·예약·한 일·대화방·메인 창** (사용자: "맥이랑 똑같이 구현해" — 순서: ① 루틴·예약·한 일 ② 메인 창 ③ 말하기 ④ 그리기 ⑤ 호출어 ⑥ 확장·폰·도우미·업데이트·캐릭터): §8.15 '3단계'. 새 파일 `AideToolsMCP.swift`, 시험 `CoreAutomationTests`(14)·`CoreRoomsTests`(4)·`CoreConfigTests`(4) — 모두 먼저 실패 확인 후 구현. 창: `bridge.js`(시험), `ui/home.*`, `main.js` 다시 씀, `state.js` 에 turn·remind(시험). 결과: 스위프트 401(맥), 창 쪽 19. 맥 앱 동작은 그대로라 DMG 안 만듦. 미확인: 진짜 윈도우에서 메인 창을 눌러 보기(CI 는 찍기만), 예약이 실제 시각에 윈도우 알림으로 뜨는지(시험은 시각을 주입한 단위 시험), 실제 AI 가 aide-tools 로 루틴을 저장하는지(AI 로그인 필요).
81. **윈도우판 3단계 나머지 — 말하기·그리기·하이 에이드·업데이트·설정 도우미·캐릭터·브라우저 확장·폰 연결** (사용자: "그냥 묻지 말고 다 해"): §8.15 '3단계 나머지'. 모두 시험 먼저 실패 확인 후 구현. 스위프트 422(CoreDraw 6, CoreWake 3, BrowserBridge 4, CoreRemote 5 등), 창 쪽 55. CI 에서 겪은 것: ① whisper 첫 결과가 '메모짱'(작은 모델) → 시험이 받아들이게 + 빠른 옵션 ② `Ocr.cs` 에서 `Native.RECT`(RECT 는 바깥에 있음)로 C# 빌드 실패 → 고침. 확인: 폰 연결은 이 맥에서 진짜 중계로 끝까지(화면 sha 일치, 첫 글자 1.7초). 미확인: 진짜 윈도우 마이크·사람 목소리 호출어, OCR 이 실제 화면에서 맞게 찾는지(CI 는 시험 창), 업데이트 끝까지(윈도우 Release 자산이 아직 없음 — Release 는 시킬 때만), 설치 버튼, 확장을 실제 Chrome/Edge 에 로드, 실제 안드로이드 폰 ↔ 윈도우. 맥 앱 동작은 그대로라 DMG 안 만듦.
82. **윈도우 받아쓰기 빠르게** (사용자: "받아쓰기 빠르게 해보자"): 윈도우 CI 에서 32가지 조합 비교(일반/BLAS판 × small·base 모델 q5_1/q8_0 × `-fa` × `-ac 768`) → BLAS판 + small-q8_0 + `-ac 768` 이 같은 글을 가장 빨리 받아씀(비교 기계에서 3.3초 → 0.6초). base 모델은 0.17초지만 "메모장 열어줘"를 "열었어"로 받아 적어 뺌. 긴 녹음 나누기 `splitWav`(시험 2개, 먼저 실패 확인), 창 쪽 57개. 결과(앱 CI, 기계가 더 느림): 한 문장 7.4초 → **1.7초**, "하이 에이드 … 메모장 열어 줘" 감지 13.5초 → 7.7초(녹음 길이 포함). 대가: 설치 파일 약 80MB 커짐. 미확인: 실제 PC 속도(CI 보다 빠를 것으로 예상), 15초 넘는 실제 말.
83. **윈도우판 기능 점검 + 이름 바꾸기** (사용자: "기능점검 한번 해줘", "이름을 Window 버전이라는 걸 나타내도록 하고 Beta 버전으로 하자"): ① **윈도우에선 브라우저 확장이 아예 안 깔렸을 버그** — manifest 의 `icon128.png` 를 맥 빌드만 만들어서 원본 폴더엔 없었음 → `Resources/ChromeExtension/icon128.png` 를 넣고 시험(manifest 가 부르는 파일이 다 깔리는지, 먼저 실패 확인). 진짜 Chrome for Testing(Playwright 것) + 허브 + `aide-core --tools-mcp` 로 탭·읽기·입력·누르기 끝까지 확인. 시험용 `AIDE_CHROME_PORT`/`AIDE_CHROME_TOKEN_FILE`. ② 음성 CI 사진에서 질문이 두 번 → 가짜 마이크가 2.5초 녹음을 3.6초 동안 반복한 것(앱 버그 아님), 녹음에 조용한 2.5초 붙임. ③ 설치 버튼 세 주소가 진짜 PowerShell 설치 스크립트인지 확인(실행은 안 함), 업데이트 확인기는 GitHub 한도 초과(403)에도 조용히 넘어감. ④ 설치 파일 이름 `Aide-Windows-Beta-<버전>.exe`, 트레이·설정 버전 표시에 "Beta". 창 쪽 시험 59개.
84. **윈도우 베타 공개** (사용자: "윈도우 버전도 웹사이트에 다운 받을 수 있게 올려 놓고 릴리즈해"): CI(run 49267914404, 커밋 000a20d)가 만든 `Aide-Windows-Beta-1.4.0.exe`(401MB, sha256 9e3774f9…) 를 **기존 v1.4.0 Release 에 붙임**(APK 처럼 — 따로 Release 를 만들면 맥 자동 업데이트의 latest 가 바뀜), Release 설명 끝에 Windows (Beta) 안내. 사이트: 첫 화면 "Windows 베타" 버튼(맥 버튼보다 한 단계 낮게), 메뉴 Windows, `#windows` 소개 칸(3단계 + 알림 4줄, 한/영), Release 목록에서 `Aide-Windows(-Beta)-<버전>.exe` 를 찾아 버튼에 버전·크기, 이 페이지 Aide "윈도우" 질문, 스크롤 등장. README 두 개에 배지·설치 5번. 확인: 로컬 puppeteer 로 버튼 주소가 exe·"v1.4.0 · 401 MB", 한/영·휴대폰, 페이지 오류 0, Vercel 배포 후 새 칸 있음. 미확인: 실제 윈도우 PC 에서 받아 설치.

85. **윈도우 "GUI 가 안 켜져요" 신고** (사용자가 다른 PC 에서 실행): 재현 시도 — CI(Windows Server x64)에서 Release exe 를 `/S` 설치 후 평소처럼 실행 → 정상, UTM 가상 Windows 11 Home ARM64(원격 제어로 연결한 그쪽 Claude 세션이 실행) → 정상. 원인 미확정. 가장 그럴듯한 경우를 막음: ① 직접 켜면 설정을 마친 뒤에도 늘 메인 창(전에는 트레이 아이콘만 — 윈도우 11 은 새 트레이 아이콘을 ^ 안에 숨겨 "아무것도 안 뜸"처럼 보임), 로그인 자동 실행은 `--at-login` 으로 트레이만(`desktop/startup.js` `opensHomeAtLaunch`). ② `%APPDATA%\Aide\aide.log` 에 시작·오류·렌더러/자식 프로세스 종료 기록(`StartLog`). ③ 시작 중 예외는 조용히 죽지 않고 대화상자 + 그래도 메인 창 시도. ④ ready-to-show 가 8초 안에 안 오면(그래픽 문제) 그냥 띄움. CI 에 "평소처럼 켜기"(시험 모드 없이, 처음/설정 후) 단계 추가 — run 49444478384 통과. 임시 probe 워크플로는 지움. Release v1.4.0 의 exe 를 이 빌드로 교체(sha256 4a9fcb0c…, 401,157,809 B).
   - 새 빌드 확인(가상 Windows 11 ARM64, 그쪽 Claude): 설치 직후 창 O, setupDone:true 로 다시 켜기 3초 만에 창 O, 두 번째 실행은 기존 창을 앞으로 O, aide.log 정상. 그 PC 사용자가 시작하기를 마친 뒤였음 → 신고의 원인은 "설정 후 다시 켜면 트레이(숨김)만" 이었을 가능성이 가장 큼.
