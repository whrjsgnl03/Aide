# Aide 내장 macOS 접근성 기반 Computer-Use 설계 (`cua-driver` 완전 대체)

- **작성일**: 2026-12-09
- **상태**: 리뷰 반영 완료 (사용자 최종 승인 대기)
- **대상 저장소**: `~/Developer/Aide`

---

## 1. 배경과 의도 (Intent & Why)

현재 Aide는 화면 보기·조작과 앱 내부 화면 캡처(`ScreenGrab`, `TextAnchor`)를 외부 바이너리 **`cua-driver`**에 의존하고 있다. 이 구조에는 세 가지 큰 문제가 있다.

1. **호환성·백그라운드 조작 한계**: `cua-driver`가 백그라운드 조작에 자주 실패해 사용자의 실제 마우스·키보드 초점을 뺏어 가고, 다른 작업을 방해한다.
2. **설치·권한 이중화**: DMG 배포 후에도 사용자가 별도로 `cua-driver`를 설치하고, `Aide`와 `cua-driver` 양쪽에 따로 손쉬운 사용·화면 기록 권한을 부여해야 한다.
3. **느린 읽기·행동 왕복**: 질문마다 앞 창을 JPEG로 찍어 보내고, AI가 화면을 읽고 행동할 때도 50개 넘는 도구·이미지·다중 왕복을 거쳐 체감 속도가 느리다.

이 프로젝트의 목적은 **`cua-driver` 의존성을 완전히 제거**하고, macOS 시각장애인용 **접근성(Accessibility / AXUIElement — VoiceOver가 읽는 트리)을 기본 눈과 손으로 삼아 초고속으로 읽고 행동하는 macOS 제어 엔진**을 `Aide.app` 안에 직접 내장하는 것이다.

---

## 2. 목표, 비목표, 금지 사항

### 목표 (Goals)
- **`cua-driver` 의존성 0%**: 설치 검사, 실행, MCP 연결, 권한 확인, 세션 정리(`CuaSession`) 등 코드베이스와 UI에서 `cua-driver` 필수를 완전히 없앤다.
- **초고속 읽기 & 행동 (최상위 성능 목표)**:
  - 질문 시점에 이미 **조작 가능한 요소 번호(`e1`, `e2`…)가 포함된 접근성 프리-스냅샷**을 미리 만들어 질문에 첨부한다 → 단순 요청("저장 눌러줘", "이 칸에 적어줘")은 AI가 `mac_read` 왕복 없이 **첫 턴에 바로 행동**한다.
  - AX 조회는 노드당 1회 배치 IPC(`AXUIElementCopyMultipleAttributeValues`), 초압축 출력(불필요한 좌표 기본 생략), 영속 WebSocket 연결을 사용해 **읽기 수십 ms / IPC ~1ms** 수준을 목표로 한다.
  - 연속 동작(예: 입력 후 버튼 클릭, 단축키 연타)을 한 번의 도구 호출로 끝내는 **`mac_batch`** 및 `mac_set_value(..., submit: true)`로 LLM 왕복 횟수를 최소화한다.
- **접근성(AX) 최우선 화면 이해**:
  - 질문 시 기본 컨텍스트와 AI의 기본 화면 읽기를 모두 스크린샷 대신 **접근성 트리**로 처리한다.
- **백그라운드 우선 조작 + 명시적 마우스/키보드 폴백**:
  - 버튼 누르기(`AXPress`), 값 입력(`AXSetValue`), 메뉴 실행(`AXMenuBar`), 스크롤 등 접근성으로 가능한 모든 동작은 **마우스·키보드 초점을 건드리지 않고 백그라운드**로 실행한다.
  - 접근성으로 먹히지 않는 앱(캔버스 기반 편집기, 일부 Electron/커스텀 앱 등)에서는 예외적으로 **마우스·키보드(CGEvent) 폴백**을 허용한다. 포그라운드 입력 직전 사용자에게 짧게 알리고, 클릭 후 원래 커서 위치를 복원한다.
- **필요할 때만 선택적 화면 캡처**: 사진·차트·디자인·빈 접근성 트리·화면 위 그림 그리기(`find` OCR)처럼 눈으로 봐야만 하는 경우에만 `Aide` 내장 `ScreenCaptureKit`(`SCScreenshotManager`)을 호출한다.
- **단일 앱 권한**: 손쉬운 사용(필수)과 화면 기록(선택적 캡처·그림 `find`용) 권한을 모두 `Aide.app` 하나로 통합한다.
- **세 백엔드 일관 지원**: Claude, Codex, AGY 모두 동일한 내장 MCP 도구(`aide-mac`)를 자동으로 사용한다.

### 비목표 (Non-Goals)
- Windows / Linux 크로스플랫폼 지원 (Aide는 macOS 전용).
- macOS 13 이하 지원 (최소 버전을 **macOS 14.0 Sonoma**로 상향).
- `cua-driver`의 화면 녹화·트래젝토리 리플레이·가상 에이전트 커서 오버레이 복제.
- Chrome / Aside 브라우저 확장 자체의 개편 (기존 `aide-chrome`은 그대로 유지하며, 웹 페이지는 계속 `aide-chrome` 우선 사용).
- macOS가 OS 수준에서 막아 둔 Chromium/Canvas 앱의 비포커스 키보드 주입 우회 (추후 별도 브라우저 확장/CDP 작업으로 다룬다).

### 실패 조건 (Anti-Goals)
- **TCC 권한 불일치**: AI CLI(`claude`/`codex`/`agy`)의 자식 프로세스 안에서 직접 AX나 화면 캡처를 호출해 macOS가 권한 주체를 `Aide.app`이 아닌 터미널/CLI로 오인해 실패하는 구조.
- **기존 기능 회귀**: `aide-chrome`, `aide_routine`, `aide_schedule`, 선택 글/Finder 선택 파일 읽기, 화면 그림 그리기(`find` 포함), 키보드 포커스 비침해(`non-activating panel`)가 깨지면 안 된다.
- **전역 사용자 설정 훼손**: 다른 곳에서도 쓰는 사용자의 `~/.gemini/config/mcp_config.json`의 `cua-computer-use`나 `~/.claude.json`을 무단 삭제하지 않는다.
- **도구·토큰 비대화**: AI에 40~50개 도구를 싣지 않고 핵심 도구 **13~14개 이내**로 유지하며, 큰 앱(브라우저·Xcode·Electron)에서 수만 개 노드를 쏟아내 응답이 느려지지 않게 깊이·노드·문자 상한과 조기 가지치기를 강제한다.

---

## 3. 제약 조건 (Constraints)

- **플랫폼**: `Package.swift` 및 `scripts/build-app.sh`(`LSMinimumSystemVersion`)의 최소 지원 버전을 **`macOS 14.0` (Sonoma)**로 올린다.
  - 화면 캡처는 macOS 14+ 공식 API인 `ScreenCaptureKit`(`SCScreenshotManager.captureImage`)만 깔끔하게 사용한다(현재 SDK에서 컴파일 에러가 나는 `CGWindowListCreateImage` 미사용).
- **모듈 분리**:
  - `Sources/AideCore/`: AppKit/AX/ScreenCaptureKit에 의존하지 않는 순수 Swift 로직(MCP JSON-RPC 스키마·디스패치, 접근성 트리 가지치기·초압축 포맷팅, 요소 토큰 관리 규칙, 프롬프트·백엔드 인자 조립). 전부 `swift-testing` 단위 테스트 대상.
  - `Sources/Aide/`: 실제 macOS API(`AXUIElement`, `ScreenCaptureKit`, `CGEvent`, `NSWorkspace`, `NSPasteboard`) 및 로컬 Hub 실행.
- **포커스 안전성**: Aide의 물방울·말풍선 창은 non-activating 패널이다. 백그라운드 AX 조회·조작 시 `NSApp.activate`나 대상 앱의 불필요한 `activate`를 호출하지 않는다.
- **개발/정식 분리**: `Aide Dev`(`com.chogunhwy.Aide.dev`)와 정식 `Aide`(`com.chogunhwy.Aide`)는 포트(`47822`/`47821`)·토큰·UserDefaults가 분리되어 동시에 실행돼도 충돌하지 않아야 한다.

---

## 4. 핵심 설계

### 4.1 실행 아키텍처: 메인 `Aide.app` 허브 경유 + 영속 WebSocket

```
Claude / Codex / AGY CLI
   │ (stdio JSON-RPC)
   ▼
Aide --mac-mcp  (경량 프록시 프로세스, 영속 WebSocket 1개 유지 → 호출당 IPC ~1ms)
   │ (127.0.0.1:47821 / dev 47822 WebSocket + 0600 토큰 인증, role: "mac-tool")
   ▼
Aide.app 메인 프로세스 (기존 ChromeHub WebSocket 서버에 로컬 라우트 추가)
   ├─ MacAutomationEngine (AXUIElement 배치 조회 / _AXUIElementGetWindow / CGEvent / NSPasteboard)
   ├─ SnapshotStore (메모리 내 snapshot_id + ref → AXUIElement + frame + 생성시각 캐시)
   └─ NativeScreenCapture (ScreenCaptureKit SCScreenshotManager)
```

**핵심 설계 포인트**:
1. **macOS TCC 권한 일원화**: 모든 `AXUIElement`·`ScreenCaptureKit`·`CGEvent` 호출이 메인 `Aide.app` 프로세스 안에서 실행되므로, Claude·Codex·AGY 어떤 CLI에서 호출해도 macOS는 항상 **`Aide.app`의 권한**만 검사한다.
2. **영속 연결로 초저지연**: `MacMCPRunner`(`Aide --mac-mcp`)는 호출마다 WebSocket을 새로 맺지 않고 시작 시 한 번 연결해 유지한다(끊어지면 자동 재연결).
3. **요소 토큰(Ref) 영속성**: 질문 시점의 프리-스냅샷이나 `mac_read`에서 발급한 `snapshot_id` + `e1`, `e2`… 핸들을 메인 프로세스 `SnapshotStore`에 보관해 두고, 다음 행동 호출에서 트리 재순회 없이 즉시 실행한다.
4. **단일 포트·토큰 재사용**: 기존 `ChromeHub`의 `hello` 핸드셰이크에 `role: "mac-tool"`을 추가해 로컬에서 바로 실행하고 응답한다(기존 `role: "ext"`, `role: "tool"`과 완전 공존).

### 4.2 백엔드 연결 교체 및 기존 `cua` 충돌 방지

- **MCP 서버 이름**: `aide-mac` (실행 명령: `<Aide.app>/Contents/MacOS/Aide --mac-mcp`).
- **Claude (`ClaudeBackend`)**:
  - `--mcp-config`에서 `"cua"` 제거 → `"aide-mac": ["command": aideExe, "args": ["--mac-mcp"]]` 추가 (`aide-chrome` 유지).
  - `fullTools == true`에서도 전역 `~/.claude.json`에 남아 있을 수 있는 외부 `cua` 도구가 섞여 느려지거나 오호출되지 않도록, Aide 실행 인자에만 `--disallowedTools "mcp__cua__*,mcp__cua-computer-use__*"`를 추가한다(사용자 `~/.claude.json`은 건드리지 않음).
- **Codex (`CodexBackend`)**:
  - `-c mcp_servers.cua.*` → `-c mcp_servers.aide-mac.*`.
  - 사용자 `~/.codex/config.toml`에 기존 `cua-driver` 서버가 있으면 `fullTools`일 때도 비활성화(`enabled=false`) 유지.
- **AGY (`AgyBackend` + `AgyMCPConfig`)**:
  - `AgyChromeConfig.ensure()`를 `AgyMCPConfig.ensure()`로 확장해 `~/.gemini/config/mcp_config.json`에 `aide-chrome`과 **`aide-mac`**을 자동 등록한다.
  - 파일이 아직 없는 신규 AGY 사용자라면 `~/.gemini/config/mcp_config.json`을 새로 생성해 준다.
  - 기존 사용자의 전역 설정에 있는 `cua-computer-use`는 **삭제하지 않고 그대로 둔다**(Aide 밖의 AGY 세션 보호). 대신 `AgyBackend.instructions`에서 화면 조작은 반드시 `aide-mac` 도구를 쓰도록 명확히 지시한다.
- **`BackendFactory`**:
  - `cua-driver` 실행 파일 존재 검사를 완전히 제거한다.

### 4.3 질문 시점 초고속 프리-스냅샷 (읽기 왕복 제거)

기존 `ScreenGrab.swift`는 질문 시작 시(⌥ 누름 / 호출어 감지 / ⌥⌘) `cua-driver call get_window_state`로 앞 창 JPEG를 찍어 첨부했다. 이를 **`WindowContextGrab`(접근성 프리-스냅샷 + 선택 컨텍스트)**으로 바꾼다.

- **수집 내용 (병렬, 0.35초 타임아웃 예산)**:
  1. 기존 `SelectionReader` (선택된 글 + Finder 선택 파일) 유지.
  2. **앞 창 인터랙티브 접근성 프리-스냅샷**: 대상 `pid`/`windowId`의 AX 트리를 배치 IPC(`AXUIElementCopyMultipleAttributeValues`)로 빠르게 읽어 **`SnapshotStore`에 저장하고**, `snapshot_id`와 조작 가능한 요소 번호(`e1`, `e2`…)·핵심 텍스트를 초압축 포맷(최대 ~3,000자)으로 만든다.
  3. **기본적으로 스크린샷은 찍지 않는다.** (백엔드 `send(text, image: nil)`.)
- **즉시 행동 효과**:
  - 질문 머리에 `[기본 작업 대상 창 스냅샷: s1 (pid ..., window_id ...)]` + 압축된 요소 목록이 바로 들어간다.
  - 사용자가 *"저장 버튼 눌러줘"*, *"검색창에 회의록이라고 쳐줘"*라고 하면 AI가 `mac_read`를 다시 부르지 않고 **첫 턴에 바로 `mac_press(snapshot_id: "s1", ref: "e12")` 또는 `mac_set_value`를 실행**할 수 있다.

### 4.4 AX 조회 속도 최적화 & Electron/Chromium 대응

- **배치 IPC (`AXUIElementCopyMultipleAttributeValues`)**:
  - 기존 개별 `AXUIElementCopyAttributeValue` 6~8회 호출 대신, 노드당 1회 배치 호출로 `[role, subrole, title, description, value, enabled, focused, actions, children]`을 한 번에 읽는다.
- **창 매핑 (`_AXUIElementGetWindow`)**:
  - 직접 배포 DMG 앱(비-App Store)이므로 macOS `HIServices`의 `_AXUIElementGetWindow`를 사용해 `CGWindowID ↔ AXUIElement(AXWindow)`를 정확히 1:1 매핑한다. (실패 시에만 프레임·제목 매칭으로 폴백.)
- **조기 가지치기 & 초압축 출력**:
  - `scope: "interactive"`(기본값): 버튼·입력칸·링크·탭·체크박스·메뉴·리스트 항목·포커스 요소와 핵심 제목/문구 중심으로 수집해 트리를 작고 빠르게 유지한다. 필요 시 `scope: "full"`로 전체 텍스트 읽기 가능.
  - 의미 없는 래퍼(`AXGroup`/`AXScrollArea` 중 이름·값·액션 없고 자식이 1개인 노드) 자동 평탄화.
  - **좌표(`bounds`)는 기본 생략**해 토큰을 절반 가까이 줄인다 (`include_bounds: true` 요청 시 또는 `mac_press`/`mac_set_value` 실패 응답에 해당 요소의 정확한 `frame`을 자동 포함해 폴백 클릭이 바로 가능하게 함).
  - 요소당 타임아웃 `0.15s`, 전체 예산(`WindowContextGrab` `0.35s`, `mac_read` `1.5s`)으로 응답 없는 앱 방어.
- **Electron / Chromium 앱 자동 활성화 (명시적 `mac_read` 한정)**:
  - 질문 시점의 수동 프리-스냅샷에서는 대상 앱 상태를 건드리지 않는다(빠르고 비침해적).
  - AI가 명시적으로 `mac_read`를 불렀는데 대상 앱의 AX 트리가 비어 있거나(< 3개) 얕은 경우, 해당 `pid`에 한해 `AXManualAccessibility = true` 및 `AXEnhancedUserInterface = true`를 1회 설정(PID별 캐시)하고 ~120ms 대기 후 다시 읽어 VS Code·Slack·Notion·Aside·Chrome에서도 AX 트리가 열리게 한다.

### 4.5 `aide-mac` MCP 도구 설계 (14개)

#### A. 탐색·읽기 (백그라운드, 이미지 없음)
1. **`mac_apps`**: 실행 중인 일반 앱 목록(`name`, `bundle_id`, `pid`, `active`, `hidden`). `launch` 옵션으로 앱 열기/전환도 지원하거나 별도 `mac_launch` 분리.
2. **`mac_windows`**: 창 목록(`window_id`, `pid`, `app`, `title`, `frame`, `minimized`, `on_screen`). `pid`/`app` 필터 지원. 화면 기록 권한 없이도 `_AXUIElementGetWindow` + AX로 창 제목과 최소화 상태를 정확히 제공.
3. **`mac_read`**:
   - 입력: `pid` (또는 `app`), `window_id` (선택), `scope: "interactive" | "full"` (기본 `"interactive"`), `find` (텍스트/역할 필터), `max_depth` (기본 8), `max_elements` (기본 150), `include_bounds` (기본 `false`).
   - 출력: `snapshot_id` + 초압축 들여쓰기 텍스트 (예: `e12 btn "저장"`, `e15 tf "제목" val="회의록" *focused`).
   - 빈 트리(캔버스/게임/권한 없음)이면 `mac_screenshot` 사용 힌트를 명시.

#### B. 백그라운드 AX 행동 (마우스·키보드 안 건드림)
4. **`mac_press`**: `snapshot_id` + `ref` + `action` (기본 `press`; `confirm`, `cancel`, `show_menu`, `increment`, `decrement`, `pick`, `raise`).
   - 성공 시 짧은 변경 요약(창 제목/포커스 변화·새 시트/알림 여부)을 함께 반환해 확인용 `mac_read` 왕복을 줄인다.
   - 실패 시 사유 + 해당 요소의 `frame [x,y,w,h]`를 함께 반환해 필요 시 `mac_click` 폴백 가능.
5. **`mac_set_value`**: `snapshot_id` + `ref` + `text`, `append: Bool = false`, `submit: Bool = false`.
   - `kAXValueAttribute` 쓰기 가능 시 직접 설정(완전 백그라운드, 한글 완벽 지원). `submit: true`면 설정 후 `AXConfirm` 또는 엔터 처리.
   - 쓰기 불가 시 사유 + `frame` 반환.
6. **`mac_menu`**: `pid` + `path: [String]` (예: `["파일", "저장…"]`). `kAXMenuBarAttribute`를 따라 말줄임표·대소문자 무시 매칭 후 `AXPress` (완전 백그라운드).
7. **`mac_scroll`**: `pid`, `window_id`/`ref`, `direction`(`up`/`down`/`left`/`right`) 또는 `dy`/`dx`, `amount`. AX 스크롤 우선 시도, 불가 시 대상 창 좌표로 스크롤 이벤트 전송(커서 복원).
8. **`mac_window`**: `pid` + `window_id`, `action`: `focus` / `move` / `resize` / `minimize` / `close`.
9. **`mac_batch`** *(속도 핵심)*:
   - `steps`: 여러 `mac_*` 도구 호출 배열을 순서대로 한 번에 실행 (스텝 간 짧은 선택적 `delay_ms`, 기본 50ms, 실패 시 즉시 중단하고 몇 번째까지 성공했는지 + 실패 사유 반환).
   - 예: 입력칸 값 설정 + 확인 버튼 클릭 + 메뉴 저장을 LLM 1왕복으로 끝냄.

#### C. 명시적 포그라운드 폴백 (AX로 안 될 때만)
10. **`mac_click`**: 좌표 `[x, y]` (또는 `snapshot_id`+`ref` 중심), `button`(`left`/`right`), `clicks`(1/2), `modifiers`, `drag_to` (선택), `bring_to_front: Bool = true`, `restore_cursor: Bool = true`.
    - 클릭 직전 마우스 커서 좌표를 저장하고 완료 후 원래 위치로 복원.
    - `PromptBuilder` 규칙: **AX 도구로 안 될 때만 쓰고, 호출 직전 사용자에게 한 줄("잠깐 마우스를 쓸게요") 안내.**
11. **`mac_type`**: `text`, `submit: Bool = false`, `pid` (선택).
    - 한글·이모지·긴 문장이 깨지지 않도록 클립보드 백업 → 붙여넣기(`⌘V`) → 클립보드 복원(또는 짧은 ASCII는 유니코드 `CGEvent`) 방식 사용.
12. **`mac_hotkey`**: `keys: [String]` (예: `["cmd", "s"]`, `["enter"]`, `["escape"]`, `["cmd", "shift", "z"]`), `pid` (선택).

#### D. 선택적 시각 캡처 및 보조
13. **`mac_screenshot`**: `pid` + `window_id` (특정 창) 또는 `screen: true` (주 화면), `max_dimension` (기본 1280).
    - `NativeScreenCapture`(`SCScreenshotManager`)로 JPEG 저장 후 파일 경로(+ 지원 시 MCP image block) 반환. 화면 기록 권한 없으면 명확한 안내 메시지 반환.
14. **`mac_clipboard`**: `action: "read" | "write"`, `text`. *(앱 실행은 `mac_apps`의 `launch` 인자 또는 `mac_launch` — 구현자 재량)*

### 4.6 내부 화면 캡처 대체 (`TextAnchor`)

- `TextAnchor.swift` (화면 위 그림 그리기 `"find"` OCR)에서 `cua-driver call get_desktop_state` 호출을 제거하고, `NativeScreenCapture.captureDisplay()`(`SCScreenshotManager`)로 교체한다.
- `SCContentFilter(display:excludingApplications:exceptingWindows:)`로 Aide 자신(`Bundle.main.bundleIdentifier`)을 제외해 기존처럼 우리 그림·물방울은 빼고 뒤 화면만 찍는다.
- 임시 파일 디스크 I/O 없이 메모리 내 `CGImage`를 바로 Vision OCR(`VNImageRequestHandler`)에 넘겨 더 빠르게 동작한다.

### 4.7 권한·설정·온보딩 정리

- **`Permissions.swift`**:
  - `static var screenRecording: Bool { CGPreflightScreenCaptureAccess() }` 및 `requestScreenRecording()` 추가.
  - 손쉬운 사용(`accessibility`)은 **필수**, 화면 기록(`screenRecording`)은 **선택/권장**(없어도 접근성 읽기·조작은 모두 동작, 시각 캡처·그림 `find`만 제한됨을 명시).
- **UI/설정에서 `cua-driver` 제거**:
  - `Connections.swift`: `cuaDriverPath`, `installCuaDriver()`, `CuaSession` 제거.
  - `MenuBarController.swift`, `Onboarding.swift`, `MainWindow.swift`, `AppDelegate.swift`, `CuaDriverSetup`: `cua-driver` 설치·권한 확인·필수 알림 전부 제거하고 `Aide` 자체의 손쉬운 사용 + 화면 기록(선택) 상태로 단순화.
  - `PromptBuilder.swift`: `cua-driver` 언급을 `aide-mac` 규칙(프리-스냅샷 활용 → AX 백그라운드 우선 → `mac_batch`로 연속 동작 묶기 → 시각 필요 시만 `mac_screenshot` → AX 불가 시에만 안내 후 마우스/키보드 폴백)으로 전면 갱신.

---

## 5. 결정 사항 정리

### 사용자가 확정한 방향
- `cua-driver` 의존성 완전 제거.
- **접근성(AX, VoiceOver 방식) 최우선** 화면 읽기·조작.
- 질문 시 기본 컨텍스트도 스크린샷 대신 **접근성 우선**, 실제 캡처는 시각이 필요할 때만 선택적으로.
- 접근성으로 안 먹히는 예외 앱에서는 **마우스·키보드 폴백 허용**.
- **AI가 굉장히 빨리 읽고 굉장히 빨리 행동**할 수 있는 구조.
- 최소 macOS 14 상향 및 AGY 전역 `cua-computer-use` 설정 비훼손 (추천안 채택).

### 우리가 정한 기술 결정 (검토 시 확인 포인트)
1. **실행 경로**: `Aide --mac-mcp` 영속 WebSocket 프록시 → 메인 `Aide.app`의 기존 `ChromeHub`(포트 47821/47822) 경유 실행 (TCC 권한 일원화 + 메모리 내 `SnapshotStore`).
2. **질문 시 프리-스냅샷**: 질문 시작 시점에 `snapshot_id` + 조작 가능한 `e1, e2…`까지 미리 발급해 첫 턴 즉시 행동 가능하게 함.
3. **속도 3종 세트**: `AXUIElementCopyMultipleAttributeValues` 배치 IPC + 기본 좌표 생략 초압축 포맷 + `mac_batch` 일괄 실행.
4. **Electron/Chromium AX 활성화**: 질문 프리-스냅샷에서는 건드리지 않고, 명시적 `mac_read`에서 빈 트리가 나올 때만 해당 PID에 `AXManualAccessibility`/`AXEnhancedUserInterface`를 1회 활성화.
5. **창 매핑**: 직접 배포 DMG 앱이므로 `_AXUIElementGetWindow`로 `CGWindowID ↔ AXWindow` 1:1 정확 매핑(실패 시 프레임·제목 폴백).
6. **최소 macOS 버전**: macOS 14.0(Sonoma)으로 상향해 `SCScreenshotManager` 단일 경로 사용.
7. **기존 전역 `cua` 처리**: Claude는 실행 인자(`--disallowedTools`)로만, Codex는 실행 인자(`-c enabled=false`)로만 숨기고, AGY는 전역 `mcp_config.json`의 `cua-computer-use`를 건드리지 않은 채 `aide-mac`을 추가 등록(파일 없으면 새로 생성).

### 구현자(계획 단계)에게 맡기는 세부 사항
- `mac_apps` 내 `launch` 통합 vs `mac_launch` 분리.
- `SnapshotStore` 정확한 캐시 용량·TTL (예: 최근 10개, 2분).
- AX 트리 평탄화 및 레이블 우선순위 세부 규칙(단위 테스트로 검증).
- `mac_screenshot` 응답의 MCP `image` 블록 + 로컬 경로 병행 형식(Claude/Codex/AGY 호환 확인).
- `AideCore` ↔ `Aide` 내부 프로토콜 파일 분리 및 타입 명명.

---

## 6. 검증 전략 (Verification)

1. **단위 테스트 (`AideCoreTests`, `swift test`)**:
   - `AXTreeFormatterTests`: 배치 속성 파싱·빈 컨테이너 평탄화·`interactive`/`full` 모드·`find` 필터·노드/문자 상한·빈 트리 힌트·질문 프리-스냅샷 요약.
   - `MacMCPTests`: `initialize`, `tools/list`, `tools/call`, `mac_batch` 순차 실행/중단, `SnapshotStore` 유효성·만료.
   - `BackendTests` / `PromptBuilderTests`: `cua-driver` 없이 세 백엔드가 `aide-mac`으로 조립되는지, Claude/Codex의 기존 `cua` 억제 인자, 프롬프트에 `cua-driver` 잔재가 없는지 확인.
2. **실제 macOS 통합·속도 검증 (`Aide Dev` 사용, 정식 `Aide.app` 무중단)**:
   - `Aide --mac-mcp`로 `mac_apps`, `mac_windows`, `mac_read`(Finder·메모·Chrome/Electron 등), `mac_menu`, `mac_press`, `mac_set_value`, `mac_batch` 실행 및 **포커스 미침해 + 읽기/행동 소요 시간(ms) 실측**.
   - `mac_screenshot`과 `TextAnchor` OCR이 `cua-driver` 없이 `SCScreenshotManager`로 정상 동작하는지 확인.
   - `mac_click`/`mac_type` 폴백에서 한글 입력과 커서 원위치 복원 확인.
   - `cua-driver`를 PATH에서 숨긴 환경에서 `Aide Dev` 종단간 동작 확인.
3. **문서·배포 정합성**:
   - 구현 완료 후 `AGENTS.md`, `README.md`, `README.ko.md`에서 `cua-driver` 필수 안내 제거 및 macOS 14+ 요구사항 반영. (`site/` 웹사이트 반영은 사용자 확인 후 진행.)
