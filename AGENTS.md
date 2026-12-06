# Aide — 다른 AI 에이전트를 위한 인계 문서

> 이 문서는 Claude·Codex·Gemini(AGY) 등 **어떤 AI가 이어받아도** 바로 작업할 수 있도록 쓴 것이다.
> 작업을 시작하기 전에 **끝까지 읽어라.** 특히 「절대 하지 말 것」과 「사용자와 일하는 법」은 반드시 지켜라.
> 이 문서는 2026-12-06 기준이다. 코드와 다르면 **코드가 맞다** — 확인하고, 이 문서도 고쳐 둬라.

---

## 1. Aide가 뭔가

Aide는 사용자가 직접 만든 **macOS 메뉴바 음성 비서**다. "자비스" 같은 걸 원해서 시작했다.

- **⌥ Option을 0.4초 길게 누른 채 말하고 떼면**, AI가 듣고 답한다(소리로도 읽어 준다).
- **⌥⌘(Option+Command)를 누르면** 텍스트 채팅 창이 열린다. 한 번 더 누르면 닫힌다.
- AI는 사용자의 **구독형 CLI**를 쓴다 (API 키 과금 없이):
  - **Claude Code** (`claude`) / **OpenAI Codex** (`codex`) / **Google Antigravity** (`agy`)
- AI는 **cua-driver**(화면 보기·클릭·입력 도구)와 **Aide Chrome 확장**(브라우저 직접 조작)을 써서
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

---

## 4. 기술 스택

- Swift 6.x, **SwiftPM** (Xcode 프로젝트 없음). macOS 13+ 대상, 실제 사용 환경은 macOS 27(Darwin 27).
- AppKit + SwiftUI. `LSUIElement` 메뉴바 앱 (Dock 아이콘 없음).
- 음성 인식: `SFSpeechRecognizer` ko-KR, 기기 내 인식. 오디오: `AVAudioEngine`(듣는 동안만 생성, 끝나면 버림).
- 음성 출력(TTS): 맥 기본 목소리 / OpenAI TTS / **Gemini TTS(스트리밍)** / 로컬 Supertonic.
- 테스트: **swift-testing** (`import Testing`, `@Test`, `#expect`). 현재 **223개 테스트, 51개 스위트**.
- 서명: 로그인 키체인의 자체 서명 인증서 **"Aide Self Sign"** → 다시 빌드해도 macOS 권한(손쉬운 사용·마이크 등)이 유지된다.

---

## 5. 폴더 구조

```
~/Developer/Aide
├── Package.swift                 타깃: AideCore(로직, 테스트 대상) / Aide(앱) / AideCoreTests
├── AGENTS.md                     ← 이 문서 (CLAUDE.md, GEMINI.md 는 여기를 가리킨다)
├── scripts/build-app.sh          빌드·서명·설치 (--dev 면 개발용)
├── Resources/
│   ├── AppIcon.icns, MenuIcon*.png
│   ├── aide_supertonic.py        로컬 TTS 도우미
│   ├── ChromeExtension/          Chrome 확장 원본 (manifest.json, background.js)
│   └── logo/                     로고 컨셉·원본
├── Sources/AideCore/             UI 없는 로직 (전부 테스트 가능하게)
└── Sources/Aide/                 앱 (AppKit/SwiftUI, 오디오, 화면)
```

### AideCore (로직)
| 파일 | 역할 |
|---|---|
| `Agent.swift` | `AgentBackend` 프로토콜, 이벤트(`session`, `messageStarted`, `textDelta`, `toolUse`, `turnFinished`, `error`, `exited`). `send(_:image:)` |
| `SessionController.swift` | 한 대화의 상태 머신(`phase`: hidden/listening/thinking/looking/working/answered/error…). 백엔드 생성, 답 스트리밍, TTS 문장 분할, 텍스트 모드 |
| `PromptBuilder.swift` | **AI 시스템 프롬프트**(도구 선택 규칙, 묻지 말고 하기, cua 규칙, 그리기 기능 안내). raw string 으로 되어 있다(따옴표 깨짐 방지) |
| `Backends/ClaudeBackend.swift` | `claude -p --input-format stream-json --output-format stream-json --verbose --include-partial-messages --mcp-config … --resume` |
| `Backends/CodexBackend.swift` | `codex app-server` JSON-RPC (`initialize` → `thread/start`/`thread/resume` → `turn/start`, 이미지는 `localImage`, 중단은 `turn/interrupt`). MCP 는 `-c mcp_servers.…` 로 넘김 |
| `Backends/AgyBackend.swift` | `agy --print= --input-format stream-json`, 메시지 `{"event":"user","message":{"content":…}}`, `--conversation` 으로 이어가기. **MCP를 실행 인자로 못 넘겨 전역 설정을 쓴다** |
| `Backends/BackendFactory.swift` | 설정을 읽어 백엔드 생성. cua-driver 없으면 `UnavailableBackend` |
| `Settings.swift` | `Provider`(claude/codex/agy), 모델·effort 목록, `AideSettings`(UserDefaults) |
| `ConversationStore.swift` | 대화방 목록 JSON 저장 |
| `ChromeBridge.swift` | Chrome 확장 연결 정보(포트·토큰·빌드 지문) + **MCP 표준입출력 규칙 처리**(`ChromeMCP.handle`)와 도구 정의 |
| `DropletPhysics.swift` | 물방울 테두리 진동 물리 (§8.5) |
| `Draw.swift` | AI 답 안의 `<draw>{JSON}</draw>` 추출 → 화면 위/칠판에 그리기 |
| `Ack.swift` | "네, 볼게요" 같은 즉시 짧은 대답 문구·타이밍 |
| `GeminiTTS.swift`, `LocalTTS.swift`, `RemoteVoice.swift`, `VoicePicker.swift`, `VoiceKeys.swift` | 목소리 관련 |
| `OptionHoldDetector.swift`, `ComboTapDetector.swift` | ⌥ 길게 누르기 / ⌥⌘ 감지 (순수 로직, 테스트 있음) |
| `Environment.swift` | **CLI 실행 환경 정리**: `ANTHROPIC_*`, `OPENAI_*`, `GEMINI_*`, `MONOROUTER_*`, `LITELLM_*`, `CLAUDE_CODE_*`, `CMUX_*` 제거 → CLI가 API 키가 아니라 **구독**으로 돈다 |
| `ToolKind.swift` | 도구 이름 → "보는 중(look)" / "조작 중(act)" 분류 (상태 표시용) |
| `LineProcess.swift`, `TurnTracker.swift`, `SpokenText.swift`, `NewConversationCommand.swift` | 보조 |

### Aide (앱)
| 파일 | 역할 |
|---|---|
| `main.swift` | 진입점. **`--chrome-mcp` 인자면 UI 없이 MCP 도우미로 동작**하고 끝난다 |
| `AppDelegate.swift` | 전체 연결: 단축키, 대상 창 찾기(`FrontTarget`), 스크린샷 미리 찍기, 대화방 전환, 개발용 환경변수 훅(§7.4) |
| `BubblePanel.swift` | 화면 아래 가운데 non-activating 패널 (끌어서 이동, 음성 모드에선 창 그림자 끔) |
| `ChatView.swift` | 채팅 창(접힌/펼친 두 모드, 대화 목록), `BubbleView`(텍스트면 ChatView, 아니면 VoiceView) |
| `Orb.swift` | `OrbModel`(마이크 크기·말소리 크기·마우스 위치·물리 상태), `OrbView`, `VoiceView`, 옛 그리기 |
| `LiquidOrb.swift` | **물방울**: `DropletShape`, `DropletBlur`(뒤 화면 흐림), 반사광·테두리·물속 빛무늬·로고 |
| `LogoGlyph.swift` | 설치된 Claude.app / Gemini.app / ChatGPT.app 아이콘에서 **진짜 로고만 오려 냄** |
| `ChromeHub.swift` | Chrome 확장 ↔ MCP 도우미 사이 **WebSocket 통로**, 확장 설치기, AGY 전역 설정 등록 |
| `SystemSpeaker.swift`, `GeminiStreamPlayer.swift`, `SupertonicService.swift` | 음성 출력, 말소리 크기 측정 |
| `SpeechInput.swift` | 마이크 받아쓰기 (블루투스 통화모드 전환 시 다시 연결) |
| `MenuBarController.swift` | 메뉴: AI 선택·모델·effort, 도구 모드, 목소리, 음성 API 키, AI 연결 테스트, Chrome 확장, 권한 |
| `Keychain.swift` | 키 저장/읽기 — **`/usr/bin/security` CLI로만** (§9) |
| `Connections.swift` | CLI 연결 테스트, cua-driver 설치, `CuaSession.end()` |
| `ScreenGrab.swift`, `Drawing.swift`, `HotkeyMonitor.swift`, `Permissions.swift`, `AideLog.swift` | 보조 |

---

## 6. 동작 흐름

### 6.1 음성 질문
1. ⌥ 0.4초 유지 → 물방울이 뜨고 마이크가 열림(`listening`). 이때 **대상 창의 스크린샷을 미리 찍어 둔다**.
2. ⌥ 떼면 받아쓰기 마무리(`Ack.finalWait` 0.8초까지 대기). 빈 문장이면 "못 알아들었어요…".
3. 질문 + (대상 창 pid/window_id + 스크린샷)을 백엔드에 보냄. 동시에 **미리 만들어 둔 짧은 대답**("네, 볼게요")을 바로 재생.
4. 답이 스트리밍되면 문장 단위로 TTS에 넣어 읽는다. 도구를 쓰면 상태가 `looking`/`working`으로 바뀐다.
5. 답이 끝나면 `CuaSession.end()`로 cua 커서를 정리.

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
```

### 7.2 설치 후 반드시 재시작
```bash
P=$(pgrep -f "Applications/Aide.app/Contents/MacOS/Aide"); kill -TERM $P
until ! pgrep -f "Applications/Aide.app/Contents/MacOS/Aide" >/dev/null; do sleep 0.5; done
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
- **도구 모드** `fullTools`(기본 true): 사용자의 다른 MCP·스킬까지 다 쓸지, cua만 쓰고 빠르게 할지.
- 시스템 프롬프트 원칙(사용자 요구로 정해짐):
  - 되돌릴 수 있는 일(문서 편집, 사진 바꾸기 등)은 **묻지 말고 바로**. 결제·메시지 전송·영구 삭제·제출만 확인.
  - 웹 정보 → 웹 검색, **Chrome 페이지 → aide-chrome 도구 먼저**, 파일 → 셸, 앱 화면 → cua.
  - cua는 background(element_token) 우선, foreground는 최후 수단이며 직전에 "잠깐 마우스를 쓸게요"라고 말함. session 은 항상 `"aide"`.
  - AI가 "저는 Claude예요" 같은 자기소개를 하지 않게 되어 있다.
- **AGY 주의**: 첫 질문에 지시문을 다시 붙인다(이어 붙인 대화여도). `call_mcp_tool`로 cua 사용.

### 8.2 cua-driver (화면 조작)
- `~/.local/bin/cua-driver` (0.73.0). MCP: `cua-driver mcp`. 데몬은 `/Applications/CuaDriver.app` 의 `cua-driver serve`.
- 빠른 스크린샷: `cua-driver call get_window_state` + `screenshot_out_file` (~0.25초).
- **알려진 문제**: AI가 cua를 쓰면 cua 가상 커서가 실제 마우스를 따라다니는 것처럼 보였다 → cua 업데이트로 개선. 답 끝에 `end_session` 호출.
- 데몬을 `cua-driver stop`으로 끄면, 그 데몬에 붙어 있던 **다른 세션(예: TermHub 안의 Claude Code)의 cua 연결도 끊긴다**. 필요할 때만.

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
  `chrome_tabs`, `chrome_read`(본문 + `[번호] 종류 "이름"` 요소 목록, `find`로 좁히기), `chrome_click`(ref), `chrome_type`(ref, text, submit, append; select 도 됨), `chrome_open`(url/검색어/back/forward/reload, new_tab은 **뒤에서** 열고 탭 id 안내), `chrome_scroll`.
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
AI가 답 안에 `<draw>{"target":"screen"|"board","shapes":[…]}</draw>`를 쓰면 Aide가 화면 위(화면 좌표) 또는 720×440 칠판에 그린다. 이 부분은 글로 보이거나 소리로 읽히지 않는다. 도형: arrow, circle, box, highlight, text, number, line.

### 8.5 물방울(음성 모드 로고) — 사용자가 많이 다듬은 부분
- **Liquid Glass(`glassEffect`, `NSGlassEffectView`)는 non-activating 패널에서 회색 덩어리로 그려진다.** 쓰지 마라.
  대신 `NSVisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)`를 매 프레임 물방울 모양 `CAShapeLayer` 마스크로 오려 쓴다(`DropletBlur`, alpha 0.6).
- 위에 얹는 것: 아래쪽 로고색 빛, 테두리 그라데이션, 안쪽 굴절 그림자, 위쪽 반사광, 물속 빛무늬 4개(잡음으로 흐름), 진짜 로고(둥실거림).
- **모양은 물리 계산** (`DropletPhysics`): 테두리 `r(θ) = 1 + Σ c_n cos nθ + s_n sin nθ`, n=2…8, 각 모드는 감쇠 진동자.
  - 진동수 Rayleigh: `ω_n² ∝ n(n−1)(n+2)` (기준 ω₂ = 2π·1.1 rad/s)
  - 감쇠 Lamb: `β_n ∝ (n−1)(2n+1)` (기준 β₂ = 0.45/s)
  - 모드별·전체 한계는 tanh로 부드럽게 (모드 ±0.26, 전체 ±32%).
  - 상태별 흔드는 세기(drive): 평소 6(≈10% 일그러짐), 듣기 6+마이크×8, 생각 9(≈12%), 조작 12(≈14%), 말하기 6+출력음량×8.
  - 누르면 그 각도로 tap(1.8), 마우스가 닿으면 tap(0.7), 끌어서 옮기면 반대쪽으로 push.
- 사용자 반응 이력: "조잡하다" → 물방울 → "더 인터렉티브" → "더 복잡하게" → "진짜 물 파동 자료로" → "**강하게 출렁이게**"(현재).
- `OrbModel.pointer` 클로저는 창이 만들어지기 전에도 불린다 → `bubble`/`session`이 nil일 수 있음(실제로 시작 즉시 죽는 버그가 있었다).

### 8.6 목소리
- 선택: 맥 / OpenAI(4o 등, MonoRouter 경유 가능) / **Gemini TTS**(flash, flash-lite, 스트리밍) / 로컬 Supertonic.
- Gemini 키: 키체인 서비스 `aide-gemini-key`, 계정 `aide`. OpenAI 키도 메뉴에서 입력 가능.
- MonoRouter 설정: `~/.monorouter.env`.
- 말소리 크기: AVAudioPlayer 미터 / Gemini 엔진 탭 (물방울 출렁임에 씀). 맥 목소리는 측정 불가.
- 이어폰을 기본 마이크로 쓰게 해 달라는 요청이 있었다. Aide를 켜 두기만 해도 음질이 나빠지던 문제(블루투스 통화모드) → 마이크를 듣는 동안만 연다.

---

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

---

## 12. 남은 일 / 아이디어

1. **마이크 음량에 따라 물방울 출렁임이 크게 변하게** — 요청받고 시작 전에 다른 일로 넘어감.
   현재 듣기 상태 drive = `6 + level×8`. `SpeechInput.onLevel` → `OrbModel.setLevel`(0.6/0.4 평활). 소리 클 때 더 확실히 보이게(예: 음절 시작마다 tap, drive 범위 확대) 하면 된다.
2. **사용자 Chrome에 확장 설치 확인** 후 실제 사용 점검, Codex·AGY로 aide-chrome 시험.
3. 다른 맥에서 쓰기 위한 패키징(zip/README, 유니버설 빌드) — 제안만 했음.
4. effort 자동 선택, 실시간 음성 모델 — 제안만 했음.

---

## 13. 커밋 규칙

- 사용자가 원하면 커밋한다(지금까지 기능마다 커밋해 왔다). 메시지는 영어 한 줄 요약 + 필요하면 본문.
- 사용 중인 AI의 공동 작성자 표기를 끝에 붙인다 (예: `Co-Authored-By: Claude … <noreply@anthropic.com>`).
- `.config-backup-*/`, `build.noindex/`, `.build/` 는 커밋하지 않는다(.gitignore 처리됨).
