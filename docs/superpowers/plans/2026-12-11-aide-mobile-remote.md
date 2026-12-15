# Aide Mobile Remote Implementation Plan

> **상태: 끝** (2026-12-13, v1.4.0 에 안드로이드 APK). 체크박스는 2026-12-15 에 일괄 표시. 미확인: 사용자 갤럭시 실기기(LTE)·뚜껑 닫아도 깨어 있기 — `docs/HISTORY.md` #68.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** An Android Aide app that, from anywhere, sends spoken/typed requests to the user's Mac Aide and gets streamed answers, files, Mac screenshots and a push when done — through an end-to-end-encrypted Cloudflare relay.

**Architecture:** Shared wire protocol (pairing secret → HKDF keys, AES-256-GCM envelopes, 256KB chunks) implemented twice (Swift in AideCore, Kotlin in Android) and pinned by one shared test-vector file. A Cloudflare Worker + Durable Object per paired room forwards opaque frames between role `mac` and role `phone` (Hibernation API) and sends FCM pushes. On the Mac, `RemoteBridge` keeps the socket and feeds `SessionController` through a new silent "remote turn" entry.

**Tech Stack:** Swift 6 / SwiftPM / CryptoKit / URLSessionWebSocketTask (Mac); TypeScript Cloudflare Workers + Durable Objects + vitest (`@cloudflare/vitest-pool-workers`) (relay); Kotlin + Jetpack Compose + OkHttp + CameraX/ML Kit barcode + androidx.biometric + Firebase Messaging (Android).

**Spec:** `docs/superpowers/specs/2026-12-11-aide-mobile-remote-design.md`

## Global Constraints

- Relay never sees plaintext: only room id, token hashes, frame size/time, `notify` flag, FCM token.
- User installs only Aide (Mac) + Aide (Android). No login, no Tailscale, no messenger. Pairing = one QR scan.
- Android only; min Android 10 (API 29). APK distributed via GitHub Releases + website, not Play Store.
- AES-256-GCM, 12-byte random nonce, AAD = sender role + sequence number.
- Frames ≤ 256KB; files ≤ 100MB.
- Mac handles phone turns silently: no TTS on the Mac, no bubble/orb. Agent cursor stays.
- Mac busy with another turn → phone gets `busy`; the Mac turn is not interrupted.
- Push text is fixed ("작업이 끝났어요" / "Your task is done"); content only travels encrypted.
- Android: screen B (companion, hold-to-talk) is the default; swipe up → A (chat), swipe down → B. B-asked answers are read aloud by phone TTS; A-typed answers are text only.
- Android biometric/device-credential lock on open, default ON, user can turn off. No Mac-side confirmation on pairing.
- Mac sleep: (1) "밖에서 쓰기" switch = idle-sleep assertion, no admin; (2) "뚜껑 닫아도 깨어 있기" = admin once, active only on AC power; (3) phone shows "맥이 잠들었거나 꺼져 있어요 · 마지막 연결 HH:MM".
- Every user-visible string in both Korean and English (`L("…","…")` on Mac, `values/` + `values-ko/` on Android).
- AGENTS.md rules apply: never quit TermHub or the installed Aide for experiments (use Aide Dev), never steal focus, Keychain only via `/usr/bin/security`, no secrets in git (FCM service account, APK keystore, Cloudflare tokens stay outside the repo), after each Mac app change rebuild DMG + commit + push, no GitHub Release unless the user asks, update AGENTS.md §14 at the end.

## Review Focus

1. **Phone drops mid-answer** (app backgrounded, LTE blip) → on reconnect the phone gets the rest/final answer exactly once (Task 4 `outboxDeliversOnceAfterReconnect`).
2. **Mac already busy with a local turn when the phone asks** → phone shows busy, local turn keeps running (Task 3 `remoteTurnWhileBusyReturnsBusy`).
3. **`aide_send_to_phone` with a missing path, a folder, or >100MB** → AI gets a clear error string, phone gets nothing broken (Task 5 `sendToPhoneRejects*`).
4. **Lid closed with no display / no screen-recording permission** → "화면" button answers with a readable reason, not a hang (Task 6 `screenshotUnavailableReason`).
5. **Re-paired Mac; old phone still has the old secret** → relay rejects (401), app shows "다시 연결해 주세요" and offers QR scan (Task 2 `rejectsUnknownToken`, Task 8 `unauthorizedShowsRepair`).

---

## File Structure

```
Sources/AideCore/Remote/
  RemotePairing.swift      secret, QR URL encode/parse, HKDF derivation
  RemoteCrypto.swift       seal/open envelopes (AES-GCM, AAD)
  RemoteMessage.swift      Codable message enum + JSON
  RemoteChunker.swift      split/join payloads ≤256KB, file transfer bookkeeping
  RemoteOutbox.swift       pending results while phone offline, dedupe by id
Sources/Aide/Remote/
  RemoteBridge.swift       socket, reconnect, wiring to SessionController / capture / files
  RemoteSettingsView.swift "폰 연결" section in MainWindow (QR, disconnect, sleep switches)
  AwakeKeeper.swift        idle-sleep assertion + lid-closed helper install/toggle
Tests/AideCoreTests/
  RemoteProtocolTests.swift, RemoteOutboxTests.swift, RemoteTurnTests.swift
  Fixtures/remote-vectors.json   ← shared with Android
relay/
  package.json, wrangler.toml, src/index.ts (Worker), src/room.ts (DO), src/fcm.ts, test/room.test.ts
android/
  settings.gradle.kts, app/build.gradle.kts, app/src/main/java/app/aide/mobile/...
    protocol/ (Pairing.kt, Crypto.kt, Message.kt, Chunker.kt)
    net/RelayClient.kt, data/RemoteRepository.kt, data/SecretStore.kt
    ui/VoiceScreen.kt (B), ui/ChatScreen.kt (A), ui/Companion.kt, ui/PairScreen.kt, ui/LockGate.kt
    push/AidePushService.kt, update/UpdateChecker.kt
  app/src/test/... (JVM tests reading ../../Tests/AideCoreTests/Fixtures/remote-vectors.json)
scripts/release-android.sh
```

---

### Task 1: Wire protocol in AideCore + shared test vectors

**Files:**
- Create: `Sources/AideCore/Remote/RemotePairing.swift`, `RemoteCrypto.swift`, `RemoteMessage.swift`, `RemoteChunker.swift`
- Create: `Tests/AideCoreTests/RemoteProtocolTests.swift`, `Tests/AideCoreTests/Fixtures/remote-vectors.json`
- Modify: `Package.swift` only if the Fixtures folder is not already a test resource.

**Interfaces:**
- Produces:
  - `public struct RemotePairing: Equatable { public let secret: Data /*32B*/; public let relay: URL; public static func generate(relay: URL) -> RemotePairing; public init?(qr: String); public var qr: String /* "aide://pair?v=1&k=<b64url>&r=<url-encoded relay>" */; public var roomId: String; public var macToken: String; public var phoneToken: String; public var key: SymmetricKey }`
  - Derivation: HKDF-SHA256(ikm: secret, salt: "aide-remote-v1", info: "room"|"mac"|"phone"|"key"), 32 bytes each; roomId/tokens = lowercase hex of first 16 bytes; key = full 32 bytes.
  - `public enum RemoteRole: String, Codable { case mac, phone }`
  - `public enum RemoteCrypto { static func seal(_ plain: Data, key: SymmetricKey, sender: RemoteRole, seq: UInt64) throws -> Data; static func open(_ frame: Data, key: SymmetricKey) throws -> (plain: Data, sender: RemoteRole, seq: UInt64) }` — frame = `[1B role 0=mac 1=phone][8B seq BE][12B nonce][ciphertext+16B tag]`, AAD = first 9 bytes.
  - `public enum RemoteMessage: Codable, Equatable` with cases (JSON key `"t"`): `hello(lastSeen: String?)`, `ask(id: String, text: String, spoken: Bool)`, `delta(id: String, text: String)`, `status(id: String, phase: String /* thinking|looking|working */)`, `done(id: String, text: String)`, `error(id: String, message: String)`, `busy(id: String)`, `screenshotRequest(id: String)`, `fileStart(id: String, name: String, size: Int, mime: String, caption: String?)`, `fileChunk(id: String, index: Int, data: Data)`, `fileEnd(id: String, chunks: Int, sha256: String)`, `history(messages: [HistoryItem])`, `ack(id: String)`, `macState(awake: Bool, screen: Bool)`. `HistoryItem { id, role: "user"|"assistant", text, date }`.
  - `public enum RemoteChunker { static let maxFrame = 256 * 1024; static let maxFile = 100 * 1024 * 1024; static func chunks(of data: Data, size: Int = 192 * 1024) -> [Data] }` (192KB raw leaves room for base64+JSON+crypto under 256KB).

- [x] **Step 1: Write failing tests** in `RemoteProtocolTests.swift`:
  - `qrRoundTrip`: `RemotePairing(qr: p.qr) == p`; `RemotePairing(qr: "aide://pair?v=2&k=…")` is nil; bad base64 is nil.
  - `derivationMatchesVectors`: for each vector in `remote-vectors.json` (`{secretB64, roomId, macToken, phoneToken, keyHex}`), derived values equal.
  - `sealOpenRoundTrip` and `openRejectsTamper` (flip one ciphertext byte → throws; flip role byte → throws).
  - `openFixedVector`: the vector's `{keyHex, role, seq, nonceHex, plainUtf8, frameB64}` — `open(frameB64)` gives plain/role/seq (seal uses random nonce, so add `internal static func seal(…, nonce:)` for this test).
  - `messageJSONStable`: `RemoteMessage.ask(id:"a1",text:"hi",spoken:true)` encodes to exactly the vector's JSON string; decodes back.
  - `chunksStayUnderFrameLimit`: 1MB data → every sealed `fileChunk` frame `< RemoteChunker.maxFrame`; joined chunks == data.
- [x] **Step 2: Run** `swift test --filter RemoteProtocolTests` → FAIL (types missing).
- [x] **Step 3: Generate the vectors once** with a throwaway Swift snippet using the implementation-to-be's exact algorithm (fixed secret `0x00…1f`, fixed nonce `0x00…0b`), and commit them; the Android tests (Task 7) read the same file.
- [x] **Step 4: Implement** the four files (CryptoKit `HKDF<SHA256>`, `AES.GCM`). Data in JSON as base64 (default `JSONEncoder` Data strategy); `outputFormatting = [.sortedKeys]` so JSON is byte-stable.
- [x] **Step 5: Run** `swift test --filter RemoteProtocolTests` → PASS; full `swift test` still green.
- [x] **Step 6: Commit** `feat(remote): wire protocol, pairing and crypto with shared vectors`.

---

### Task 2: Cloudflare relay

**Files:**
- Create: `relay/package.json`, `relay/wrangler.toml`, `relay/tsconfig.json`, `relay/src/index.ts`, `relay/src/room.ts`, `relay/src/fcm.ts`, `relay/test/room.test.ts`, `relay/vitest.config.ts`, `relay/.gitignore` (`node_modules`, `.wrangler`, `.dev.vars`)

**Interfaces:**
- Consumes: room id / token format from Task 1 (hex strings).
- Produces (HTTP/WS API the Mac and Android use):
  - `GET wss://<relay>/v1/room/<roomId>?role=mac|phone` with header `Authorization: Bearer <token>` → 101, else 401 (bad/unknown token) / 400.
  - First successful connection of each role stores `sha256(token)` for that role (trust on first use per room). A different token for an already-claimed role → 401. Mac sends `POST /v1/room/<roomId>/reset` (mac token) when re-pairing: clears phone hash + FCM token.
  - Binary frames forwarded verbatim to the other role. If other role absent → server sends text frame `{"relay":"peer-offline"}`.
  - Text control frames from clients (never encrypted, no content): `{"relay":"fcm","token":"…"}` (phone), `{"relay":"notify"}` (mac → push if phone not connected), `{"relay":"presence"}` → reply `{"relay":"presence","mac":bool,"phone":bool,"macLastSeen":epochMs}`.
  - Ping: `setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping","pong"))`.
  - Push: `fcm.ts` `sendPush(env, fcmToken, lang)` → FCM HTTP v1 with service-account JWT from secret `FCM_SERVICE_ACCOUNT` (JSON). Title "Aide", body fixed per Global Constraints.

- [x] **Step 1: Scaffold** with `npm create cloudflare@latest relay -- --type hello-world --ts --no-deploy --no-git`, then add DO binding `ROOM` (class `Room`, SQLite-backed migration) to `wrangler.toml`; add `@cloudflare/vitest-pool-workers`.
- [x] **Step 2: Write failing tests** `relay/test/room.test.ts`:
  - `forwardsBinaryBothWays`: mac + phone connect, mac sends bytes → phone receives identical bytes, and back.
  - `peerOfflineWhenAlone`: only mac connected, sends → gets `{"relay":"peer-offline"}`.
  - `rejectsUnknownToken`: after phone claimed with token A, connecting with token B → 401.
  - `resetAllowsNewPhone`: mac `POST …/reset` → token B accepted.
  - `sameRoleReplacesOld`: second mac connection closes the first.
  - `notifyPushesOnlyWhenPhoneAway`: with `fetch` mocked for FCM, `notify` while phone connected → 0 calls; after phone disconnects → 1 call, body contains no message content.
  - `presenceReportsMacLastSeen`.
- [x] **Step 3: Run** `cd relay && npx vitest run` → FAIL.
- [x] **Step 4: Implement** `index.ts` (route, 400/404, pass to `env.ROOM.idFromName(roomId)`), `room.ts` (Hibernation API: `ctx.acceptWebSocket(ws, [role])`, `ctx.getWebSockets(role)`, `webSocketMessage`, `webSocketClose`; hashes + fcm token + macLastSeen in `ctx.storage`), `fcm.ts` (RS256 JWT via WebCrypto, token cached in memory).
- [x] **Step 5: Run** `npx vitest run` → PASS.
- [x] **Step 6: Commit** `feat(relay): Cloudflare room relay with hibernation and FCM push`. (Deploy happens in Task 10.)

---

### Task 3: Silent remote turns in SessionController

**Files:**
- Modify: `Sources/AideCore/SessionController.swift` (new entry + callbacks), `Sources/AideCore/PromptBuilder.swift` (remote line ko/en)
- Create: `Tests/AideCoreTests/RemoteTurnTests.swift`

**Interfaces:**
- Produces:
  - `public func submitRemote(id: String, text: String, spoken: Bool) -> Bool` — returns `false` (and does nothing) if `turnInFlight`; otherwise sends like `submitTyped` (no screenshot, no snapshot) with `PromptBuilder.remoteLine` prepended, marks the turn `remoteTurnId = id`.
  - `public var onRemoteEvent: ((RemoteMessage) -> Void)?` — emits `.status(id, phase)` on phase changes, `.delta(id, text)` on visible answer text (draw blocks already stripped by the existing pipeline), `.done(id, fullText)` / `.error(id, message)` at turn end.
  - `public private(set) var remoteTurnId: String?` — non-nil while a remote turn runs; AppDelegate uses it to suppress bubble (Task 6).
  - During a remote turn: no `speaker.speak` at all (Mac stays silent), `onVoiceAnswer` not called.
  - `PromptBuilder.remoteLine`: ko `"[사용자는 밖에서 폰으로 묻고 있다. 맥 화면은 사용자에게 안 보인다. 파일이나 화면을 보여 줘야 하면 aide_send_to_phone 을 써라. 답은 짧게.]"`, en `"[The user is away and asking from their phone. They cannot see the Mac screen. Use aide_send_to_phone to deliver files or a screenshot. Keep answers short.]"`.

- [x] **Step 1: Write failing tests** (use the existing fake backend pattern in `SessionControllerTests.swift`):
  - `remoteTurnStreamsDeltasAndDone`: `submitRemote("r1","hi",spoken:true)` → backend receives text containing `remoteLine` and "hi"; fake deltas → `onRemoteEvent` gets `.delta("r1",…)` then `.done("r1", full)`.
  - `remoteTurnIsSilent`: fake speaker records zero `speak` calls even with `speakAnswers` true and `spoken: true`.
  - `remoteTurnWhileBusyReturnsBusy`: start a local `submitTyped`, then `submitRemote` → returns false, local turn still in flight (not interrupted).
  - `remoteTurnErrorEmitsError`.
  - `remoteTurnIdClearsAtEnd`.
- [x] **Step 2: Run** `swift test --filter RemoteTurnTests` → FAIL.
- [x] **Step 3: Implement** in `SessionController`: reuse private `send(…)` with a new `remote: String?` parameter; gate `speakNew`/`speak` on `remoteTurnId == nil`; emit events where `answerText`/`phase` are already updated and at the existing turn-end path. Add `remoteLine` to `PromptBuilder` (both languages).
- [x] **Step 4: Run** `swift test` → all PASS.
- [x] **Step 5: Commit** `feat(remote): silent remote turns in SessionController`.

---

### Task 4: Outbox (deliver once after reconnect)

**Files:**
- Create: `Sources/AideCore/Remote/RemoteOutbox.swift`, `Tests/AideCoreTests/RemoteOutboxTests.swift`

**Interfaces:**
- Produces: `public struct RemoteOutbox { public mutating func enqueue(_ m: RemoteMessage); public mutating func drain() -> [RemoteMessage]; public mutating func ack(_ id: String) }`
  - Keeps only what the phone must not miss: `.done`, `.error`, `.busy`, file transfers (`fileStart…fileEnd` as one unit). `.delta`/`.status` are not queued (live only) — the final `.done` carries full text.
  - `drain()` returns queued items in order without removing them; `ack(id)` removes everything with that id. Cap: last 20 results; files kept by path reference, not bytes (bytes re-read at send time).

- [x] **Step 1: Failing tests**: `outboxDeliversOnceAfterReconnect` (enqueue done r1 → drain [r1] → ack r1 → drain []), `deltasAreNotQueued`, `capKeepsNewest20`, `fileUnitStaysTogether`.
- [x] **Step 2: Run** `swift test --filter RemoteOutboxTests` → FAIL.
- [x] **Step 3: Implement.** For files store `fileStart` + source path; Task 5 re-chunks on drain.
- [x] **Step 4: Run** → PASS.
- [x] **Step 5: Commit** `feat(remote): outbox for results the phone missed`.

---

### Task 5: RemoteBridge (Mac app) + `aide_send_to_phone`

**Files:**
- Create: `Sources/Aide/Remote/RemoteBridge.swift`
- Modify: `Sources/AideCore/AideTools.swift` (tool definition + validation), `Sources/Aide/ChromeHub.swift` (route tool `aide_send_to_phone` from the `tool` role to the bridge instead of the extension), `Sources/AideCore/ToolKind.swift` (`aide_send_to_phone` = act), `Sources/Aide/Keychain.swift` (generic-password helpers for service `aide-remote`, account `pairing`, value = `RemotePairing.qr`)
- Test: `Tests/AideCoreTests/RemoteProtocolTests.swift` (validation tests)

**Interfaces:**
- Consumes: Task 1 types, Task 3 `submitRemote`/`onRemoteEvent`, Task 4 `RemoteOutbox`, `NativeScreenCapture.captureDisplay(maxDimension:)`, `ConversationStore.current?.messages`.
- Produces:
  - `@MainActor final class RemoteBridge { init(session: SessionController, conversations: () -> ConversationStore); var pairing: RemotePairing?; func start(); func stop(); func repair() -> RemotePairing /* new secret, POST reset, save to Keychain */; func sendFile(path: String, caption: String?) -> String /* result text for the AI */; @Published var state: (connected: Bool, phoneOnline: Bool) }`
  - `AideTools.sendToPhoneTool` definition: name `aide_send_to_phone`, args `path` (string, absolute, or the literal `"screenshot"`), `caption` (optional). Description (ko, as AI-facing text is Korean per AGENTS.md §8.8): "폰으로 밖에 있는 사용자에게 파일이나 지금 맥 화면 사진을 보낸다. path 는 절대 경로 또는 \"screenshot\". 100MB 까지."
  - `public static func validateSendToPhone(path: String, fileManager: FileManager = .default) -> String?` (AideCore) — returns an error string or nil. Errors: not found → "파일이 없어요: <path>", directory → "폴더는 못 보내요. 압축해서 보내 주세요", >100MB → "100MB 가 넘어서 못 보내요 (<size>MB)".
- Behavior:
  - URLSessionWebSocketTask to `relay/v1/room/<roomId>?role=mac` with Bearer `macToken`; ping every 25s; reconnect backoff 1,2,4…30s, immediate on `NSWorkspace.didWakeNotification` and network path change (`NWPathMonitor`).
  - On phone `hello` → send `history` (last 50 messages of current room) then `outbox.drain()`; on `ack` → `outbox.ack`.
  - On `ask` → `session.submitRemote`; if false → `busy`. `onRemoteEvent` → seal & send live; `.done/.error` also enqueue; at `.done/.error` send `{"relay":"notify"}`.
  - On `screenshotRequest` → capture JPEG (quality 0.7, max 2000px) → file transfer with name `screen-HHmm.jpg`; if capture nil → `.error(id, reason)` where reason comes from Task 6's `screenshotUnavailableReason()`.
  - Files: `fileStart` → `fileChunk` (192KB) → `fileEnd` with sha256; wait for `ack` every 32 chunks before continuing (simple window).
  - Sequence numbers: per-connection counter persisted in memory; receiver rejects seq ≤ last seen per sender (replay).

- [x] **Step 1: Failing tests** (AideCore): `sendToPhoneRejectsMissing`, `sendToPhoneRejectsFolder`, `sendToPhoneRejectsOver100MB` (sparse file via `FileHandle.truncate(atOffset:)`), `sendToPhoneAcceptsScreenshotLiteral`, and `allToolsIncludesSendToPhone` in `ChromeBridgeTests`.
- [x] **Step 2: Run** `swift test` → FAIL.
- [x] **Step 3: Implement** validation + tool def in AideCore; then `RemoteBridge`; hub route: in `ChromeHub`'s `tool` call handling, `if toolName == "aide_send_to_phone"` → `DispatchQueue.main.async { bridge.sendFile… }` and reply with the result text.
- [x] **Step 4: Run** `swift test` → PASS; `swift build` OK.
- [x] **Step 5: Manual check** with Aide Dev against `wrangler dev` (relay running locally, `relay` URL overridden by env `AIDE_RELAY=ws://127.0.0.1:8787`) and a tiny Node phone stub `relay/test/phone-stub.mjs` (uses the vectors' algorithm via WebCrypto) — ask "안녕" → stub prints deltas + done; ask for a file → stub writes it and sha256 matches.
- [x] **Step 6: Commit** `feat(remote): Mac RemoteBridge and aide_send_to_phone tool`.

---

### Task 6: Mac settings, silent UI, sleep

**Files:**
- Create: `Sources/Aide/Remote/RemoteSettingsView.swift`, `Sources/Aide/Remote/AwakeKeeper.swift`
- Modify: `Sources/Aide/MainWindow.swift` (settings section "폰 연결 · Phone"), `Sources/Aide/AppDelegate.swift` (create/start bridge, suppress bubble when `session.remoteTurnId != nil`, `--render-main settings` sample shows QR placeholder), `Sources/AideCore/Settings.swift` (`remoteEnabled`, `awayMode`, `lidAwake` bools, default false)
- Test: `Tests/AideCoreTests/RemoteProtocolTests.swift` (`screenshotUnavailableReason`)

**Interfaces:**
- Produces:
  - `AwakeKeeper.shared.setAwayMode(_ on: Bool)` — `IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep, …, "Aide: 밖에서 쓰기")` / release.
  - `AwakeKeeper.shared.setLidAwake(_ on: Bool) -> Bool` — first enable installs (one admin prompt via `osascript -e 'do shell script "…" with administrator privileges'`) a root LaunchDaemon `com.aide.lidawake` running `/Library/Application Support/Aide/lidawake.sh` every 30s: if flag file `/Library/Application Support/Aide/lidawake.on` exists AND `pmset -g ps` says "AC Power" → `pmset -a disablesleep 1`, else `pmset -a disablesleep 0`. Toggling later only creates/removes the flag file (writable by the user: install sets owner to the user) — no more prompts. Disable + "Aide 제거 시" leaves `disablesleep 0`.
  - `public static func screenshotUnavailableReason(hasDisplay: Bool, hasPermission: Bool) -> String?` (AideCore) → ko/en text: no display → "맥 뚜껑이 닫혀 있어 화면이 없어요. 파일 일은 할 수 있어요." / no permission → "맥에서 화면 기록 권한이 필요해요 (설정 › 개인정보 보호)."; else nil.
  - Bridge also sends `macState(awake:, screen:)` on connect and when display count changes.
- UI (`RemoteSettingsView`, same glass style as other sections, no icon cards):
  - Not paired: "폰 연결하기" → shows QR (CoreImage `CIQRCodeGenerator`, 220pt) + one line "안드로이드 Aide 앱에서 찍어 주세요" + APK download link.
  - Paired: status dot (연결됨 / 폰 연결 안 됨), "다시 연결(새 QR)", "연결 끊기".
  - Switches: "밖에서 쓰기 (맥이 잠들지 않게)", "뚜껑 닫아도 깨어 있기 (전원 연결 시)" with one-line caveat about no screen when lid closed.

- [x] **Step 1: Failing test** `screenshotUnavailableReason` (3 cases).
- [x] **Step 2: Run** → FAIL. **Step 3: Implement** all above. **Step 4:** `swift test` PASS, `scripts/build-app.sh --dev`, `"build.noindex/Aide Dev.app/Contents/MacOS/Aide" --render-main /tmp/s.png settings ko --tall` → look at the image (QR section visible, text fits).
- [x] **Step 5: Manual** (Aide Dev): turn on 밖에서 쓰기 → `pmset -g assertions | grep "Aide"` shows PreventUserIdleSystemSleep; off → gone. Lid-awake install is **not** run automatically — ask the user before the admin prompt.
- [x] **Step 6: Commit** `feat(remote): phone pairing settings, silent remote UI, awake modes`.

---

### Task 7: Android project + protocol (Kotlin) passing the shared vectors

**Files:**
- Create: `android/` Gradle project (Kotlin DSL, version catalog), package `app.aide.mobile`, `minSdk 29`, `targetSdk` latest stable, Compose BOM, OkHttp, kotlinx-serialization, CameraX + `com.google.mlkit:barcode-scanning` (bundled), `androidx.biometric`, `firebase-messaging`.
- Create: `android/app/src/main/java/app/aide/mobile/protocol/{Pairing.kt,Crypto.kt,Message.kt,Chunker.kt}`
- Test: `android/app/src/test/java/app/aide/mobile/protocol/ProtocolVectorsTest.kt`

**Interfaces:**
- Produces: Kotlin mirrors of Task 1 with identical bytes:
  - `data class Pairing(val secret: ByteArray, val relay: String) { companion object { fun parse(qr: String): Pairing? }; val roomId; val macToken; val phoneToken; val key: ByteArray }` (HKDF-SHA256 implemented with `javax.crypto.Mac` HmacSHA256).
  - `object Crypto { fun seal(plain: ByteArray, key: ByteArray, sender: Role, seq: Long, nonce: ByteArray = random12()): ByteArray; fun open(frame: ByteArray, key: ByteArray): Opened }` (`AES/GCM/NoPadding`, 128-bit tag).
  - `@Serializable sealed class Msg` with `@SerialName` values matching Swift `"t"` discriminator and field names; `Json { classDiscriminator = "t"; encodeDefaults = true }`; ByteArray fields as base64 strings.
- [x] **Step 1: Generate wrapper** (`gradle` is not installed: create the project with Android Studio's CLI-less template copy, or `brew install gradle` then `gradle wrapper`; ask the user before installing anything with brew).
- [x] **Step 2: Failing test** `ProtocolVectorsTest` reading `../Tests/AideCoreTests/Fixtures/remote-vectors.json` (path from `rootProject.projectDir.parentFile`): derivation equal, `open(frameB64)` equal, `Msg` JSON for the `ask` vector byte-equal, tamper → throws, `parse` rejects v=2.
- [x] **Step 3: Run** `cd android && ./gradlew :app:testDebugUnitTest` → FAIL. **Step 4: Implement.** **Step 5:** → PASS.
- [x] **Step 6: Commit** `feat(android): project scaffold and protocol matching Mac vectors`.

---

### Task 8: Android connection, pairing, storage

**Files:**
- Create: `net/RelayClient.kt`, `data/RemoteRepository.kt`, `data/SecretStore.kt`, `ui/PairScreen.kt`
- Test: `app/src/test/.../RemoteRepositoryTest.kt` (with OkHttp `MockWebServer`)

**Interfaces:**
- Produces:
  - `class RemoteRepository(scope, client: RelayClient, store: SecretStore)` exposing `StateFlow<ConnState>` (`Unpaired | Connecting | Connected(macOnline: Boolean, macLastSeen: Long?, screen: Boolean) | NeedsRepair`), `StateFlow<List<ChatItem>>` (history + live), `fun ask(text: String, spoken: Boolean): String /*id*/`, `fun requestScreenshot(): String`, `SharedFlow<Received>` (`Answer(id, text, spoken)`, `File(id, uri, name, mime, caption)`).
  - `SecretStore`: secret encrypted with an Android Keystore AES key (`KeyGenParameterSpec`, no user-auth binding — the app-level biometric gate covers access), saved in DataStore.
  - Connect only while app is in foreground (`ProcessLifecycleOwner`); on connect send `{"relay":"fcm"}`, `{"relay":"presence"}`, then sealed `hello`.
  - 401 → `NeedsRepair` and clear secret.
  - Files: write chunks to `cacheDir/incoming/<id>`, verify sha256 at `fileEnd`, move to `filesDir/received/<name>`, send `ack`. Expose via `FileProvider`.
- [x] **Step 1: Failing tests**: `unauthorizedShowsRepair` (server answers 401 → state NeedsRepair), `assemblesFileAndVerifiesSha`, `ackSentAfterDone`, `presenceOfflineShowsLastSeen`.
- [x] **Step 2: Run** → FAIL. **Step 3: Implement** (+ PairScreen: CameraX preview + ML Kit QR, accept only `aide://pair`). **Step 4:** → PASS.
- [x] **Step 5: Commit** `feat(android): relay client, pairing and secure storage`.

---

### Task 9: Android UI — B (voice, default) and A (chat), lock, i18n

**Files:**
- Create: `ui/Companion.kt`, `ui/VoiceScreen.kt`, `ui/ChatScreen.kt`, `ui/LockGate.kt`, `ui/Theme.kt`, `MainActivity.kt`, `res/values/strings.xml`, `res/values-ko/strings.xml`
- Test: `app/src/androidTest/.../ScreensTest.kt` (Compose UI test on emulator)

**Interfaces:**
- Consumes: Task 8 repository.
- Behavior (from spec §6.7 and the approved mockup `phone-modes.html`):
  - Black background, companion = rounded-superellipse dark glass with rotating cyan→purple→pink border, two eyes, 5-bar waveform while listening/speaking. No icon cards.
  - **B (start screen)**: top status line; companion center; long-press = `SpeechRecognizer` (ko-KR/en-US by app language, `EXTRA_PREFER_OFFLINE`), release → `ask(text, spoken=true)`; partial text shown under it; below: "방금 끝난 일" card (last answer/file/screenshot); "↑ 대화" hint; buttons "맥 화면 보기", "글로 쓰기" (→ A with keyboard).
  - **A**: list of `ChatItem`s (user bubble right, AI text left, file row tap=open/long-press=share, image tap=fullscreen zoom), top "화면" button, input + mic; swipe down → B.
  - Answers to `spoken=true` asks read by `TextToSpeech` when setting "답 읽어 주기" (default on).
  - Mac offline banner: "맥이 잠들었거나 꺼져 있어요 · 마지막 연결 HH:MM"; `screen=false` → "화면" disabled with the reason line.
  - `LockGate`: `BiometricPrompt` with `BIOMETRIC_STRONG or DEVICE_CREDENTIAL` on cold start and after 5 min in background; setting "앱 잠금" default on.
- [x] **Step 1: Failing UI tests**: `startsOnVoiceScreen`, `swipeUpOpensChat`, `offlineBannerShowsLastSeen`, `screenButtonDisabledWithoutScreen`, `lockShownOnStartWhenEnabled` (fake repository).
- [x] **Step 2: Run** `./gradlew :app:connectedDebugAndroidTest` on the local emulator → FAIL. **Step 3: Implement.** **Step 4:** → PASS; take emulator screenshots (`adb exec-out screencap -p`) of B, A, offline, lock, ko and en, and look at them.
- [x] **Step 5: Commit** `feat(android): voice and chat screens, app lock, ko/en`.

---

### Task 10: Push, app update, release script, deploy, end-to-end

**Files:**
- Create: `push/AidePushService.kt` (FCM: on new token → repository sends `{"relay":"fcm"}` next connect; on message → notification "Aide · 작업이 끝났어요", tap opens app), `update/UpdateChecker.kt` (GitHub latest release, asset `Aide.apk`, versionName compare, "업데이트" → `ACTION_VIEW` on the downloaded APK via `REQUEST_INSTALL_PACKAGES`), `scripts/release-android.sh` (assembleRelease with keystore from `~/.aide-android/keystore.properties`, verifies signature, prints path; uploading to a Release only when the user asks — same rule as Mac)
- Modify: `relay/wrangler.toml` (production name `aide-relay`), Mac default relay URL constant in `RemoteBridge` = deployed URL; `site/` download section gains the APK link (both languages); `README.md`/`README.en.md` short "폰 앱" section; `AGENTS.md` (§5 file table, new §8.14 "폰 원격", §14 entry)

- [x] **Step 1: Ask the user** to (a) log in once: `npx wrangler login`, (b) create a Firebase project and download `google-services.json` + a service-account JSON (we walk them through; files stay outside git: `android/app/google-services.json` is git-ignored? — it is not secret, but keep it ignored to avoid publishing the project id; service account only as `wrangler secret put FCM_SERVICE_ACCOUNT`).
- [x] **Step 2: Deploy** `cd relay && npx wrangler deploy` → note URL; `curl -i https://…/v1/room/abc` → 400/401 (not 500).
- [x] **Step 3: End-to-end** Aide Dev (Mac) ↔ emulator APK through the deployed relay:
  - "안녕" → first delta latency measured (target: Mac-local first-token time + < 1s).
  - "화면" → JPEG arrives, opens zoomed.
  - "다운로드 폴더에서 가장 최근 PDF 보내줘" → AI calls `aide_send_to_phone`, file opens, sha matches.
  - Background the app, ask from a second turn queued before backgrounding → FCM notification arrives; reopen → answer shown once.
  - 101MB file → AI reports the limit.
  - Mac busy (start an Aide Dev local turn) → phone shows busy.
- [x] **Step 4: Real device** (user's Galaxy): install APK, pair, repeat ask/screenshot/file over LTE; user confirms.
- [x] **Step 5:** Rebuild Mac DMG (`scripts/make-dmg.sh`), install the official Aide + restart main PID only (AGENTS.md §7.2), update AGENTS.md, commit, push. No GitHub Release unless the user asks.
