import Foundation

/// `aide-mac` 도구 호출 결과 (글 + 선택적 이미지 블록)
public struct MacCallResult: Equatable, Sendable {
    public let text: String
    public let isError: Bool
    public let imageBase64: String?
    public let imageMimeType: String?

    public init(text: String, isError: Bool, imageBase64: String? = nil, imageMimeType: String? = nil) {
        self.text = text
        self.isError = isError
        self.imageBase64 = imageBase64
        self.imageMimeType = imageMimeType
    }
}

/// AI CLI 가 띄우는 내장 macOS 접근성·화면 제어 MCP 서버 (`Aide --mac-mcp`)의 JSON-RPC 규칙 처리.
public enum MacMCP {
    private static func obj(_ props: [String: Any], required: [String] = []) -> [String: Any] {
        ["type": "object", "properties": props, "required": required]
    }
    private static let pidProp: [String: Any] = ["type": "integer", "description": "대상 앱 pid (mac_apps / mac_windows / 질문 머리 참고)"]
    private static let winProp: [String: Any] = ["type": "integer", "description": "창 window_id (선택)"]
    private static let snapProp: [String: Any] = ["type": "string", "description": "mac_read 또는 질문 머리가 준 snapshot_id (예: s1)"]
    private static let refProp: [String: Any] = ["type": "string", "description": "요소 번호 (예: e12)"]

    public static let tools: [[String: Any]] = [
        ["name": "mac_apps",
         "description": "실행 중인 일반 앱 목록(name, bundle_id, pid, active, hidden). launch 에 앱 이름이나 bundle_id 를 주면 앱을 연다(activate=true 면 앞으로).",
         "inputSchema": obj(["launch": ["type": "string", "description": "열 앱 이름 또는 bundle_id (선택)"],
                             "activate": ["type": "boolean", "description": "앞으로 가져올지 (기본 false)"]])],
        ["name": "mac_windows",
         "description": "화면의 창 목록(window_id, pid, app, title, frame, minimized, on_screen). pid 또는 app 으로 필터 가능. 화면 기록 권한 없이도 창 제목을 읽는다.",
         "inputSchema": obj(["pid": pidProp, "app": ["type": "string", "description": "앱 이름 필터 (선택)"]])],
        ["name": "mac_read",
         "description": "macOS 접근성(VoiceOver) 트리로 창을 초고속으로 읽는다(이미지 없음, 마우스 안 움직임). snapshot_id 와 요소 번호(e1, e2…)를 돌려준다. 기본 scope='interactive' 가 가장 빠르고, 본문 전체를 읽을 때만 scope='full'.",
         "inputSchema": obj(["pid": pidProp,
                             "app": ["type": "string", "description": "pid 대신 앱 이름 (선택)"],
                             "window_id": winProp,
                             "scope": ["type": "string", "enum": ["interactive", "full"], "description": "interactive(기본, 빠름) | full(정적 글 포함)"],
                             "find": ["type": "string", "description": "이 글·역할이 들어간 요소만 (선택)"],
                             "max_depth": ["type": "integer", "description": "최대 깊이 (기본 8)"],
                             "max_elements": ["type": "integer", "description": "최대 요소 수 (기본 150)"],
                             "include_bounds": ["type": "boolean", "description": "좌표 포함 여부 (기본 false — 생략이 더 빠름)"]])],
        ["name": "mac_press",
         "description": "백그라운드 접근성 액션 실행(마우스·초점 안 뺏음). snapshot_id + ref 에 press(기본)/confirm/cancel/show_menu/increment/decrement/pick/raise 를 수행한다. 실패하면 요소 좌표(frame)를 돌려준다.",
         "inputSchema": obj(["snapshot_id": snapProp, "ref": refProp,
                             "action": ["type": "string", "description": "press(기본)|confirm|cancel|show_menu|increment|decrement|pick|raise"]],
                            required: ["snapshot_id", "ref"])],
        ["name": "mac_set_value",
         "description": "백그라운드로 입력칸에 글 넣기(한글 완벽 지원, 마우스 안 뺏음). append=true 면 뒤에 붙임, submit=true 면 입력 후 확인/전송. 쓰기 불가면 요소 좌표(frame)를 돌려준다.",
         "inputSchema": obj(["snapshot_id": snapProp, "ref": refProp,
                             "text": ["type": "string"],
                             "append": ["type": "boolean"],
                             "submit": ["type": "boolean"]],
                            required: ["snapshot_id", "ref", "text"])],
        ["name": "mac_menu",
         "description": "앱의 상단 메뉴바 항목을 백그라운드로 실행한다(예: path=['파일','저장']). 마우스·초점을 뺏지 않는다.",
         "inputSchema": obj(["pid": pidProp,
                             "app": ["type": "string"],
                             "path": ["type": "array", "items": ["type": "string"], "description": "메뉴 경로"]],
                            required: ["path"])],
        ["name": "mac_scroll",
         "description": "창이나 요소를 스크롤한다. direction(up/down/left/right) 또는 dy/dx 지정.",
         "inputSchema": obj(["pid": pidProp, "window_id": winProp, "snapshot_id": snapProp, "ref": refProp,
                             "direction": ["type": "string", "enum": ["up", "down", "left", "right"]],
                             "amount": ["type": "integer", "description": "스크롤 세기 (기본 5)"],
                             "dy": ["type": "integer"], "dx": ["type": "integer"]])],
        ["name": "mac_window",
         "description": "창 제어: focus(앞으로) / move([x,y]) / resize([w,h]) / minimize / close.",
         "inputSchema": obj(["pid": pidProp, "window_id": winProp,
                             "action": ["type": "string", "enum": ["focus", "move", "resize", "minimize", "close"]],
                             "x": ["type": "number"], "y": ["type": "number"],
                             "width": ["type": "number"], "height": ["type": "number"]],
                            required: ["action"])],
        ["name": "mac_batch",
         "description": "여러 mac_* 행동을 한 번의 호출로 연속 실행한다(LLM 왕복 최소화). steps=[{tool, args}]. 실패하면 그 단계에서 멈추고 결과를 돌려준다.",
         "inputSchema": obj(["steps": ["type": "array", "items": ["type": "object",
                                                                 "properties": ["tool": ["type": "string"], "args": ["type": "object"]],
                                                                 "required": ["tool"]]],
                             "delay_ms": ["type": "integer", "description": "단계 사이 대기 ms (기본 50)"]],
                            required: ["steps"])],
        ["name": "mac_click",
         "description": "포그라운드 마우스 클릭 폴백(AX 도구로 안 될 때만, 직전에 사용자에게 한 줄 안내). x/y 좌표 또는 snapshot_id+ref 중심 클릭. 끝나면 원래 커서로 복원한다.",
         "inputSchema": obj(["x": ["type": "number"], "y": ["type": "number"],
                             "snapshot_id": snapProp, "ref": refProp,
                             "pid": pidProp, "window_id": winProp,
                             "button": ["type": "string", "enum": ["left", "right"]],
                             "clicks": ["type": "integer", "description": "1(기본) 또는 2(더블클릭)"],
                             "modifiers": ["type": "array", "items": ["type": "string"]],
                             "drag_to": ["type": "array", "items": ["type": "number"], "description": "[x2, y2] 드래그 끝점 (선택)"],
                             "bring_to_front": ["type": "boolean", "description": "기본 true"],
                             "restore_cursor": ["type": "boolean", "description": "기본 true"]])],
        ["name": "mac_type",
         "description": "포그라운드 키보드 입력 폴백(mac_set_value 가 안 될 때만). 한글·이모지 지원(클립보드 복원), submit=true 면 Enter.",
         "inputSchema": obj(["text": ["type": "string"], "submit": ["type": "boolean"], "pid": pidProp],
                            required: ["text"])],
        ["name": "mac_hotkey",
         "description": "키보드 단축키/키 입력 (예: keys=['cmd','s'] 또는 ['enter'] 또는 ['cmd','shift','z']).",
         "inputSchema": obj(["keys": ["type": "array", "items": ["type": "string"]], "pid": pidProp],
                            required: ["keys"])],
        ["name": "mac_screenshot",
         "description": "화면/창 스크린샷 촬영(사진·차트·디자인·빈 접근성 화면처럼 눈으로 봐야 할 때만 사용). 평소에는 mac_read 를 쓴다.",
         "inputSchema": obj(["pid": pidProp, "window_id": winProp,
                             "screen": ["type": "boolean", "description": "true 면 주 화면 전체"],
                             "max_dimension": ["type": "integer", "description": "최대 변 픽셀 (기본 1280)"]])],
        ["name": "mac_clipboard",
         "description": "시스템 클립보드 읽기(read) 또는 쓰기(write).",
         "inputSchema": obj(["action": ["type": "string", "enum": ["read", "write"]], "text": ["type": "string"]],
                            required: ["action"])],
    ]

    public static let toolNames = Set(tools.compactMap { $0["name"] as? String })

    /// 한 줄(JSON-RPC)을 처리해 답 한 줄을 돌려준다. 알림이면 nil.
    public static func handle(line: String, call: (String, [String: Any]) -> MacCallResult) -> String? {
        guard let d = line.data(using: .utf8),
              let msg = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let method = msg["method"] as? String else { return nil }
        guard let id = msg["id"] else { return nil }
        let params = msg["params"] as? [String: Any] ?? [:]
        let result: [String: Any]
        switch method {
        case "initialize":
            result = [
                "protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": "aide-mac", "version": "1.0"],
                "instructions": "macOS 앱을 접근성(AX) 우선으로 빠르게 읽고 백그라운드로 조작한다. 질문 머리에 스냅샷(s1 등)이 있으면 바로 mac_press/mac_set_value/mac_batch 를 실행하고, 시각 정보가 필요할 때만 mac_screenshot 을 쓴다. 마우스·키보드 폴백(mac_click/mac_type/mac_hotkey)은 AX 로 안 될 때만 사용한다."
            ]
        case "tools/list":
            result = ["tools": tools]
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            let r = toolNames.contains(name)
                ? call(name, args)
                : MacCallResult(text: "모르는 도구: \(name)", isError: true)
            var content: [[String: Any]] = []
            if let b64 = r.imageBase64, !b64.isEmpty {
                content.append(["type": "image", "data": b64, "mimeType": r.imageMimeType ?? "image/jpeg"])
            }
            content.append(["type": "text", "text": r.text])
            result = ["content": content, "isError": r.isError]
        case "ping":
            result = [:]
        default:
            return encode(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "지원하지 않음: \(method)"]])
        }
        return encode(["jsonrpc": "2.0", "id": id, "result": result])
    }

    /// `mac_batch` 연속 실행기 (중첩 금지, 실패 시 즉시 중단하고 진행 상황 반환)
    public static func executeBatch(steps: [[String: Any]], delayMs: Int = 50,
                                    sleep: (Int) -> Void,
                                    run: (String, [String: Any]) -> MacCallResult) -> MacCallResult {
        guard !steps.isEmpty else { return MacCallResult(text: "steps 가 비어 있어요.", isError: true) }
        guard steps.count <= 20 else { return MacCallResult(text: "steps 는 한 번에 최대 20개까지 실행할 수 있어요.", isError: true) }
        let clampedDelay = max(0, min(2000, delayMs))
        var log: [String] = []
        for (idx, step) in steps.enumerated() {
            let num = idx + 1
            guard let tool = step["tool"] as? String, !tool.isEmpty else {
                log.append("step \(num) error: tool 이름이 없어요.")
                return MacCallResult(text: log.joined(separator: "\n"), isError: true)
            }
            if tool == "mac_batch" {
                log.append("step \(num) error: nested mac_batch is not allowed.")
                return MacCallResult(text: log.joined(separator: "\n"), isError: true)
            }
            guard toolNames.contains(tool) else {
                log.append("step \(num) (\(tool)) error: 모르는 도구")
                return MacCallResult(text: log.joined(separator: "\n"), isError: true)
            }
            let args = step["args"] as? [String: Any] ?? [:]
            let r = run(tool, args)
            if r.isError {
                log.append("step \(num) (\(tool)) FAILED: \(r.text)")
                return MacCallResult(text: log.joined(separator: "\n"), isError: true)
            }
            log.append("step \(num) (\(tool)) ok: \(r.text)")
            if idx + 1 < steps.count, clampedDelay > 0 { sleep(clampedDelay) }
        }
        return MacCallResult(text: log.joined(separator: "\n"), isError: false)
    }

    static func encode(_ o: [String: Any]) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: o)) ?? Data("{}".utf8)
        return String(data: d, encoding: .utf8) ?? "{}"
    }
}

/// 스냅샷 ID(`s1`, `s2`…)별 요소 핸들 캐시 (TTL + 최대 개수 제한, 스레드 안전)
public final class MacSnapshotIndex<Entry>: @unchecked Sendable {
    private struct Snapshot {
        let id: String
        let pid: Int32
        let windowId: Int?
        let createdAt: TimeInterval
        let entries: [String: Entry]
    }

    private let lock = NSLock()
    private let maxSnapshots: Int
    private let ttl: TimeInterval
    private let now: () -> TimeInterval
    private var nextId = 1
    private var snapshots: [Snapshot] = []

    public init(maxSnapshots: Int = 12, ttl: TimeInterval = 180,
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.maxSnapshots = max(1, maxSnapshots)
        self.ttl = max(1, ttl)
        self.now = now
    }

    @discardableResult
    public func store(entries: [String: Entry], pid: Int32, windowId: Int?) -> String {
        lock.lock(); defer { lock.unlock() }
        let t = now()
        pruneLocked(now: t)
        let id = "s\(nextId)"
        nextId += 1
        snapshots.append(Snapshot(id: id, pid: pid, windowId: windowId, createdAt: t, entries: entries))
        if snapshots.count > maxSnapshots {
            snapshots.removeFirst(snapshots.count - maxSnapshots)
        }
        return id
    }

    public func lookup(snapshotId: String, ref: String) -> (entry: Entry, pid: Int32, windowId: Int?)? {
        lock.lock(); defer { lock.unlock() }
        let t = now()
        pruneLocked(now: t)
        guard let snap = snapshots.first(where: { $0.id == snapshotId }),
              let entry = snap.entries[ref] else { return nil }
        return (entry, snap.pid, snap.windowId)
    }

    public func latestSnapshotId(pid: Int32, windowId: Int?) -> String? {
        lock.lock(); defer { lock.unlock() }
        let t = now()
        pruneLocked(now: t)
        return snapshots.last { $0.pid == pid && (windowId == nil || $0.windowId == windowId) }?.id
    }

    private func pruneLocked(now t: TimeInterval) {
        snapshots.removeAll { t - $0.createdAt > ttl }
    }
}

/// AGY 전역 `~/.gemini/config/mcp_config.json` 병합기.
/// 파일이 없으면 새로 만들고, 기존 서버(예: `cua-computer-use`)는 건드리지 않은 채 `aide-chrome`·`aide-mac`만 등록/갱신한다.
public enum AgyMCPConfigMerger {
    public static func merge(existingJSON: Data?, aideExecutable: String?, winExecutable: String? = nil, toolsExecutable: String? = nil) throws -> Data {
        var root: [String: Any]
        if let data = existingJSON,
           let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = parsed
        } else {
            root = [:]
        }
        var servers = root["mcpServers"] as? [String: Any] ?? [:]
        if let aideExecutable {
            servers["aide-chrome"] = ["command": aideExecutable, "args": ["--chrome-mcp"]]
            servers["aide-mac"] = ["command": aideExecutable, "args": ["--mac-mcp"]]
        }
        if let winExecutable { servers["aide-win"] = ["command": winExecutable, "args": [String]()] }
        if let toolsExecutable { servers["aide-tools"] = ["command": toolsExecutable, "args": ["--tools-mcp"]] }
        root["mcpServers"] = servers
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }
}
