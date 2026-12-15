# Native AX-First Computer-Use (`aide-mac`) Implementation Plan

> **상태: 끝** (2026-12-09~10, 내장 `aide-mac` 이 cua-driver 를 완전 대체). 체크박스는 2026-12-15 에 일괄 표시 — 다르게 된 부분은 `docs/HISTORY.md` 2026-12-09 항목 참고.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Remove all `cua-driver` dependencies from Aide and build a fast, macOS-native, Accessibility-first (`AXUIElement`) computer-use MCP server (`aide-mac`), pre-question AX snapshots, and `ScreenCaptureKit` on-demand capture inside `Aide.app`.

**Architecture:** `Aide --mac-mcp` runs as a lightweight stdio JSON-RPC proxy holding a persistent authenticated WebSocket connection (`role: "mac-tool"`) to the existing `ChromeHub` listener (`127.0.0.1:47821`, dev `47822`) inside the main `Aide.app` process. All macOS Accessibility (`AXUIElementCopyMultipleAttributeValues`, `_AXUIElementGetWindow`), `ScreenCaptureKit` (`SCScreenshotManager`), and `CGEvent` fallback actions execute inside `Aide.app` so TCC permissions belong solely to `Aide.app` and `SnapshotStore` keeps live element refs (`e1`, `e2`…) across turns, including pre-snapshots attached directly to user questions.

**Tech Stack:** Swift 5.9+ (SwiftPM), macOS 14.0+ (`ApplicationServices`/AX, `ScreenCaptureKit`, `CoreGraphics`, `Vision`, `AppKit`, `Network`), `swift-testing` (`Testing`).

**Spec:** `docs/superpowers/specs/2026-12-09-native-computer-use-design.md`

## Global Constraints

- Minimum macOS deployment target is **macOS 14.0 (Sonoma)** in `Package.swift` and `scripts/build-app.sh` (`LSMinimumSystemVersion = 14.0`). Do NOT call `CGWindowListCreateImage`.
- Zero `cua-driver` runtime dependency, installation check, or UI requirement anywhere in `Sources/`.
- Pure logic (AX tree formatting/pruning, MCP JSON-RPC protocol, snapshot index, backend args, prompt text) lives in `Sources/AideCore/` with `swift-testing` unit tests; macOS system calls live in `Sources/Aide/`.
- All `AXUIElement`, `ScreenCaptureKit`, and `CGEvent` execution runs inside the main `Aide.app` process (never inside the CLI-spawned `--mac-mcp` child).
- Never steal keyboard focus during background AX reads/actions or dev testing (`NSApp.activate` prohibited for background operations).
- Never modify or delete pre-existing global `cua-computer-use` entries in `~/.gemini/config/mcp_config.json` or `~/.claude.json`.
- Keep installed `~/Applications/Aide.app` untouched during dev verification; test only with `build.noindex/Aide Dev.app`.
- Sandbox test command: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide`.

## Review Focus

1. **Hung or huge AX target apps (e.g. Electron/Xcode with 10,000+ nodes or unresponsive IPC):** AX reads must honor per-element (`0.15s`) and total time budgets (`0.35s` pre-snapshot, `1.5s` `mac_read`) and node/char caps without blocking the main thread or `ChromeHub` queue — pinned in Task 1 (`hugeTreeTruncatesCleanly`) and Task 5 (budget & queue isolation).
2. **Stale/expired snapshot refs and mid-batch failure:** Calling `mac_press` with an expired `snapshot_id`, unknown `ref`, or a failing step inside `mac_batch` must fail cleanly without crashing, returning the failing step index and element `frame` for fallback — pinned in Task 2 (`expiredSnapshotFails`, `batchStopsOnFailureAndReportsProgress`, `batchRejectsNestedBatch`).
3. **Empty/canvas AX trees and missing Accessibility/Screen Recording permissions:** Reading a canvas app or running without permissions must return actionable hints (`mac_screenshot` hint for empty tree; clear permission message instead of silent empty output) — pinned in Task 1 (`emptyTreeIncludesScreenshotHint`) and Task 5 (`mac_read`/`mac_screenshot` permission guards).
4. **Korean / IME text input & clipboard preservation in `mac_type` fallback:** `mac_type` must not mangle Korean/emoji characters and must restore the user's prior pasteboard contents when using paste fallback — pinned in Task 5 (`MacAutomationEngine.pasteWithClipboardRestore`).
5. **Fresh AGY install vs. existing AGY user with `cua-computer-use`:** `AgyMCPConfig` must create `~/.gemini/config/mcp_config.json` if absent, add both `aide-chrome` and `aide-mac`, and preserve any existing unrelated or `cua-computer-use` servers intact — pinned in Task 6 (`AgyMCPConfigTests` in `AideCoreTests` via pure merge helper).

---

## File Structure

| Action | Path | Responsibility |
|---|---|---|
| Modify | `Package.swift`, `scripts/build-app.sh` | Raise minimum platform to macOS 14.0 |
| Create | `Sources/AideCore/AXTree.swift` | Pure AX node model, wrapper collapsing, interactive/full filtering, compact formatting, pre-snapshot builder |
| Create | `Tests/AideCoreTests/AXTreeTests.swift` | Unit tests for `AXTree` pruning, caps, `find`, bounds, empty hint |
| Create | `Sources/AideCore/MacMCP.swift` | `MacBridgeConfig`, `MacMCP` JSON-RPC handler & 14 tool schemas, `mac_batch` runner, `MacSnapshotIndex`, `AgyMCPConfigMerger` |
| Create | `Tests/AideCoreTests/MacMCPTests.swift` | Unit tests for `MacMCP`, `mac_batch`, `MacSnapshotIndex`, `AgyMCPConfigMerger` |
| Modify | `Sources/AideCore/PromptBuilder.swift`, `SessionController.swift`, `LocalTTS.swift` | Pre-snapshot prompt injection, `aide-mac` instructions, remove `CuaDriverSetup` |
| Modify | `Sources/AideCore/Backends/{BackendFactory,ClaudeBackend,CodexBackend,AgyBackend}.swift` | Swap `cua` → `aide-mac`, suppress external `cua` in Claude/Codex, remove `cuaDriverPath` requirement |
| Modify | `Tests/AideCoreTests/{ChromeBridgeTests,ResumeTests,ModelChoiceTests,SetupTests,PromptBuilderTests,SessionControllerTests}.swift` | Update backend/prompt tests for `aide-mac` and `windowSnapshot` |
| Create | `Sources/Aide/NativeScreenCapture.swift` | `ScreenCaptureKit` (`SCScreenshotManager`) window & display capture (excluding Aide) |
| Modify | `Sources/Aide/TextAnchor.swift` | Replace `cua-driver` subprocess capture with in-memory `NativeScreenCapture.captureDisplay()` |
| Create | `Sources/Aide/MacAutomationEngine.swift` | Live macOS AX batch reader, `_AXUIElementGetWindow`, Electron AX opt-in, `SnapshotStore`, all 14 `mac_*` handlers |
| Modify | `Sources/Aide/ChromeHub.swift`, `main.swift` | Add `role: "mac-tool"` route, `MacMCPRunner` (persistent WebSocket), `AgyMCPConfig`, `--mac-mcp` flag |
| Modify | `Sources/Aide/ScreenGrab.swift`, `AppDelegate.swift` | Replace `cua-driver` JPEG grab with `WindowContextGrab` AX pre-snapshot + selection; remove `CuaSession` |
| Modify | `Sources/Aide/Permissions.swift`, `Connections.swift`, `MenuBarController.swift`, `Onboarding.swift`, `MainWindow.swift` | Add `screenRecording` permission, remove all `cua-driver` UI/checks/installers |
| Modify | `AGENTS.md`, `README.md`, `README.ko.md` | Document `aide-mac`, macOS 14+, remove `cua-driver` requirement |

---

### Task 1: Platform Floor & Pure `AXTree` Model and Compact Formatter

**Files:**
- Modify: `Package.swift:5-6`
- Modify: `scripts/build-app.sh:50-52`
- Create: `Sources/AideCore/AXTree.swift`
- Test: `Tests/AideCoreTests/AXTreeTests.swift`

**Interfaces:**
- Consumes: none (pure Foundation).
- Produces (in `AideCore`):
  - `public struct AXFrame: Equatable, Sendable { public let x, y, width, height: Double }`
  - `public struct AXRawNode: Sendable` (role, subrole, title, description, value, enabled, focused, actions: `[String]`, frame: `AXFrame?`, children: `[AXRawNode]`, opaqueIndex: `Int`)
  - `public enum AXReadScope: String, Sendable { case interactive, full }`
  - `public struct AXReadOptions: Sendable` (`scope: AXReadScope = .interactive`, `find: String? = nil`, `maxDepth: Int = 8`, `maxElements: Int = 150`, `includeBounds: Bool = false`, `maxChars: Int = 6000`)
  - `public struct AXFormattedEntry: Equatable, Sendable { public let ref: String; public let opaqueIndex: Int; public let roleShort: String; public let label: String; public let frame: AXFrame? }`
  - `public struct AXFormatOutput: Equatable, Sendable { public let text: String; public let entries: [AXFormattedEntry]; public let truncated: Bool; public let interactiveCount: Int }`
  - `public enum AXTreeFormatter { public static func format(root: AXRawNode, snapshotId: String, appName: String, windowTitle: String?, pid: Int32, windowId: Int?, options: AXReadOptions) -> AXFormatOutput }`

- [x] **Step 1: Bump deployment floor to macOS 14.0**
  - In `Package.swift`, change `platforms: [.macOS(.v13)]` to `platforms: [.macOS(.v14)]`.
  - In `scripts/build-app.sh`, change `<key>LSMinimumSystemVersion</key><string>13.0</string>` to `14.0`.

- [x] **Step 2: Write failing `AXTreeTests.swift`**
  Write tests covering:
  - `collapsesMeaninglessWrapperGroups`: nested `AXGroup` wrappers with no title/value/actions and 1 child collapse without increasing indentation.
  - `interactiveScopeSkipsPlainStaticTextUnlessFocusedOrShortTitle`: `scope: .interactive` keeps buttons/textfields/tabs/links/checkboxes/menu items with sequential `e1`, `e2`… refs and drops verbose static paragraphs; `scope: .full` includes static text.
  - `boundsOmittedByDefaultAndIncludedWhenRequested`: `includeBounds: false` omits `(x,y wxh)` from output lines while still preserving `entry.frame`; `includeBounds: true` prints `(x,y wxh)`.
  - `findFiltersCaseInsensitivelyByLabelValueOrRole`: `find: "저장"` returns matching nodes and their compact context only.
  - `hugeTreeTruncatesCleanly`: tree with 400 buttons and `maxElements: 150` / `maxChars: 3000` stops cleanly, sets `truncated == true`, and appends truncation notice.
  - `emptyTreeIncludesScreenshotHint`: root with 0 interactive/text nodes produces output mentioning `mac_screenshot`.

- [x] **Step 3: Run tests to verify they fail**
  - Run: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide --filter AXTreeTests`
  - Expected: FAIL (missing `AXTree` symbols).

- [x] **Step 4: Implement `Sources/AideCore/AXTree.swift`**
  - Map common macOS AX roles to ultra-compact tokens (`AXButton`→`btn`, `AXTextField`→`tf`, `AXTextArea`→`ta`, `AXStaticText`→`txt`, `AXLink`→`link`, `AXCheckBox`→`chk`, `AXRadioButton`→`rad`, `AXPopUpButton`→`pop`, `AXComboBox`→`combo`, `AXMenuItem`→`mi`, `AXTab`→`tab`, `AXRow`→`row`, `AXCell`→`cell`, `AXImage`→`img`, `AXWindow`→`win`, fallback lowercased role without `AX`).
  - Collapse single-child `AXGroup`/`AXScrollArea`/`AXSplitGroup`/`AXLayoutArea` nodes with empty title/description/value and no meaningful actions.
  - Format header: `[snapshot: <id> | <app> "<title>" | pid=<pid> win=<wid>]` followed by indented lines `e<n> <role> "<label>" val="<val>" [*focused] [disabled] [(x,y wxh)]`.
  - Truncate long values (> 120 chars in interactive, > 300 in full) and stop when `entries.count >= options.maxElements` or `text.count >= options.maxChars`.
  - If `entries.isEmpty` (or `interactiveCount == 0` and text < 20 chars), append hint pointing to `mac_screenshot`.

- [x] **Step 5: Run tests to verify pass and commit**
  - Run: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide --filter AXTreeTests`
  - Expected: PASS (all 6+ tests in `AXTreeTests`).
  - Commit: `git add Package.swift scripts/build-app.sh Sources/AideCore/AXTree.swift Tests/AideCoreTests/AXTreeTests.swift && git commit -m "feat(core): raise floor to macOS 14 and add AXTree compact formatter"`

---

### Task 2: Pure `MacMCP` Protocol, `mac_batch`, `MacSnapshotIndex`, and `AgyMCPConfigMerger`

**Files:**
- Create: `Sources/AideCore/MacMCP.swift`
- Test: `Tests/AideCoreTests/MacMCPTests.swift`

**Interfaces:**
- Consumes: `ChromeBridgeConfig` (shared `mcpCommand`, `port`, `tokenURL`, `isDev`).
- Produces (in `AideCore`):
  - `public struct MacCallResult: Equatable, Sendable { public let text: String; public let isError: Bool; public let imageBase64: String?; public let imageMimeType: String? }`
  - `public enum MacMCP`:
    - `public static let tools: [[String: Any]]` (14 tools: `mac_apps`, `mac_windows`, `mac_read`, `mac_press`, `mac_set_value`, `mac_menu`, `mac_scroll`, `mac_window`, `mac_batch`, `mac_click`, `mac_type`, `mac_hotkey`, `mac_screenshot`, `mac_clipboard`)
    - `public static let toolNames: Set<String>`
    - `public static func handle(line: String, call: (String, [String: Any]) -> MacCallResult) -> String?`
    - `public static func executeBatch(steps: [[String: Any]], delayMs: Int, sleep: (Int) -> Void, run: (String, [String: Any]) -> MacCallResult) -> MacCallResult`
  - `public final class MacSnapshotIndex<Entry>`:
    - `public init(maxSnapshots: Int = 12, ttl: TimeInterval = 180, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime })`
    - `public func store(entries: [String: Entry], pid: Int32, windowId: Int?) -> String` (returns `"s1"`, `"s2"`, …)
    - `public func lookup(snapshotId: String, ref: String) -> (entry: Entry, pid: Int32, windowId: Int?)?`
    - `public func latestSnapshotId(pid: Int32, windowId: Int?) -> String?`
  - `public enum AgyMCPConfigMerger`:
    - `public static func merge(existingJSON: Data?, aideExecutable: String) throws -> Data` (creates JSON from scratch if `existingJSON == nil`, sets `mcpServers["aide-chrome"]` and `mcpServers["aide-mac"]`, preserves all other entries including `cua-computer-use`).

- [x] **Step 1: Write failing `MacMCPTests.swift`**
  Write tests covering:
  - `initializeAndToolsList`: `initialize` returns `serverInfo.name == "aide-mac"`, `tools/list` returns all 14 tools with valid `inputSchema`.
  - `toolsCallTextAndImageBlocks`: `MacCallResult` with `imageBase64 != nil` emits both `{"type":"image","data":...,"mimeType":"image/jpeg"}` and `{"type":"text","text":...}` in `result.content`.
  - `unknownToolReturnsIsError`: calling `"mac_bogus"` returns `isError: true`.
  - `batchExecutesSequentiallyAndStopsOnFailure`: 4 steps where step 2 returns `isError: true` runs only steps 1–2, reports step 1 ok + step 2 error, skips steps 3–4.
  - `batchRejectsNestedBatch`: a `steps` entry with `tool: "mac_batch"` fails immediately with `isError: true`.
  - `snapshotIndexLookupEvictionAndTTL`: stores snapshots, looks up `e1`, evicts oldest past `maxSnapshots`, returns `nil` after `ttl` expires.
  - `agyMergerCreatesNewConfigAndPreservesExisting`: nil input creates valid JSON with both `aide-chrome` and `aide-mac`; existing JSON with `cua-computer-use` keeps `cua-computer-use` untouched while updating `aide-chrome` and adding `aide-mac`.

- [x] **Step 2: Run tests to verify failure**
  - Run: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide --filter MacMCPTests`
  - Expected: FAIL.

- [x] **Step 3: Implement `Sources/AideCore/MacMCP.swift`**
  - Keep tool descriptions concise and action-oriented (fast TTFT): explain AX-first background tools, `mac_batch` for multi-step sequences, `mac_screenshot` only when visuals needed, and foreground fallback (`mac_click`/`mac_type`/`mac_hotkey`) only when AX fails.
  - In `MacMCP.handle`: route `mac_batch` through `executeBatch` (or delegate to `call` if handled server-side; executing `mac_batch` inside `MacAutomationEngine` avoids N WebSocket round-trips — expose `executeBatch` as a shared helper used by `MacAutomationEngine`!).
  - Implement `MacSnapshotIndex` with deterministic `now` closure for testing and clean pruning of expired entries on `store`/`lookup`.
  - Implement `AgyMCPConfigMerger.merge(existingJSON:aideExecutable:)` with `.prettyPrinted, .sortedKeys`.

- [x] **Step 4: Run tests to verify pass and commit**
  - Run: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide --filter MacMCPTests`
  - Expected: PASS.
  - Commit: `git add Sources/AideCore/MacMCP.swift Tests/AideCoreTests/MacMCPTests.swift && git commit -m "feat(core): add MacMCP protocol, batch runner, snapshot index, and AGY config merger"`

---

### Task 3: Replace `cua-driver` in `AideCore` Backends, `PromptBuilder`, and `SessionController`

**Files:**
- Modify: `Sources/AideCore/PromptBuilder.swift`
- Modify: `Sources/AideCore/SessionController.swift:109-179`
- Modify: `Sources/AideCore/Backends/BackendFactory.swift`
- Modify: `Sources/AideCore/Backends/ClaudeBackend.swift`
- Modify: `Sources/AideCore/Backends/CodexBackend.swift`
- Modify: `Sources/AideCore/Backends/AgyBackend.swift`
- Modify: `Sources/AideCore/LocalTTS.swift:113-118` (remove `CuaDriverSetup`)
- Test: `Tests/AideCoreTests/ChromeBridgeTests.swift`, `ResumeTests.swift`, `ModelChoiceTests.swift`, `SetupTests.swift`, plus prompt/session tests (`PromptBuilderTests.swift` / `SessionControllerTests.swift`)

**Interfaces:**
- Consumes: `ChromeBridgeConfig.mcpCommand`, `AXTree` pre-snapshot string.
- Produces:
  - `PromptBuilder.userTurn(..., hasScreenshot: Bool = false, windowSnapshot: String? = nil, selection: SelectionContext? = nil, now: Date? = nil) -> String`
  - `SessionController.submitTyped(..., screenshot: URL? = nil, windowSnapshot: String? = nil, selection: SelectionContext? = nil)` and `finalTranscript(..., screenshot: URL? = nil, windowSnapshot: String? = nil, selection: SelectionContext? = nil)`
  - `ClaudeBackend.init(claudePath:model:effort:resumeId:fullTools:aideMCP:env:workspace:)` (no `cuaDriverPath`)
  - `CodexBackend.init(codexPath:model:effort:resumeId:fullTools:aideMCP:env:workspace:)` (no `cuaDriverPath`)
  - `BackendFactory.make(_:resume:)` no longer requires `cua-driver` in PATH.

- [x] **Step 1: Update & add failing tests for `aide-mac` backends, prompt, and `windowSnapshot`**
  - Update `ChromeBridgeTests.swift`, `ResumeTests.swift`, `ModelChoiceTests.swift` to drop `cuaDriverPath`, assert `aide-mac` + `--mac-mcp` in Claude & Codex configs, assert Claude includes `--disallowedTools` hiding `mcp__cua__*` and `mcp__cua-computer-use__*` without touching `~/.claude.json`, and assert Codex disables external `cua-driver` entries in `config.toml`.
  - Remove `CuaDriverSetup` test in `SetupTests.swift`.
  - Add tests verifying:
    - `PromptBuilder.systemPrompt` (both Korean & English) mentions `aide-mac` / `mac_read` / `mac_batch` / `mac_screenshot` and contains zero `"cua-driver"` or `"cua-computer-use"`.
    - `PromptBuilder.userTurn` includes `[기본 작업 대상 창 스냅샷]` / `[Default target window snapshot]` when `windowSnapshot` is non-empty and omits screenshot note when `hasScreenshot == false`.
    - `AgyBackend.instructions(fullTools:)` directs `aide-mac` instead of `cua-computer-use`.

- [x] **Step 2: Run tests to verify failure**
  - Run: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide`
  - Expected: FAIL (signature mismatches & prompt assertions).

- [x] **Step 3: Implement backend, prompt, and session changes**
  - `ClaudeBackend`: replace `cuaDriverPath` with `aideMCP: String? = ChromeBridgeConfig.mcpCommand`; add `"aide-mac": ["command": c, "args": ["--mac-mcp"]]` alongside `"aide-chrome"` when `aideMCP != nil`; add `--disallowedTools "mcp__cua__*,mcp__cua-computer-use__*"` when `fullTools == true`.
  - `CodexBackend`: replace `cuaDriverPath` with `aideMCP: String? = ChromeBridgeConfig.mcpCommand`; register `mcp_servers.aide-mac` (`--mac-mcp`) and `mcp_servers.aide-chrome` (`--chrome-mcp`); keep `serversToDisable` disabling external `cua-driver` servers (and filtering out `"aide-mac"`/`"aide-chrome"` from `otherMcpServers`).
  - `AgyBackend`: update `instructions(fullTools:)` to reference `aide-mac` tools via `call_mcp_tool`.
  - `BackendFactory`: remove `ExecutableLocator.find("cua-driver", ...)` guard completely.
  - `PromptBuilder`: rewrite Korean & English prompts to instruct: `aide-chrome` for Chrome pages → `aide-mac` AX-first for native/other apps (use attached pre-snapshot refs directly without redundant `mac_read`, combine multi-step actions with `mac_batch`, call `mac_screenshot` only when visuals are needed, use `mac_click`/`mac_type`/`mac_hotkey` only when AX fails and warn `"잠깐 마우스를 쓸게요"` / `"I'll use the mouse for a moment"` first). Update `drawingGuide` reference from `cua-driver` to `aide-mac`. Add `windowSnapshot` block in `userTurn`.
  - `SessionController`: thread `windowSnapshot: String? = nil` into `PromptBuilder.userTurn`.
  - Remove `CuaDriverSetup` from `Sources/AideCore/LocalTTS.swift`.

- [x] **Step 4: Run full `swift test` to verify all AideCore tests pass and commit**
  - Run: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide`
  - Expected: PASS (all existing + new AideCore tests pass). Note: `Aide` executable target is updated in Tasks 4–7; verify `AideCoreTests` target compiles and passes with `--filter AideCoreTests` if `Aide` target has temporary call-site updates, or update `AppDelegate`/`Connections` call-sites cleanly in Task 6/7. (Actually SwiftPM `swift test` builds `Aide` only if linked; since `AideCoreTests` depends only on `AideCore`, `swift test` passes immediately!)
  - Commit: `git add Sources/AideCore Tests/AideCoreTests && git commit -m "feat(core): switch backends and prompts from cua-driver to aide-mac"`

---

### Task 4: Native `ScreenCaptureKit` Capture & `TextAnchor` Migration

**Files:**
- Create: `Sources/Aide/NativeScreenCapture.swift`
- Modify: `Sources/Aide/TextAnchor.swift`

**Interfaces:**
- Consumes: `ScreenCaptureKit` (`SCShareableContent`, `SCContentFilter`, `SCStreamConfiguration`, `SCScreenshotManager`), `CoreGraphics`, `ImageIO`, `AideSettings.workspace`.
- Produces (in `Aide`):
  - `enum NativeScreenCapture`:
    - `static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }`
    - `static func captureDisplay(maxDimension: Int = 2400) -> CGImage?` (captures main display excluding Aide's own `Bundle.main.bundleIdentifier` windows, synchronous wrapper with 4s timeout safe for background queues)
    - `static func captureWindow(windowId: Int, maxDimension: Int = 1280) -> CGImage?`
    - `static func saveJPEG(_ image: CGImage, maxDimension: Int = 1280, quality: Double = 0.78) -> (url: URL, data: Data)?` (writes into `AideSettings.workspace/screens`, prunes to last 5 files)

- [x] **Step 1: Implement `Sources/Aide/NativeScreenCapture.swift`**
  - Use `SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)` via async `Task` + `DispatchSemaphore` (never call from `@MainActor` synchronously).
  - For `captureDisplay`: pick main display (`CGMainDisplayID()`), exclude running apps whose `bundleIdentifier == Bundle.main.bundleIdentifier`, configure `SCStreamConfiguration` scaled to `maxDimension`, call `SCScreenshotManager.captureImage(contentFilter:configuration:)`.
  - For `captureWindow`: find `SCWindow` matching `windowID == CGWindowID(windowId)`, build `SCContentFilter(desktopIndependentWindow: win)`, scale to `maxDimension`, call `SCScreenshotManager.captureImage`.
  - For `saveJPEG`: encode via `CGImageDestinationCreateWithData(..., UTType.jpeg.identifier as CFString, ...)`, write to `AideSettings.workspace/screens/shot-<ms>.jpg`, keep latest 5 files.

- [x] **Step 2: Update `Sources/Aide/TextAnchor.swift`**
  - Remove `Connections.cuaDriverPath` dependency and `capture(win:cua:)` subprocess/polling code.
  - Call `NativeScreenCapture.captureDisplay(maxDimension: 2400)` directly on the background queue and pass the in-memory `CGImage` straight to `Self.recognize(img)`.
  - Log clearly if `!NativeScreenCapture.hasPermission` (`draw: 화면 기록 권한 없음`).

- [x] **Step 3: Build check & commit**
  - Run: `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide`
  - Commit: `git add Sources/Aide/NativeScreenCapture.swift Sources/Aide/TextAnchor.swift && git commit -m "feat(capture): add ScreenCaptureKit NativeScreenCapture and migrate TextAnchor"`

---

### Task 5: Native macOS AX Engine & Foreground Fallback (`MacAutomationEngine.swift`)

**Files:**
- Create: `Sources/Aide/MacAutomationEngine.swift`

**Interfaces:**
- Consumes: `AXTree.swift` (`AXRawNode`, `AXFrame`, `AXReadOptions`, `AXTreeFormatter`), `MacMCP.swift` (`MacCallResult`, `MacSnapshotIndex`, `MacMCP.executeBatch`), `NativeScreenCapture.swift`.
- Produces (in `Aide`):
  - `final class MacAutomationEngine: @unchecked Sendable`:
    - `static let shared = MacAutomationEngine()`
    - `func call(name: String, args: [String: Any]) -> MacCallResult` (runs on a dedicated background queue, never blocks MainActor or `ChromeHub` WebSocket queue)
    - `func capturePreSnapshot(pid: Int32, windowId: Int?, budget: TimeInterval = 0.35) -> String?` (fast passive AX read — does NOT set `AXManualAccessibility`, stores live refs in `SnapshotStore`, returns formatted compact string for `PromptBuilder.userTurn`)

- [x] **Step 1: Implement `_AXUIElementGetWindow` bridge & batch AX attribute reader**
  - Declare `@_silgen_name("_AXUIElementGetWindow") private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError`.
  - Implement window lookup by `(pid, windowId)`: iterate `kAXWindowsAttribute` on `AXUIElementCreateApplication(pid)`, match `_AXUIElementGetWindow(win, &wid) == .success && Int(wid) == windowId`; fallback to `CGWindowListCopyWindowInfo` bounds+title matching if SPI fails; fallback to `kAXFocusedWindowAttribute` / first window if `windowId == nil`.
  - Implement batch reader using `AXUIElementCopyMultipleAttributeValues` fetching `[kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXEnabledAttribute, kAXFocusedAttribute, kAXPositionAttribute, kAXSizeAttribute, kAXChildrenAttribute]` in 1 IPC call per node + `AXUIElementCopyActionNames` only on interactive roles.
  - Set `AXUIElementSetMessagingTimeout(el, 0.15)` and check `ProcessInfo.processInfo.systemUptime < deadline` before descending each node.
  - Maintain `private var enabledManualAXPids: Set<Int32>` protected by lock: ONLY inside explicit `mac_read` (never in `capturePreSnapshot`), if formatted `interactiveCount < 3` and `!enabledManualAXPids.contains(pid)`, set `AXManualAccessibility = true` and `AXEnhancedUserInterface = true` on app element, mark `pid`, `Thread.sleep(forTimeInterval: 0.12)`, and re-read once.

- [x] **Step 2: Implement all 14 `mac_*` tool handlers**
  - `mac_apps`: list `.regular` running apps from `NSWorkspace.shared.runningApplications`; if `launch` (app name or bundle id) is passed, open via `NSWorkspace.shared.openApplication` (with `activates = args["activate"] as? Bool ?? false`).
  - `mac_windows`: combine `CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)` with `_AXUIElementGetWindow` + AX title/minimized (so titles & minimized status work even without Screen Recording permission!).
  - `mac_read`: resolve target window, run batch reader (`1.5s` budget, Electron opt-in if shallow), format with `AXTreeFormatter.format(...)`, store `(element, frame)` map in `MacSnapshotIndex`, return `formatted.text`. If `!AXIsProcessTrusted()`, return clear Accessibility permission error.
  - `mac_press`: lookup `(snapshot_id, ref)` in `SnapshotStore`; map action (`press`→`kAXPressAction`, `confirm`→`kAXConfirmAction`, `cancel`→`kAXCancelAction`, `show_menu`→`kAXShowMenuAction`, `increment`→`kAXIncrementAction`, `decrement`→`kAXDecrementAction`, `pick`→`kAXPickAction`, `raise`→`kAXRaiseAction`); call `AXUIElementPerformAction`. On success, wait `40ms` and report short post-action summary (window title / focused element label / sheet count). On failure, return error + `frame [x,y,w,h]` so AI can decide whether to fallback.
  - `mac_set_value`: lookup `(snapshot_id, ref)`, check `AXUIElementIsAttributeSettable(..., kAXValueAttribute)`, read existing value if `append == true`, set `kAXValueAttribute`. If `submit == true`, try `AXConfirm` (or `AXPress` on default button / return key if focused). On failure, return error + `frame`.
  - `mac_menu`: traverse `kAXMenuBarAttribute` → `kAXChildrenAttribute` matching `path` segments case-insensitively with `…`/`...` normalized; `AXPress` target item (background).
  - `mac_scroll`: try AX scroll bar / scroll area adjustment first; fallback to `CGEvent(scrollWheelEvent2Source:units:wheelCount:wheel1:wheel2:wheel3:)` at element/window center while restoring original cursor position.
  - `mac_window`: `focus` (`AXRaise` + activate app), `move` (`AXPosition`), `resize` (`AXSize`), `minimize` (`AXMinimized = true`), `close` (`kAXCloseButtonAttribute` → `AXPress`).
  - `mac_batch`: delegate to `MacMCP.executeBatch(steps:delayMs:sleep:run:)`.
  - `mac_click`: save `NSEvent.mouseLocation` (converted to CG coords), optionally activate target `pid`/`window_id` if `bring_to_front != false`, post `CGEvent` mouse down/up (single/double/right/drag with modifier flags), restore original cursor with `CGWarpMouseCursorPosition` if `restore_cursor != false`.
  - `mac_type`: optionally focus target `pid`; for ASCII short text without newlines, post Unicode `CGEventKeyboardSetUnicodeString`; for Korean/non-ASCII/multiline/long text, snapshot all `NSPasteboard.general` items/types → set text → post `⌘V` (`CGEvent`) → wait `60ms` → restore original pasteboard items; if `submit == true`, post Return key.
  - `mac_hotkey`: parse key names (`cmd`/`command`, `shift`, `opt`/`option`/`alt`, `ctrl`/`control`, `enter`/`return`, `esc`/`escape`, `tab`, `space`, `delete`/`backspace`, `up`/`down`/`left`/`right`, `f1`–`f12`, `a`–`z`, `0`–`9`) into virtual keyCode + `CGEventFlags` and post keyDown/keyUp.
  - `mac_screenshot`: check `NativeScreenCapture.hasPermission` (clear error if false); capture window or display via `NativeScreenCapture`, save JPEG, return `MacCallResult(text: "saved: <path>", isError: false, imageBase64: data.base64EncodedString(), imageMimeType: "image/jpeg")`.
  - `mac_clipboard`: read/write `NSPasteboard.general.string(forType: .string)`.

- [x] **Step 3: Compile check & commit**
  - Verify compilation of `MacAutomationEngine.swift` (once Tasks 6 & 7 finish all call-site updates, full `swift build` verifies `Aide` target; here verify syntax/types cleanly).
  - Commit: `git add Sources/Aide/MacAutomationEngine.swift && git commit -m "feat(mac): implement AX-first MacAutomationEngine with batch IPC and CGEvent fallback"`

---

### Task 6: Hub Routing, Persistent `Aide --mac-mcp` Runner, `AgyMCPConfig`, and `WindowContextGrab`

**Files:**
- Modify: `Sources/Aide/ChromeHub.swift`
- Modify: `Sources/Aide/main.swift:9-12`
- Modify: `Sources/Aide/ScreenGrab.swift`
- Modify: `Sources/Aide/AppDelegate.swift`

**Interfaces:**
- Consumes: `MacMCP.handle`, `MacAutomationEngine.shared`, `AgyMCPConfigMerger.merge`, `SessionController.finalTranscript(..., windowSnapshot:)` / `submitTyped(..., windowSnapshot:)`.
- Produces:
  - `Aide --mac-mcp` CLI entry (`MacMCPRunner.run(dev:)`) using persistent WebSocket to `ChromeHub` (`role: "mac-tool"`).
  - `AgyMCPConfig.ensure()` writing both `aide-chrome` and `aide-mac` into `~/.gemini/config/mcp_config.json` (creating file if missing, preserving pre-existing servers).
  - `ScreenGrab.take(wait:_:)` updated to deliver `(windowSnapshot: String?, selection: SelectionContext?)` (no `cua-driver`, no JPEG screenshot).

- [x] **Step 1: Extend `ChromeHub.swift` with `mac-tool` route, `MacMCPRunner`, and `AgyMCPConfig`**
  - In `ChromeHub.accept`: allow `role == "ext" || role == "tool" || role == "mac-tool"`.
  - Add `fromMacTool(_ c: NWConnection, _ msg: [String: Any])`: dispatch `MacAutomationEngine.shared.call(name: tool, args: args)` onto `DispatchQueue.global(qos: .userInitiated)` (never blocking `ChromeHub.queue`!), send back `["type": "result", "id": id, "ok": !r.isError, "text": r.text, "imageBase64": r.imageBase64, "imageMimeType": r.imageMimeType]`.
  - Update error text in `ChromeHub` (`"그동안은 cua-driver 로 하세요"` → `"그동안은 aide-mac 도구로 하세요"`).
  - Add `MacMCPRunner`: holds one persistent `URLSessionWebSocketTask` authenticated with `role: "mac-tool"` and 0600 token; reconnects automatically if disconnected; loops `readLine()` calling `MacMCP.handle(line:)`.
  - Rename/extend `AgyChromeConfig` → `AgyMCPConfig.ensure()` using `AgyMCPConfigMerger.merge(existingJSON:aideExecutable:)` (creating `~/.gemini/config/` and `mcp_config.json` if absent; atomic write via `.aide-tmp`).

- [x] **Step 2: Wire `--mac-mcp` in `Sources/Aide/main.swift`**
  - Add `if CommandLine.arguments.contains("--mac-mcp") { MacMCPRunner.run(dev: ChromeBridgeConfig.isDev) }` right next to `--chrome-mcp`.

- [x] **Step 3: Convert `ScreenGrab.swift` to AX Pre-Snapshot + Selection and update `AppDelegate.swift`**
  - In `ScreenGrab.swift`: remove `cua-driver` `Process` and JPEG files; on `start(pid:windowId:)`, launch `MacAutomationEngine.shared.capturePreSnapshot(pid: pid, windowId: windowId, budget: 0.35)` on background queue in parallel with `SelectionReader.read`.
  - Change `take(wait:_:)` callback to `(String?, SelectionContext?) -> Void` returning `(windowSnapshot, selection)` within `0.35s` deadline.
  - In `AppDelegate.swift`:
    - Call `AgyMCPConfig.ensure()`.
    - Remove `Connections.cuaDriverPath == nil` check in `firstRunChecks()`.
    - Remove `session.onTurnEnded = { CuaSession.end() }`.
    - Update `grab.take` call sites (`AIDE_ASK`, `submitTyped`, `wakeSubmitted`, `holdEnded`) to pass `windowSnapshot: snap, selection: sel` (and `screenshot: nil`) to `SessionController`.

- [x] **Step 4: Commit**
  - Commit: `git add Sources/Aide/ChromeHub.swift Sources/Aide/main.swift Sources/Aide/ScreenGrab.swift Sources/Aide/AppDelegate.swift && git commit -m "feat(mac): wire persistent --mac-mcp hub route and AX pre-snapshot on questions"`

---

### Task 7: Permissions & UI Cleanup, End-to-End Verification on `Aide Dev`, and Docs/DMG

**Files:**
- Modify: `Sources/Aide/Permissions.swift`
- Modify: `Sources/Aide/Connections.swift`
- Modify: `Sources/Aide/MenuBarController.swift`
- Modify: `Sources/Aide/Onboarding.swift`
- Modify: `Sources/Aide/MainWindow.swift`
- Modify: `AGENTS.md`, `README.md`, `README.ko.md`

**Interfaces:**
- Consumes: `NativeScreenCapture.hasPermission`, `Permissions.screenRecording`.
- Produces: Zero `cua-driver` references in `Sources/`, updated `Onboarding` / `MenuBarController` / `MainWindow` showing Aide's own Accessibility (required) + Screen Recording (optional).

- [x] **Step 1: Update `Permissions.swift` and `Connections.swift`**
  - In `Permissions.swift`: add `static var screenRecording: Bool { CGPreflightScreenCaptureAccess() }` and `static func requestScreenRecording() { _ = CGRequestScreenCaptureAccess() }`. Keep `missingNotice` requiring only `accessibility`, `microphone`, `speech` (Screen Recording is optional).
  - In `Connections.swift`: remove `cuaDriverPath`, `installCuaDriver()`, and `enum CuaSession`.

- [x] **Step 2: Clean `cua-driver` from `MenuBarController.swift`, `Onboarding.swift`, and `MainWindow.swift`**
  - `MenuBarController.swift`: remove `⚠︎ cua-driver 필요`, `cua-driver 권한 확인…`, `cua-driver (필수…)` section, `installCua`, `cuaPermissions`. Add Aide's own Screen Recording status item (`✓ 화면 기록` / `화면 기록 켜기 (선택: 사진·그림 찾기)`).
  - `Onboarding.swift`: remove `cuaPath`, `cuaAccessibility`, `cuaScreen`, `cuaChecking`, `cuaDone`, `installCua()`, `grantCua()`, `cuaPermissionStatus()`. Replace Step 4 with clean optional Screen Recording permission toggle (or keep 3 essential steps + optional Screen Recording & Wake Word so `essentialsDone = voiceDone && accessibility && aiDone`, allowing users to finish immediately once Aide has Accessibility + Voice + AI!).
  - `MainWindow.swift`: replace the `"cua-driver"` row in Settings (`MainWindow.swift:1089`) with `"화면 기록 (선택)"` / `"Screen Recording (optional)"` showing `Permissions.screenRecording` + button to open Privacy & Security › Screen Recording / request permission.

- [x] **Step 3: Grep check + Full `swift test` + `Aide Dev` release build**
  - Verify zero remaining `cua-driver` runtime references in `Sources/`:
    `grep -rn "cua-driver\|CuaSession\|CuaDriverSetup\|cuaDriverPath" Sources/` → Expected: only `CodexBackend.swift` external-server suppression check (commented clearly) and zero other hits.
  - Run `CLANG_MODULE_CACHE_PATH=/tmp/clang-cache swift test --disable-sandbox --package-path /Users/chogunhwy/Developer/Aide` → Expected: ALL tests pass.
  - Run `/Users/chogunhwy/Developer/Aide/scripts/build-app.sh --dev` → Expected: builds `build.noindex/Aide Dev.app` cleanly.

- [x] **Step 4: End-to-end live integration & latency verification on `Aide Dev`**
  - Launch `AIDE_NOWAKE=1 build.noindex/Aide Dev.app/Contents/MacOS/Aide` (do NOT touch installed `~/Applications/Aide.app`!).
  - Drive `build.noindex/Aide Dev.app/Contents/MacOS/Aide --mac-mcp` over stdio JSON-RPC to test and time (in ms):
    1. `initialize` + `tools/list` (14 tools)
    2. `mac_apps` & `mac_windows` (verify titles returned)
    3. `mac_read` on Finder / a running app (verify `snapshot_id`, `e1..eN` refs, elapsed ms, and no focus change)
    4. `mac_batch` (e.g., `mac_apps` + `mac_windows` or read + action)
    5. `mac_screenshot` (verify JPEG created and valid image block/path)
    6. `mac_clipboard` read/write round-trip
    7. Run with `PATH=/usr/bin:/bin` (hiding `cua-driver`) to confirm zero `cua-driver` dependency.
  - Terminate ONLY `Aide Dev` PID afterward.

- [x] **Step 5: Update docs (`AGENTS.md`, `README.md`, `README.ko.md`), rebuild `dist/Aide.dmg`, and commit**
  - Update `AGENTS.md` (§4, §5, §8.2, §14), `README.md`, `README.ko.md` (macOS 14+, remove `cua-driver` requirement, describe built-in `aide-mac`).
  - Run `/Users/chogunhwy/Developer/Aide/scripts/make-dmg.sh` to verify production DMG build & signing.
  - Commit all remaining changes cleanly.
