import AppKit
import AideCore
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Aide 내장 macOS 접근성(AX) 우선 자동화 엔진.
/// 메인 `Aide.app` 프로세스 안에서 실행되어 TCC 권한을 일원화하고, 스냅샷 요소 핸들(`e1`, `e2`…)을 메모리에 유지한다.
final class MacAutomationEngine: @unchecked Sendable {
    static let shared = MacAutomationEngine()

    private struct StoredRef: @unchecked Sendable {
        let element: AXUIElement
        let frame: AXFrame?
        let role: String
        let label: String
    }

    private let snapshots = MacSnapshotIndex<StoredRef>(maxSnapshots: 14, ttl: 180)
    private let stateLock = NSLock()
    /// 포그라운드 입력·클립보드 조작 직렬화 (동시 호출 시 클립보드 복원 충돌 방지)
    private let inputLock = NSLock()
    private var enabledManualAXPids: Set<Int32> = []

    private static let batchAttributes: CFArray = [
        kAXRoleAttribute as CFString,
        kAXSubroleAttribute as CFString,
        kAXTitleAttribute as CFString,
        kAXDescriptionAttribute as CFString,
        kAXValueAttribute as CFString,
        kAXEnabledAttribute as CFString,
        kAXFocusedAttribute as CFString,
        kAXPositionAttribute as CFString,
        kAXSizeAttribute as CFString,
        kAXChildrenAttribute as CFString,
    ] as CFArray

    /// 리프 깊이에서는 kAXChildrenAttribute 를 요청하지 않아 불필요한 AX 직렬화를 피한다
    private static let batchAttributesNoChildren: CFArray = [
        kAXRoleAttribute as CFString,
        kAXSubroleAttribute as CFString,
        kAXTitleAttribute as CFString,
        kAXDescriptionAttribute as CFString,
        kAXValueAttribute as CFString,
        kAXEnabledAttribute as CFString,
        kAXFocusedAttribute as CFString,
        kAXPositionAttribute as CFString,
        kAXSizeAttribute as CFString,
    ] as CFArray

    private static let skipActionRoles: Set<String> = [
        "AXStaticText", "AXImage", "AXGroup", "AXScrollArea", "AXSplitGroup", "AXLayoutArea", "AXHeading"
    ]

    // MARK: - 공개 진입점

    /// 질문 시점 초고속 프리-스냅샷 (수동 · 비침해적: Electron AX 강제 활성화 안 함, 0.35초 예산)
    func capturePreSnapshot(pid: Int32, windowId: Int?, budget: TimeInterval = 0.35) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        guard let target = resolveWindow(pid: pid, windowId: windowId) else { return nil }
        guard ProcessInfo.processInfo.systemUptime < deadline else { return nil }
        let options = AXReadOptions(scope: .interactive, find: nil, maxDepth: 7, maxElements: 90,
                                    includeBounds: false, maxChars: 2800)
        let (root, elements, rawTruncated) = readRawTree(window: target.window, maxDepth: options.maxDepth + 6,
                                                         deadline: deadline, maxVisited: 700)
        guard !elements.isEmpty else { return nil }
        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "App"
        let winTitle = stringAttr(target.window, kAXTitleAttribute)
        let placeholderId = "__pending__"
        let formatted = AXTreeFormatter.format(root: root, snapshotId: placeholderId, appName: appName,
                                               windowTitle: winTitle, pid: pid, windowId: target.windowId,
                                               options: options, rawTruncated: rawTruncated)
        // 빈 트리면 질문에 잡음만 되므로 생략 (AI 가 필요 시 mac_read / mac_screenshot 호출)
        guard !formatted.entries.isEmpty else { return nil }
        let map = buildStoredMap(entries: formatted.entries, elements: elements)
        let snapId = snapshots.store(entries: map, pid: pid, windowId: target.windowId)
        return formatted.text.replacingOccurrences(of: placeholderId, with: snapId)
    }

    /// `aide-mac` MCP 도구 실행 진입점 (백그라운드 스레드에서 호출)
    func call(name: String, args: [String: Any]) -> MacCallResult {
        switch name {
        case "mac_apps": return handleApps(args)
        case "mac_windows": return handleWindows(args)
        case "mac_read": return handleRead(args)
        case "mac_press": return handlePress(args)
        case "mac_set_value": return handleSetValue(args)
        case "mac_menu": return handleMenu(args)
        case "mac_scroll": return handleScroll(args)
        case "mac_window": return handleWindow(args)
        case "mac_batch": return handleBatch(args)
        case "mac_click": return handleClick(args)
        case "mac_type": return handleType(args)
        case "mac_hotkey": return handleHotkey(args)
        case "mac_screenshot": return handleScreenshot(args)
        case "mac_clipboard": return handleClipboard(args)
        default: return MacCallResult(text: "모르는 도구: \(name)", isError: true)
        }
    }

    // MARK: - 1. mac_apps

    private func handleApps(_ args: [String: Any]) -> MacCallResult {
        if let target = (args["launch"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !target.isEmpty {
            let activate = args["activate"] as? Bool ?? false
            return launchApp(target, activate: activate)
        }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let lines = apps.map { a -> String in
            let name = a.localizedName ?? "?"
            let bid = a.bundleIdentifier ?? ""
            var flags: [String] = []
            if a.isActive { flags.append("active") }
            if a.isHidden { flags.append("hidden") }
            let f = flags.isEmpty ? "" : " [\(flags.joined(separator: ","))]"
            return "pid=\(a.processIdentifier) \"\(name)\" (\(bid))\(f)"
        }
        return MacCallResult(text: lines.isEmpty ? "(실행 중인 앱 없음)" : lines.joined(separator: "\n"), isError: false)
    }

    private func launchApp(_ query: String, activate: Bool) -> MacCallResult {
        let ws = NSWorkspace.shared
        // 이미 실행 중이면 필요 시 활성화만
        if let running = findRunningApp(query) {
            if activate { running.activate() }
            return MacCallResult(text: "running: pid=\(running.processIdentifier) \"\(running.localizedName ?? query)\"", isError: false)
        }
        var url = ws.urlForApplication(withBundleIdentifier: query)
        if url == nil {
            let candidates = [
                "/Applications/\(query).app",
                "/System/Applications/\(query).app",
                "/System/Applications/Utilities/\(query).app",
                "\(FileManager.default.homeDirectoryForCurrentUser.path)/Applications/\(query).app",
            ]
            url = candidates.first { FileManager.default.fileExists(atPath: $0) }.map { URL(fileURLWithPath: $0) }
        }
        guard let appURL = url else {
            return MacCallResult(text: "앱을 찾을 수 없어요: \(query)", isError: true)
        }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = activate
        let sem = DispatchSemaphore(value: 0)
        final class Box: @unchecked Sendable { var app: NSRunningApplication?; var err: Error? }
        let box = Box()
        ws.openApplication(at: appURL, configuration: cfg) { app, err in
            box.app = app; box.err = err; sem.signal()
        }
        guard sem.wait(timeout: .now() + 5) == .success else {
            return MacCallResult(text: "앱 열기 시간 초과: \(query)", isError: true)
        }
        if let err = box.err { return MacCallResult(text: "앱 열기 실패: \(err.localizedDescription)", isError: true) }
        let pid = box.app?.processIdentifier ?? 0
        let name = box.app?.localizedName ?? query
        return MacCallResult(text: "opened: pid=\(pid) \"\(name)\"", isError: false)
    }

    // MARK: - 2. mac_windows

    private func handleWindows(_ args: [String: Any]) -> MacCallResult {
        let filterPid = resolvePid(args)
        let appFilter = (args["app"] as? String)?.lowercased()
        let cgList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

        // CGWindowList 에서 화면 위 보통 창(layer 0) 수집
        struct WinRow {
            var windowId: Int
            var pid: Int32
            var app: String
            var title: String
            var frame: AXFrame
            var minimized: Bool
            var onScreen: Bool
        }
        var rows: [WinRow] = []
        var seenIds = Set<Int>()
        for w in cgList {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let pid = w[kCGWindowOwnerPID as String] as? Int32,
                  let wid = w[kCGWindowNumber as String] as? Int,
                  let b = w[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: b as CFDictionary),
                  rect.width > 40, rect.height > 40 else { continue }
            if let fp = filterPid, pid != fp { continue }
            let app = (w[kCGWindowOwnerName as String] as? String)
                ?? NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?"
            if filterPid == nil, let af = appFilter, !app.lowercased().contains(af) { continue }
            let cgTitle = (w[kCGWindowName as String] as? String) ?? ""
            seenIds.insert(wid)
            rows.append(WinRow(windowId: wid, pid: pid, app: app, title: cgTitle,
                               frame: AXFrame(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height),
                               minimized: false, onScreen: true))
        }

        // 접근성으로 제목 보강(화면 기록 권한 없을 때도 정확히 표시) + 최소화 창 추가
        if AXIsProcessTrusted() {
            let pidsToCheck: [Int32]
            if let fp = filterPid {
                pidsToCheck = [fp]
            } else {
                pidsToCheck = Array(Set(rows.map(\.pid)))
            }
            let axDeadline = ProcessInfo.processInfo.systemUptime + 1.5
            var axTitleByWid: [Int: (title: String, minimized: Bool)] = [:]
            for pid in pidsToCheck {
                if ProcessInfo.processInfo.systemUptime >= axDeadline { break }
                let appEl = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(appEl, 0.15)
                for win in axWindows(of: appEl) {
                    if ProcessInfo.processInfo.systemUptime >= axDeadline { break }
                    AXUIElementSetMessagingTimeout(win, 0.15)
                    var wid: CGWindowID = 0
                    guard _AXUIElementGetWindow(win, &wid) == .success, wid != 0 else { continue }
                    let id = Int(wid)
                    let title = stringAttr(win, kAXTitleAttribute) ?? ""
                    let mini = boolAttr(win, kAXMinimizedAttribute) ?? false
                    axTitleByWid[id] = (title, mini)
                    if !seenIds.contains(id) {
                        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?"
                        let f = frameAttr(win) ?? AXFrame(x: 0, y: 0, width: 0, height: 0)
                        rows.append(WinRow(windowId: id, pid: pid, app: appName, title: title,
                                           frame: f, minimized: mini, onScreen: !mini))
                        seenIds.insert(id)
                    }
                }
            }
            for i in rows.indices {
                if let info = axTitleByWid[rows[i].windowId] {
                    if !info.title.isEmpty { rows[i].title = info.title }
                    rows[i].minimized = info.minimized
                }
            }
        }

        let lines = rows.map { r in
            let title = r.title.isEmpty ? "(제목 없음)" : "\"\(r.title)\""
            let status = r.minimized ? " [minimized]" : (r.onScreen ? "" : " [offscreen]")
            return "win=\(r.windowId) pid=\(r.pid) \(r.app) \(title) \(r.frame.compactString)\(status)"
        }
        if lines.isEmpty {
            let running = filterPid.flatMap { NSRunningApplication(processIdentifier: $0)?.localizedName }
            return MacCallResult(text: AppMatch.noWindows(query: args["app"] as? String, running: running), isError: false)
        }
        return MacCallResult(text: lines.joined(separator: "\n"), isError: false)
    }

    // MARK: - 3. mac_read

    private func handleRead(_ args: [String: Any]) -> MacCallResult {
        guard AXIsProcessTrusted() else {
            return MacCallResult(text: "손쉬운 사용(Accessibility) 권한이 필요해요. 시스템 설정 › 개인정보 보호 및 보안 › 손쉬운 사용에서 Aide 를 켜 주세요.", isError: true)
        }
        guard let pid = resolvePid(args) ?? frontmostNonAidePid() else {
            return MacCallResult(text: "대상 앱을 찾을 수 없어요. pid 또는 app 을 지정해 주세요.", isError: true)
        }
        let windowId = intArg(args, "window_id")
        guard let target = resolveWindow(pid: pid, windowId: windowId) else {
            return MacCallResult(text: "pid=\(pid) 의 창을 찾을 수 없어요. mac_windows 로 창 목록을 확인해 주세요.", isError: true)
        }
        let scope = (args["scope"] as? String).flatMap(AXReadScope.init(rawValue:)) ?? .interactive
        let options = AXReadOptions(
            scope: scope,
            find: args["find"] as? String,
            maxDepth: intArg(args, "max_depth") ?? 8,
            maxElements: intArg(args, "max_elements") ?? 150,
            includeBounds: args["include_bounds"] as? Bool ?? false,
            maxChars: scope == .full ? 9000 : 6000
        )

        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "App"
        let winTitle = stringAttr(target.window, kAXTitleAttribute)
        let placeholderId = "__pending__"

        func runPass(budget: TimeInterval) -> (AXFormatOutput, [AXUIElement]) {
            let deadline = ProcessInfo.processInfo.systemUptime + budget
            let (root, elements, rawTruncated) = readRawTree(window: target.window, maxDepth: options.maxDepth + 6,
                                                             deadline: deadline, maxVisited: 1200)
            let formatted = AXTreeFormatter.format(root: root, snapshotId: placeholderId, appName: appName,
                                                   windowTitle: winTitle, pid: pid, windowId: target.windowId,
                                                   options: options, rawTruncated: rawTruncated)
            return (formatted, elements)
        }

        var (formatted, elements) = runPass(budget: 1.5)
        // Electron/Chromium 앱에서 트리가 얕으면 명시적 mac_read 시 1회 AXManualAccessibility 활성화 후 재시도
        if formatted.interactiveCount < 3 && options.find == nil && enableManualAccessibilityIfNeeded(pid: pid) {
            Thread.sleep(forTimeInterval: 0.12)
            if let retryTarget = resolveWindow(pid: pid, windowId: target.windowId) {
                let deadline = ProcessInfo.processInfo.systemUptime + 1.2
                let (root, els, rawTruncated) = readRawTree(window: retryTarget.window, maxDepth: options.maxDepth + 6,
                                                            deadline: deadline, maxVisited: 1200)
                let retryOut = AXTreeFormatter.format(root: root, snapshotId: placeholderId, appName: appName,
                                                      windowTitle: stringAttr(retryTarget.window, kAXTitleAttribute) ?? winTitle,
                                                      pid: pid, windowId: retryTarget.windowId, options: options,
                                                      rawTruncated: rawTruncated)
                if retryOut.entries.count > formatted.entries.count {
                    formatted = retryOut
                    elements = els
                }
            }
        }

        let map = buildStoredMap(entries: formatted.entries, elements: elements)
        let snapId = snapshots.store(entries: map, pid: pid, windowId: target.windowId)
        return MacCallResult(text: formatted.text.replacingOccurrences(of: placeholderId, with: snapId), isError: false)
    }

    private func enableManualAccessibilityIfNeeded(pid: Int32) -> Bool {
        stateLock.lock()
        let already = enabledManualAXPids.contains(pid)
        if !already { enabledManualAXPids.insert(pid) }
        stateLock.unlock()
        guard !already else { return false }
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 0.15)
        let r1 = AXUIElementSetAttributeValue(appEl, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let r2 = AXUIElementSetAttributeValue(appEl, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        return r1 == .success || r2 == .success
    }

    // MARK: - 4. mac_press

    private func handlePress(_ args: [String: Any]) -> MacCallResult {
        guard let snapId = args["snapshot_id"] as? String, let ref = args["ref"] as? String else {
            return MacCallResult(text: "snapshot_id 와 ref 가 필요해요.", isError: true)
        }
        guard let hit = snapshots.lookup(snapshotId: snapId, ref: ref) else {
            return MacCallResult(text: "유효하지 않거나 만료된 요소(\(snapId)/\(ref)). mac_read 로 다시 읽어 주세요.", isError: true)
        }
        let actionKey = (args["action"] as? String)?.lowercased() ?? "press"
        let axAction: CFString = {
            switch actionKey {
            case "confirm": return kAXConfirmAction as CFString
            case "cancel": return kAXCancelAction as CFString
            case "show_menu": return kAXShowMenuAction as CFString
            case "increment": return kAXIncrementAction as CFString
            case "decrement": return kAXDecrementAction as CFString
            case "pick": return kAXPickAction as CFString
            case "raise": return kAXRaiseAction as CFString
            default: return kAXPressAction as CFString
            }
        }()

        let el = hit.entry.element
        AXUIElementSetMessagingTimeout(el, 0.5)
        var err = AXUIElementPerformAction(el, axAction)
        if err != .success && actionKey == "press" {
            // 일부 요소(메뉴·목록 등)는 AXConfirm 또는 AXPick 으로 동작한다
            for alt in [kAXConfirmAction as CFString, kAXPickAction as CFString] {
                if AXUIElementPerformAction(el, alt) == .success { err = .success; break }
            }
        }
        guard err == .success else {
            let liveFrame = frameAttr(el) ?? hit.entry.frame
            let frameHint = liveFrame.map { " frame=\($0.jsonArray)" } ?? ""
            return MacCallResult(text: "AX \(actionKey) 실패(code=\(err.rawValue))\(frameHint). 필요하면 mac_click 폴백을 쓰세요.", isError: true)
        }
        if let f = hit.entry.frame ?? frameAttr(el), f.width > 0, f.height > 0 {
            showCursor(.click, at: CGPoint(x: f.center.x, y: f.center.y), rect: f, label: L("누르기", "Press"))
        }
        Thread.sleep(forTimeInterval: 0.04)
        let summary = postActionSummary(pid: hit.pid, windowId: hit.windowId)
        return MacCallResult(text: "ok: \(actionKey) \(ref) \"\(hit.entry.label)\"\(summary)", isError: false)
    }

    // MARK: - 5. mac_set_value

    private func handleSetValue(_ args: [String: Any]) -> MacCallResult {
        guard let snapId = args["snapshot_id"] as? String, let ref = args["ref"] as? String,
              let text = args["text"] as? String else {
            return MacCallResult(text: "snapshot_id, ref, text 가 필요해요.", isError: true)
        }
        guard let hit = snapshots.lookup(snapshotId: snapId, ref: ref) else {
            return MacCallResult(text: "유효하지 않거나 만료된 요소(\(snapId)/\(ref)). mac_read 로 다시 읽어 주세요.", isError: true)
        }
        let el = hit.entry.element
        AXUIElementSetMessagingTimeout(el, 0.5)
        var settable: DarwinBoolean = false
        let checkErr = AXUIElementIsAttributeSettable(el, kAXValueAttribute as CFString, &settable)
        guard checkErr == .success && settable.boolValue else {
            let liveFrame = frameAttr(el) ?? hit.entry.frame
            let frameHint = liveFrame.map { " frame=\($0.jsonArray)" } ?? ""
            return MacCallResult(text: "이 요소는 AX 값 직접 쓰기를 지원하지 않아요\(frameHint). 필요하면 mac_click 후 mac_type 폴백을 쓰세요.", isError: true)
        }
        let append = args["append"] as? Bool ?? false
        let finalValue: String
        if append, let cur = stringAttr(el, kAXValueAttribute), !cur.isEmpty {
            finalValue = cur + text
        } else {
            finalValue = text
        }
        let err = AXUIElementSetAttributeValue(el, kAXValueAttribute as CFString, finalValue as CFTypeRef)
        guard err == .success else {
            let liveFrame = frameAttr(el) ?? hit.entry.frame
            let frameHint = liveFrame.map { " frame=\($0.jsonArray)" } ?? ""
            return MacCallResult(text: "AX 값 설정 실패(code=\(err.rawValue))\(frameHint).", isError: true)
        }
        if let f = hit.entry.frame ?? frameAttr(el), f.width > 0, f.height > 0 {
            showCursor(.type, at: CGPoint(x: f.center.x, y: f.center.y), rect: f, label: L("입력", "Type"))
        }
        var submitted = ""
        if args["submit"] as? Bool == true {
            if AXUIElementPerformAction(el, kAXConfirmAction as CFString) == .success {
                submitted = " + submitted(AXConfirm)"
            } else if NSWorkspace.shared.frontmostApplication?.processIdentifier == hit.pid && boolAttr(el, kAXFocusedAttribute) == true {
                // 대상 앱이 실제로 맨 앞이고 해당 입력칸이 포커스된 경우에만 Return 전송 (다른 앱 방해 방지)
                inputLock.lock(); defer { inputLock.unlock() }
                postKeyCombo(keyCode: UInt16(kVK_Return), flags: [])
                submitted = " + submitted(Return)"
            } else {
                submitted = " (submit 미지원 — 필요 시 확인 버튼 mac_press)"
            }
        }
        return MacCallResult(text: "ok: set_value \(ref) (\(finalValue.count) chars)\(submitted)", isError: false)
    }

    // MARK: - 6. mac_menu

    private func handleMenu(_ args: [String: Any]) -> MacCallResult {
        guard AXIsProcessTrusted() else {
            return MacCallResult(text: "손쉬운 사용(Accessibility) 권한이 필요해요.", isError: true)
        }
        guard let path = args["path"] as? [String], !path.isEmpty else {
            return MacCallResult(text: "메뉴 path 배열이 필요해요 (예: ['파일', '저장']).", isError: true)
        }
        guard let pid = resolvePid(args) ?? frontmostNonAidePid() else {
            return MacCallResult(text: "대상 앱을 찾을 수 없어요.", isError: true)
        }
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 0.3)
        var barRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXMenuBarAttribute as CFString, &barRef) == .success,
              let barRef, CFGetTypeID(barRef) == AXUIElementGetTypeID() else {
            return MacCallResult(text: "pid=\(pid) 의 메뉴바를 읽지 못했어요.", isError: true)
        }

        var container = barRef as! AXUIElement
        AXUIElementSetMessagingTimeout(container, 0.25)
        var matched: AXUIElement?
        for (idx, rawSegment) in path.enumerated() {
            let want = normalizeMenuTitle(rawSegment)
            let children = childElements(of: container)
            for child in children { AXUIElementSetMessagingTimeout(child, 0.2) }
            guard let found = children.first(where: { normalizeMenuTitle(stringAttr($0, kAXTitleAttribute) ?? "") == want })
                ?? children.first(where: { normalizeMenuTitle(stringAttr($0, kAXTitleAttribute) ?? "").contains(want) }) else {
                let avail = children.compactMap { stringAttr($0, kAXTitleAttribute) }.filter { !$0.isEmpty }.prefix(12).joined(separator: ", ")
                return MacCallResult(text: "메뉴 '\(rawSegment)' 없음 (후보: \(avail))", isError: true)
            }
            if idx == path.count - 1 {
                matched = found
            } else {
                // 메뉴바 항목 안에는 보통 단일 AXMenu 자식이 들어 있다
                let sub = childElements(of: found)
                for s in sub { AXUIElementSetMessagingTimeout(s, 0.2) }
                container = sub.first(where: { stringAttr($0, kAXRoleAttribute) == "AXMenu" }) ?? found
            }
        }
        guard let target = matched else {
            return MacCallResult(text: "메뉴 항목을 찾지 못했어요.", isError: true)
        }
        AXUIElementSetMessagingTimeout(target, 0.4)
        let err = AXUIElementPerformAction(target, kAXPressAction as CFString)
        guard err == .success else {
            return MacCallResult(text: "메뉴 실행 실패(code=\(err.rawValue))", isError: true)
        }
        return MacCallResult(text: "ok: menu \(path.joined(separator: " > "))", isError: false)
    }

    private func normalizeMenuTitle(_ s: String) -> String {
        s.replacingOccurrences(of: "…", with: "")
            .replacingOccurrences(of: "...", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    // MARK: - 7. mac_scroll

    private func handleScroll(_ args: [String: Any]) -> MacCallResult {
        guard AXIsProcessTrusted() else {
            return MacCallResult(text: "손쉬운 사용(Accessibility) 권한이 필요해요.", isError: true)
        }
        let dir = (args["direction"] as? String)?.lowercased()
        let amount = intArg(args, "amount") ?? 5
        var dy = intArg(args, "dy") ?? 0
        var dx = intArg(args, "dx") ?? 0
        if dy == 0 && dx == 0 {
            switch dir {
            case "up": dy = amount
            case "down": dy = -amount
            case "left": dx = amount
            case "right": dx = -amount
            default: dy = -amount
            }
        }

        // 대상 좌표 결정 (명시적 snapshot_id+ref 가 만료/무효면 다른 창으로 넘어가기 전에 실패 반환)
        var point: CGPoint?
        var scrollRect: AXFrame?
        if let snapId = args["snapshot_id"] as? String, let ref = args["ref"] as? String {
            guard let hit = snapshots.lookup(snapshotId: snapId, ref: ref) else {
                return MacCallResult(text: "유효하지 않거나 만료된 요소(\(snapId)/\(ref)). mac_read 로 다시 읽어 주세요.", isError: true)
            }
            if let f = frameAttr(hit.entry.element) ?? hit.entry.frame {
                point = CGPoint(x: f.center.x, y: f.center.y)
                scrollRect = f
            }
        } else if let pid = resolvePid(args) ?? frontmostNonAidePid(),
                  let target = resolveWindow(pid: pid, windowId: intArg(args, "window_id")),
                  let f = frameAttr(target.window) {
            point = CGPoint(x: f.center.x, y: f.center.y)
        }
        guard let pt = point else {
            return MacCallResult(text: "스크롤할 창이나 요소를 찾지 못했어요.", isError: true)
        }

        showCursor(.scroll, at: pt, rect: scrollRect, label: L("스크롤", "Scroll"))
        inputLock.lock(); defer { inputLock.unlock() }
        let prevCursor = currentCGMouseLocation()
        let src = CGEventSource(stateID: .privateState)
        src?.userData = SyntheticInput.tag   // 단축키 감시가 사용자 입력으로 치지 않게
        CGWarpMouseCursorPosition(pt)
        if let ev = CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 2,
                            wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0) {
            ev.location = pt
            ev.flags = []
            ev.post(tap: .cghidEventTap)
        }
        if let prevCursor {
            Thread.sleep(forTimeInterval: 0.015)
            CGWarpMouseCursorPosition(prevCursor)
        }
        return MacCallResult(text: "ok: scroll dx=\(dx) dy=\(dy) at (\(Int(pt.x)),\(Int(pt.y)))", isError: false)
    }

    // MARK: - 8. mac_window

    private func handleWindow(_ args: [String: Any]) -> MacCallResult {
        guard AXIsProcessTrusted() else {
            return MacCallResult(text: "손쉬운 사용(Accessibility) 권한이 필요해요.", isError: true)
        }
        guard let action = (args["action"] as? String)?.lowercased() else {
            return MacCallResult(text: "action(focus|move|resize|minimize|close)이 필요해요.", isError: true)
        }
        guard let pid = resolvePid(args) ?? frontmostNonAidePid(),
              let target = resolveWindow(pid: pid, windowId: intArg(args, "window_id")) else {
            return MacCallResult(text: "대상 창을 찾지 못했어요.", isError: true)
        }
        let win = target.window
        AXUIElementSetMessagingTimeout(win, 0.3)
        switch action {
        case "focus":
            _ = AXUIElementPerformAction(win, kAXRaiseAction as CFString)
            NSRunningApplication(processIdentifier: pid)?.activate()
            return MacCallResult(text: "ok: focused pid=\(pid) win=\(target.windowId ?? 0)", isError: false)
        case "move":
            guard let x = doubleArg(args, "x"), let y = doubleArg(args, "y") else {
                return MacCallResult(text: "move 에는 x, y 가 필요해요.", isError: true)
            }
            var pt = CGPoint(x: x, y: y)
            guard let val = AXValueCreate(.cgPoint, &pt),
                  AXUIElementSetAttributeValue(win, kAXPositionAttribute as CFString, val) == .success else {
                return MacCallResult(text: "창 이동 실패", isError: true)
            }
            return MacCallResult(text: "ok: moved to (\(Int(x)),\(Int(y)))", isError: false)
        case "resize":
            guard let w = doubleArg(args, "width"), let h = doubleArg(args, "height") else {
                return MacCallResult(text: "resize 에는 width, height 가 필요해요.", isError: true)
            }
            var sz = CGSize(width: w, height: h)
            guard let val = AXValueCreate(.cgSize, &sz),
                  AXUIElementSetAttributeValue(win, kAXSizeAttribute as CFString, val) == .success else {
                return MacCallResult(text: "창 크기 변경 실패", isError: true)
            }
            return MacCallResult(text: "ok: resized to \(Int(w))x\(Int(h))", isError: false)
        case "minimize":
            guard AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success else {
                return MacCallResult(text: "최소화 실패", isError: true)
            }
            return MacCallResult(text: "ok: minimized", isError: false)
        case "close":
            var btnRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(win, kAXCloseButtonAttribute as CFString, &btnRef) == .success,
                  let btnRef, CFGetTypeID(btnRef) == AXUIElementGetTypeID(),
                  AXUIElementPerformAction(btnRef as! AXUIElement, kAXPressAction as CFString) == .success else {
                return MacCallResult(text: "창 닫기 버튼을 누르지 못했어요.", isError: true)
            }
            return MacCallResult(text: "ok: closed", isError: false)
        default:
            return MacCallResult(text: "지원하지 않는 action: \(action)", isError: true)
        }
    }

    // MARK: - 9. mac_batch

    private func handleBatch(_ args: [String: Any]) -> MacCallResult {
        guard let steps = args["steps"] as? [[String: Any]] else {
            return MacCallResult(text: "steps 배열이 필요해요.", isError: true)
        }
        let delayMs = intArg(args, "delay_ms") ?? 50
        return MacMCP.executeBatch(
            steps: steps,
            delayMs: delayMs,
            sleep: { ms in Thread.sleep(forTimeInterval: Double(ms) / 1000.0) },
            run: { [weak self] tool, toolArgs in
                self?.call(name: tool, args: toolArgs) ?? MacCallResult(text: "engine unavailable", isError: true)
            }
        )
    }

    // MARK: - 10. mac_click (포그라운드 폴백)

    private func handleClick(_ args: [String: Any]) -> MacCallResult {
        guard AXIsProcessTrusted() else {
            return MacCallResult(text: "손쉬운 사용(Accessibility) 권한이 필요해요.", isError: true)
        }
        var pt: CGPoint?
        var clickRect: AXFrame?
        var targetPid = resolvePid(args)
        var targetWinId = intArg(args, "window_id")
        if let x = doubleArg(args, "x"), let y = doubleArg(args, "y") {
            pt = CGPoint(x: x, y: y)
        } else if let snapId = args["snapshot_id"] as? String, let ref = args["ref"] as? String,
                  let hit = snapshots.lookup(snapshotId: snapId, ref: ref) {
            targetPid = targetPid ?? hit.pid
            targetWinId = targetWinId ?? hit.windowId
            if let f = frameAttr(hit.entry.element) ?? hit.entry.frame {
                pt = CGPoint(x: f.center.x, y: f.center.y)
                clickRect = f
            }
        }
        guard let point = pt else {
            return MacCallResult(text: "클릭할 (x, y) 좌표 또는 유효한 snapshot_id+ref 가 필요해요.", isError: true)
        }

        inputLock.lock(); defer { inputLock.unlock() }
        let bringToFront = args["bring_to_front"] as? Bool ?? true
        if bringToFront, let pid = targetPid {
            if let t = resolveWindow(pid: pid, windowId: targetWinId) {
                _ = AXUIElementPerformAction(t.window, kAXRaiseAction as CFString)
            }
            NSRunningApplication(processIdentifier: pid)?.activate()
            Thread.sleep(forTimeInterval: 0.06)
        }

        let restoreCursor = args["restore_cursor"] as? Bool ?? true
        let prevCursor = restoreCursor ? currentCGMouseLocation() : nil
        let isRight = (args["button"] as? String)?.lowercased() == "right"
        let clicks = max(1, min(3, intArg(args, "clicks") ?? 1))
        let flags = parseModifierFlags(args["modifiers"] as? [String] ?? [])

        let downType: CGEventType = isRight ? .rightMouseDown : .leftMouseDown
        let upType: CGEventType = isRight ? .rightMouseUp : .leftMouseUp
        let dragType: CGEventType = isRight ? .rightMouseDragged : .leftMouseDragged
        let btn: CGMouseButton = isRight ? .right : .left

        if let dragTo = args["drag_to"] as? [Any], dragTo.count == 2,
           let x2 = asDouble(dragTo[0]), let y2 = asDouble(dragTo[1]) {
            let end = CGPoint(x: x2, y: y2)
            showCursor(.drag(to: end), at: point, rect: clickRect, label: L("끌기", "Drag"))
            postMouse(type: downType, point: point, button: btn, clickState: 1, flags: flags)
            Thread.sleep(forTimeInterval: 0.03)
            for i in 1...6 {
                let k = Double(i) / 6.0
                let cur = CGPoint(x: point.x + (end.x - point.x) * k, y: point.y + (end.y - point.y) * k)
                postMouse(type: dragType, point: cur, button: btn, clickState: 1, flags: flags)
                Thread.sleep(forTimeInterval: 0.012)
            }
            postMouse(type: upType, point: end, button: btn, clickState: 1, flags: flags)
            if let prevCursor { CGWarpMouseCursorPosition(prevCursor) }
            return MacCallResult(text: "ok: drag (\(Int(point.x)),\(Int(point.y))) -> (\(Int(end.x)),\(Int(end.y)))", isError: false)
        }

        let clickLabel = clicks >= 2
            ? L("더블클릭", "Double-click")
            : (isRight ? L("우클릭", "Right-click") : L("클릭", "Click"))
        showCursor(.click, at: point, rect: clickRect, label: clickLabel)
        for i in 1...clicks {
            postMouse(type: downType, point: point, button: btn, clickState: Int64(i), flags: flags)
            Thread.sleep(forTimeInterval: 0.015)
            postMouse(type: upType, point: point, button: btn, clickState: Int64(i), flags: flags)
            if i < clicks { Thread.sleep(forTimeInterval: 0.03) }
        }
        if let prevCursor {
            Thread.sleep(forTimeInterval: 0.02)
            CGWarpMouseCursorPosition(prevCursor)
        }
        return MacCallResult(text: "ok: click (\(Int(point.x)),\(Int(point.y))) x\(clicks)", isError: false)
    }

    private func postMouse(type: CGEventType, point: CGPoint, button: CGMouseButton, clickState: Int64, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .privateState)
        src?.userData = SyntheticInput.tag   // 단축키 감시가 사용자 입력으로 치지 않게
        guard let ev = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: point, mouseButton: button) else { return }
        ev.setIntegerValueField(.mouseEventClickState, value: clickState)
        ev.flags = flags
        ev.post(tap: .cghidEventTap)
    }

    // MARK: - 11. mac_type (포그라운드 폴백, 한글·클립보드 보존)

    private func handleType(_ args: [String: Any]) -> MacCallResult {
        guard AXIsProcessTrusted() else {
            return MacCallResult(text: "손쉬운 사용(Accessibility) 권한이 필요해요.", isError: true)
        }
        guard let text = args["text"] as? String else {
            return MacCallResult(text: "text 가 필요해요.", isError: true)
        }
        inputLock.lock(); defer { inputLock.unlock() }
        let typePid = resolvePid(args)
        if let pid = typePid {
            NSRunningApplication(processIdentifier: pid)?.activate()
            Thread.sleep(forTimeInterval: 0.05)
        }
        if let targetPid = typePid ?? NSWorkspace.shared.frontmostApplication?.processIdentifier,
           let f = focusedElementFrame(pid: targetPid), f.width > 0, f.height > 0 {
            showCursor(.type, at: CGPoint(x: f.center.x, y: f.center.y), rect: f, label: L("입력", "Type"))
        }
        let isSimpleASCII = text.count <= 40 && !text.contains("\n") && text.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value < 127 }
        if isSimpleASCII {
            typeUnicodeDirect(text)
        } else {
            pasteWithClipboardRestore(text)
        }
        if args["submit"] as? Bool == true {
            Thread.sleep(forTimeInterval: 0.03)
            postKeyCombo(keyCode: UInt16(kVK_Return), flags: [])
        }
        return MacCallResult(text: "ok: typed \(text.count) chars", isError: false)
    }

    /// 비차단(메인 스레드 async)으로 에이전트 커서와 파동을 띄워 자동화 지연을 0ms로 유지한다.
    private func showCursor(_ action: AgentCursor.Action, at point: CGPoint, rect: AXFrame? = nil, label: String? = nil) {
        DispatchQueue.main.async {
            AgentCursor.shared.show(action, at: point, rect: rect, label: label)
        }
    }

    private func focusedElementFrame(pid: Int32) -> AXFrame? {
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 0.15)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef, CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else { return nil }
        return frameAttr(focusedRef as! AXUIElement)
    }

    private func typeUnicodeDirect(_ text: String) {
        let src = CGEventSource(stateID: .privateState)
        src?.userData = SyntheticInput.tag   // 단축키 감시가 사용자 입력으로 치지 않게
        for ch in text {
            var utf16 = Array(String(ch).utf16)
            if let down = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: true) {
                down.flags = []
                down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
                down.post(tap: .cghidEventTap)
            }
            if let up = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: false) {
                up.flags = []
                up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
                up.post(tap: .cghidEventTap)
            }
            Thread.sleep(forTimeInterval: 0.004)
        }
    }

    /// 한글/이모지/긴 글 안전 입력: 메인 스레드에서 기존 클립보드 백업 → 붙여넣기(⌘V) → 외부 변경 없을 때만 복원
    private func pasteWithClipboardRestore(_ text: String) {
        let (saved, expectedChangeCount): ([[(NSPasteboard.PasteboardType, Data)]], Int) = onMainSync {
            let pb = NSPasteboard.general
            let backup: [[(NSPasteboard.PasteboardType, Data)]] = (pb.pasteboardItems ?? []).map { item in
                item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
            }
            pb.clearContents()
            pb.setString(text, forType: .string)
            return (backup, pb.changeCount)
        }
        Thread.sleep(forTimeInterval: 0.02)
        postKeyCombo(keyCode: UInt16(kVK_ANSI_V), flags: .maskCommand)
        Thread.sleep(forTimeInterval: 0.15)
        onMainSync {
            let pb = NSPasteboard.general
            // 대기 중 사용자가 직접 복사했으면 덮어쓰지 않는다
            guard pb.changeCount == expectedChangeCount else { return }
            pb.clearContents()
            if !saved.isEmpty {
                let restored = saved.map { entries -> NSPasteboardItem in
                    let item = NSPasteboardItem()
                    for (t, d) in entries { item.setData(d, forType: t) }
                    return item
                }
                pb.writeObjects(restored)
            }
        }
    }

    // MARK: - 12. mac_hotkey

    private func handleHotkey(_ args: [String: Any]) -> MacCallResult {
        guard AXIsProcessTrusted() else {
            return MacCallResult(text: "손쉬운 사용(Accessibility) 권한이 필요해요.", isError: true)
        }
        guard let keys = args["keys"] as? [String], !keys.isEmpty else {
            return MacCallResult(text: "keys 배열이 필요해요 (예: ['cmd', 's']).", isError: true)
        }
        inputLock.lock(); defer { inputLock.unlock() }
        if let pid = resolvePid(args) {
            NSRunningApplication(processIdentifier: pid)?.activate()
            Thread.sleep(forTimeInterval: 0.05)
        }
        var mods: CGEventFlags = []
        var mainKey: UInt16?
        for raw in keys {
            let k = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch k {
            case "cmd", "command", "meta", "super": mods.insert(.maskCommand)
            case "shift": mods.insert(.maskShift)
            case "opt", "option", "alt": mods.insert(.maskAlternate)
            case "ctrl", "control": mods.insert(.maskControl)
            default:
                guard let code = Self.keyCodeMap[k] else {
                    return MacCallResult(text: "알 수 없는 키: \(raw)", isError: true)
                }
                mainKey = code
            }
        }
        guard let keyCode = mainKey else {
            return MacCallResult(text: "수정 키 외에 누를 키가 필요해요.", isError: true)
        }
        postKeyCombo(keyCode: keyCode, flags: mods)
        return MacCallResult(text: "ok: hotkey \(keys.joined(separator: "+"))", isError: false)
    }

    private func postKeyCombo(keyCode: UInt16, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .privateState)
        src?.userData = SyntheticInput.tag   // 단축키 감시가 사용자 입력으로 치지 않게
        if let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true) {
            down.flags = flags
            down.post(tap: .cghidEventTap)
        }
        Thread.sleep(forTimeInterval: 0.015)
        if let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) {
            up.flags = flags
            up.post(tap: .cghidEventTap)
        }
    }

    // MARK: - 13. mac_screenshot

    private func handleScreenshot(_ args: [String: Any]) -> MacCallResult {
        guard NativeScreenCapture.hasPermission else {
            return MacCallResult(text: "화면 기록(Screen Recording) 권한이 필요해요. 시스템 설정 › 개인정보 보호 및 보안 › 화면 및 시스템 오디오 녹음에서 Aide 를 켜 주세요. 접근성 정보만으로 충분하다면 mac_read 를 쓰세요.", isError: true)
        }
        let maxDim = intArg(args, "max_dimension") ?? 1280
        let image: CGImage?
        if args["screen"] as? Bool == true {
            image = NativeScreenCapture.captureDisplay(maxDimension: maxDim)
        } else if let wid = intArg(args, "window_id") {
            image = NativeScreenCapture.captureWindow(windowId: wid, maxDimension: maxDim)
        } else if let pid = resolvePid(args), let t = resolveWindow(pid: pid, windowId: nil), let wid = t.windowId {
            image = NativeScreenCapture.captureWindow(windowId: wid, maxDimension: maxDim)
        } else {
            image = NativeScreenCapture.captureDisplay(maxDimension: maxDim)
        }
        guard let image, let saved = NativeScreenCapture.saveJPEG(image) else {
            return MacCallResult(text: "화면 촬영에 실패했어요.", isError: true)
        }
        return MacCallResult(text: "saved: \(saved.url.path) (\(image.width)x\(image.height))",
                             isError: false,
                             imageBase64: saved.data.base64EncodedString(),
                             imageMimeType: "image/jpeg")
    }

    // MARK: - 14. mac_clipboard

    private func handleClipboard(_ args: [String: Any]) -> MacCallResult {
        let action = (args["action"] as? String)?.lowercased() ?? "read"
        inputLock.lock(); defer { inputLock.unlock() }
        switch action {
        case "read":
            let s: String = onMainSync { NSPasteboard.general.string(forType: .string) ?? "" }
            return MacCallResult(text: s.isEmpty ? "(클립보드 비어 있음)" : s, isError: false)
        case "write":
            let text = args["text"] as? String ?? ""
            onMainSync {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(text, forType: .string)
            }
            return MacCallResult(text: "ok: copied \(text.count) chars", isError: false)
        default:
            return MacCallResult(text: "action 은 read 또는 write 여야 해요.", isError: true)
        }
    }

    // MARK: - 고속 배치 AX 트리 순회

    private func readRawTree(window: AXUIElement, maxDepth: Int, deadline: TimeInterval, maxVisited: Int) -> (AXRawNode, [AXUIElement], Bool) {
        var elements: [AXUIElement] = []
        elements.reserveCapacity(256)
        var rawTruncated = false

        func walk(_ el: AXUIElement, depth: Int) -> AXRawNode {
            let idx = elements.count
            elements.append(el)
            AXUIElementSetMessagingTimeout(el, 0.15)

            let wantChildren = depth < maxDepth && elements.count < maxVisited && ProcessInfo.processInfo.systemUptime < deadline
            let attrs = wantChildren ? Self.batchAttributes : Self.batchAttributesNoChildren
            var valuesRef: CFArray?
            let err = AXUIElementCopyMultipleAttributeValues(el, attrs, [], &valuesRef)
            let vals = (err == .success ? (valuesRef as? [AnyObject]) : nil) ?? []

            func raw(_ i: Int) -> AnyObject? {
                guard i < vals.count else { return nil }
                let item = vals[i]
                if CFGetTypeID(item) == AXValueGetTypeID(),
                   AXValueGetType(item as! AXValue) == .axError { return nil }
                return item
            }

            let role = (raw(0) as? String) ?? "AXUnknown"
            let subrole = raw(1) as? String
            let title = raw(2) as? String
            let desc = raw(3) as? String
            let value = stringifyAXValue(raw(4))
            let enabled = (raw(5) as? Bool) ?? true
            let focused = (raw(6) as? Bool) ?? false

            var frame: AXFrame?
            if let posObj = raw(7), let sizeObj = raw(8),
               CFGetTypeID(posObj) == AXValueGetTypeID(), CFGetTypeID(sizeObj) == AXValueGetTypeID() {
                var p = CGPoint.zero, s = CGSize.zero
                if AXValueGetValue(posObj as! AXValue, .cgPoint, &p),
                   AXValueGetValue(sizeObj as! AXValue, .cgSize, &s),
                   p.x.isFinite, p.y.isFinite, s.width.isFinite, s.height.isFinite,
                   s.width > 0 || s.height > 0 {
                    frame = AXFrame(x: p.x, y: p.y, width: s.width, height: s.height)
                }
            }

            var actions: [String] = []
            if !Self.skipActionRoles.contains(role) && ProcessInfo.processInfo.systemUptime < deadline {
                var actRef: CFArray?
                if AXUIElementCopyActionNames(el, &actRef) == .success, let arr = actRef as? [String] {
                    actions = arr
                }
            }

            var children: [AXRawNode] = []
            if wantChildren, let rawKids = raw(9) as? [AnyObject] {
                children.reserveCapacity(min(rawKids.count, 32))
                for k in rawKids {
                    if elements.count >= maxVisited || ProcessInfo.processInfo.systemUptime >= deadline {
                        rawTruncated = true
                        break
                    }
                    guard CFGetTypeID(k) == AXUIElementGetTypeID() else { continue }
                    children.append(walk(k as! AXUIElement, depth: depth + 1))
                }
            } else if !wantChildren && depth < maxDepth {
                rawTruncated = true
            }

            return AXRawNode(role: role, subrole: subrole, title: title, description: desc, value: value,
                             enabled: enabled, focused: focused, actions: actions, frame: frame,
                             children: children, opaqueIndex: idx)
        }

        let root = walk(window, depth: 0)
        return (root, elements, rawTruncated)
    }

    private func buildStoredMap(entries: [AXFormattedEntry], elements: [AXUIElement]) -> [String: StoredRef] {
        var map: [String: StoredRef] = [:]
        map.reserveCapacity(entries.count)
        for e in entries where e.opaqueIndex < elements.count {
            map[e.ref] = StoredRef(element: elements[e.opaqueIndex], frame: e.frame,
                                   role: e.roleShort, label: e.label)
        }
        return map
    }

    private func postActionSummary(pid: Int32, windowId: Int?) -> String {
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 0.12)
        var parts: [String] = []
        if let win = resolveWindow(pid: pid, windowId: windowId)?.window {
            AXUIElementSetMessagingTimeout(win, 0.12)
            if let title = stringAttr(win, kAXTitleAttribute), !title.isEmpty {
                parts.append("win=\"\(title)\"")
            }
        }
        var fRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appEl, kAXFocusedUIElementAttribute as CFString, &fRef) == .success,
           let fRef, CFGetTypeID(fRef) == AXUIElementGetTypeID() {
            let fEl = fRef as! AXUIElement
            AXUIElementSetMessagingTimeout(fEl, 0.12)
            let role = AXTreeFormatter.shortRole(stringAttr(fEl, kAXRoleAttribute) ?? "")
            let label = stringAttr(fEl, kAXTitleAttribute) ?? stringAttr(fEl, kAXDescriptionAttribute) ?? ""
            if !label.isEmpty { parts.append("focus=\(role) \"\(label)\"") }
        }
        return parts.isEmpty ? "" : " | " + parts.joined(separator: ", ")
    }

    // MARK: - 창·앱·AX 헬퍼

    private func resolveWindow(pid: Int32, windowId: Int?) -> (window: AXUIElement, windowId: Int?)? {
        let appEl = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appEl, 0.2)
        let wins = axWindows(of: appEl)
        for w in wins { AXUIElementSetMessagingTimeout(w, 0.15) }

        if let wantId = windowId {
            // 1) _AXUIElementGetWindow 정확 1:1 매핑
            for w in wins {
                var wid: CGWindowID = 0
                if _AXUIElementGetWindow(w, &wid) == .success, Int(wid) == wantId {
                    return (w, wantId)
                }
            }
            // 2) SPI 실패 시 CGWindowList 프레임 근사 매칭 폴백
            if let cgFrame = cgWindowFrame(windowId: wantId) {
                if let match = wins.first(where: {
                    guard let f = frameAttr($0) else { return false }
                    return abs(f.x - cgFrame.minX) < 6 && abs(f.y - cgFrame.minY) < 6
                        && abs(f.width - cgFrame.width) < 6 && abs(f.height - cgFrame.height) < 6
                }) {
                    return (match, wantId)
                }
            }
            // 명시적 window_id 를 찾지 못하면 절대 다른 창으로 폴백하지 않는다
            return nil
        }

        // windowId 미지정 시 포커스 창 → 메인 창 → 첫 창
        for attr in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var wRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, attr as CFString, &wRef) == .success,
               let wRef, CFGetTypeID(wRef) == AXUIElementGetTypeID() {
                let w = wRef as! AXUIElement
                AXUIElementSetMessagingTimeout(w, 0.15)
                var wid: CGWindowID = 0
                let resolvedId = (_AXUIElementGetWindow(w, &wid) == .success && wid != 0) ? Int(wid) : nil
                return (w, resolvedId)
            }
        }
        if let first = wins.first {
            var wid: CGWindowID = 0
            let resolvedId = (_AXUIElementGetWindow(first, &wid) == .success && wid != 0) ? Int(wid) : nil
            return (first, resolvedId)
        }
        return nil
    }

    private func axWindows(of appEl: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &ref) == .success,
              let arr = ref as? [AnyObject] else { return [] }
        return arr.compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }

    private func childElements(of el: AXUIElement) -> [AXUIElement] {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &ref) == .success,
              let arr = ref as? [AnyObject] else { return [] }
        return arr.compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }

    private func stringAttr(_ el: AXUIElement, _ attr: String) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success, let ref else { return nil }
        return stringifyAXValue(ref)
    }

    private func boolAttr(_ el: AXUIElement, _ attr: String) -> Bool? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &ref) == .success, let ref else { return nil }
        return ref as? Bool
    }

    private func frameAttr(_ el: AXUIElement) -> AXFrame? {
        var pRef: CFTypeRef?, sRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &pRef) == .success,
              AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &sRef) == .success,
              let pRef, let sRef,
              CFGetTypeID(pRef) == AXValueGetTypeID(), CFGetTypeID(sRef) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(pRef as! AXValue, .cgPoint, &p),
              AXValueGetValue(sRef as! AXValue, .cgSize, &s) else { return nil }
        return AXFrame(x: p.x, y: p.y, width: s.width, height: s.height)
    }

    private func stringifyAXValue(_ raw: AnyObject?) -> String? {
        guard let raw else { return nil }
        if let s = raw as? String { return s }
        if let n = raw as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "true" : "false" }
            return n.stringValue
        }
        return nil
    }

    private func cgWindowFrame(windowId: Int) -> CGRect? {
        let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(windowId)) as? [[String: Any]] ?? []
        guard let b = list.first?[kCGWindowBounds as String] as? [String: Any] else { return nil }
        return CGRect(dictionaryRepresentation: b as CFDictionary)
    }

    private func resolvePid(_ args: [String: Any]) -> Int32? {
        if let p = intArg(args, "pid"), p > 0 { return Int32(p) }
        if let name = args["app"] as? String, !name.isEmpty, let app = findRunningApp(name) {
            return app.processIdentifier
        }
        return nil
    }

    private func findRunningApp(_ query: String) -> NSRunningApplication? {
        // 보통 앱을 먼저 본다 (도우미 프로세스가 부분 일치로 걸리지 않게)
        let all = NSWorkspace.shared.runningApplications
        let apps = all.filter { $0.activationPolicy == .regular } + all.filter { $0.activationPolicy != .regular }
        return AppMatch.find(query, in: apps.map {
            AppMatch.App(name: $0.localizedName, bundleId: $0.bundleIdentifier, file: $0.bundleURL?.deletingPathExtension().lastPathComponent,
                         regular: $0.activationPolicy != .prohibited)
        }).map { apps[$0] }
    }

    private func frontmostNonAidePid() -> Int32? {
        let myPid = ProcessInfo.processInfo.processIdentifier
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != myPid {
            return front.processIdentifier
        }
        return nil
    }

    /// AppKit 없이 스레드 안전하게 현재 마우스 CG 좌표 반환
    private func currentCGMouseLocation() -> CGPoint? {
        CGEvent(source: nil)?.location
    }

    private func onMainSync<T>(_ body: () -> T) -> T {
        if Thread.isMainThread { return body() }
        return DispatchQueue.main.sync(execute: body)
    }

    private func parseModifierFlags(_ list: [String]) -> CGEventFlags {
        var f: CGEventFlags = []
        for s in list {
            switch s.lowercased() {
            case "cmd", "command": f.insert(.maskCommand)
            case "shift": f.insert(.maskShift)
            case "opt", "option", "alt": f.insert(.maskAlternate)
            case "ctrl", "control": f.insert(.maskControl)
            default: break
            }
        }
        return f
    }

    private func intArg(_ args: [String: Any], _ key: String) -> Int? {
        if let i = args[key] as? Int { return i }
        if let d = args[key] as? Double { return Int(d) }
        if let s = args[key] as? String { return Int(s) }
        return nil
    }

    private func doubleArg(_ args: [String: Any], _ key: String) -> Double? {
        asDouble(args[key])
    }

    private func asDouble(_ v: Any?) -> Double? {
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let s = v as? String { return Double(s) }
        return nil
    }

    private static let keyCodeMap: [String: UInt16] = [
        "a": UInt16(kVK_ANSI_A), "b": UInt16(kVK_ANSI_B), "c": UInt16(kVK_ANSI_C), "d": UInt16(kVK_ANSI_D),
        "e": UInt16(kVK_ANSI_E), "f": UInt16(kVK_ANSI_F), "g": UInt16(kVK_ANSI_G), "h": UInt16(kVK_ANSI_H),
        "i": UInt16(kVK_ANSI_I), "j": UInt16(kVK_ANSI_J), "k": UInt16(kVK_ANSI_K), "l": UInt16(kVK_ANSI_L),
        "m": UInt16(kVK_ANSI_M), "n": UInt16(kVK_ANSI_N), "o": UInt16(kVK_ANSI_O), "p": UInt16(kVK_ANSI_P),
        "q": UInt16(kVK_ANSI_Q), "r": UInt16(kVK_ANSI_R), "s": UInt16(kVK_ANSI_S), "t": UInt16(kVK_ANSI_T),
        "u": UInt16(kVK_ANSI_U), "v": UInt16(kVK_ANSI_V), "w": UInt16(kVK_ANSI_W), "x": UInt16(kVK_ANSI_X),
        "y": UInt16(kVK_ANSI_Y), "z": UInt16(kVK_ANSI_Z),
        "0": UInt16(kVK_ANSI_0), "1": UInt16(kVK_ANSI_1), "2": UInt16(kVK_ANSI_2), "3": UInt16(kVK_ANSI_3),
        "4": UInt16(kVK_ANSI_4), "5": UInt16(kVK_ANSI_5), "6": UInt16(kVK_ANSI_6), "7": UInt16(kVK_ANSI_7),
        "8": UInt16(kVK_ANSI_8), "9": UInt16(kVK_ANSI_9),
        "return": UInt16(kVK_Return), "enter": UInt16(kVK_Return), "tab": UInt16(kVK_Tab),
        "space": UInt16(kVK_Space), "delete": UInt16(kVK_Delete), "backspace": UInt16(kVK_Delete),
        "forwarddelete": UInt16(kVK_ForwardDelete), "esc": UInt16(kVK_Escape), "escape": UInt16(kVK_Escape),
        "up": UInt16(kVK_UpArrow), "down": UInt16(kVK_DownArrow), "left": UInt16(kVK_LeftArrow), "right": UInt16(kVK_RightArrow),
        "home": UInt16(kVK_Home), "end": UInt16(kVK_End), "pageup": UInt16(kVK_PageUp), "pagedown": UInt16(kVK_PageDown),
        "-": UInt16(kVK_ANSI_Minus), "=": UInt16(kVK_ANSI_Equal), "[": UInt16(kVK_ANSI_LeftBracket),
        "]": UInt16(kVK_ANSI_RightBracket), ";": UInt16(kVK_ANSI_Semicolon), "'": UInt16(kVK_ANSI_Quote),
        ",": UInt16(kVK_ANSI_Comma), ".": UInt16(kVK_ANSI_Period), "/": UInt16(kVK_ANSI_Slash),
        "\\": UInt16(kVK_ANSI_Backslash), "`": UInt16(kVK_ANSI_Grave),
        "f1": UInt16(kVK_F1), "f2": UInt16(kVK_F2), "f3": UInt16(kVK_F3), "f4": UInt16(kVK_F4),
        "f5": UInt16(kVK_F5), "f6": UInt16(kVK_F6), "f7": UInt16(kVK_F7), "f8": UInt16(kVK_F8),
        "f9": UInt16(kVK_F9), "f10": UInt16(kVK_F10), "f11": UInt16(kVK_F11), "f12": UInt16(kVK_F12),
    ]
}
