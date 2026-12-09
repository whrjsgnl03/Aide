import Foundation

/// 화면 좌표 상자 (주 화면 왼쪽 위 원점, 포인트)
public struct AXFrame: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }

    public var center: (x: Double, y: Double) { (x + width / 2, y + height / 2) }
    public var compactString: String { "(\(Int(x.rounded())),\(Int(y.rounded())) \(Int(width.rounded()))x\(Int(height.rounded())))" }
    public var jsonArray: [Int] { [Int(x.rounded()), Int(y.rounded()), Int(width.rounded()), Int(height.rounded())] }
}

/// 접근성 트리 원본 노드 (macOS AXUIElement 에서 읽어 온 순수 값)
public struct AXRawNode: Sendable {
    public let role: String
    public let subrole: String?
    public let title: String?
    public let description: String?
    public let value: String?
    public let enabled: Bool
    public let focused: Bool
    public let actions: [String]
    public let frame: AXFrame?
    public let children: [AXRawNode]
    /// 실제 AXUIElement 배열에서의 인덱스 (SnapshotStore 매핑용)
    public let opaqueIndex: Int

    public init(role: String, subrole: String? = nil, title: String? = nil, description: String? = nil,
                value: String? = nil, enabled: Bool = true, focused: Bool = false, actions: [String] = [],
                frame: AXFrame? = nil, children: [AXRawNode] = [], opaqueIndex: Int) {
        self.role = role
        self.subrole = subrole
        self.title = title
        self.description = description
        self.value = value
        self.enabled = enabled
        self.focused = focused
        self.actions = actions
        self.frame = frame
        self.children = children
        self.opaqueIndex = opaqueIndex
    }
}

public enum AXReadScope: String, Sendable {
    case interactive
    case full
}

public struct AXReadOptions: Sendable {
    public let scope: AXReadScope
    public let find: String?
    public let maxDepth: Int
    public let maxElements: Int
    public let includeBounds: Bool
    public let maxChars: Int

    public init(scope: AXReadScope = .interactive, find: String? = nil, maxDepth: Int = 8,
                maxElements: Int = 150, includeBounds: Bool = false, maxChars: Int = 6000) {
        self.scope = scope
        let trimmed = find?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.find = (trimmed?.isEmpty ?? true) ? nil : trimmed
        self.maxDepth = max(1, maxDepth)
        self.maxElements = max(1, maxElements)
        self.includeBounds = includeBounds
        self.maxChars = max(256, maxChars)
    }
}

public struct AXFormattedEntry: Equatable, Sendable {
    public let ref: String
    public let opaqueIndex: Int
    public let roleShort: String
    public let label: String
    public let frame: AXFrame?

    public init(ref: String, opaqueIndex: Int, roleShort: String, label: String, frame: AXFrame?) {
        self.ref = ref
        self.opaqueIndex = opaqueIndex
        self.roleShort = roleShort
        self.label = label
        self.frame = frame
    }
}

public struct AXFormatOutput: Equatable, Sendable {
    public let text: String
    public let entries: [AXFormattedEntry]
    public let truncated: Bool
    public let interactiveCount: Int

    public init(text: String, entries: [AXFormattedEntry], truncated: Bool, interactiveCount: Int) {
        self.text = text
        self.entries = entries
        self.truncated = truncated
        self.interactiveCount = interactiveCount
    }
}

/// macOS 접근성 트리를 AI가 빠르고 적게 읽을 수 있는 초압축 텍스트로 변환한다.
public enum AXTreeFormatter {
    private static let wrapperRoles: Set<String> = [
        "AXGroup", "AXScrollArea", "AXSplitGroup", "AXLayoutArea", "AXGenericElement", "AXUnknown"
    ]

    private static let interactiveRoles: Set<String> = [
        "AXButton", "AXTextField", "AXTextArea", "AXSearchField", "AXSecureTextField",
        "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXComboBox", "AXMenuButton",
        "AXMenuItem", "AXLink", "AXTab", "AXSlider", "AXIncrementor", "AXDisclosureTriangle",
        "AXToolbarButton", "AXSegmentedControl", "AXCell", "AXRow", "AXOutlineRow", "AXSwitch"
    ]

    private static let interactiveActions: Set<String> = [
        "AXPress", "AXConfirm", "AXPick", "AXShowMenu", "AXIncrement", "AXDecrement"
    ]

    public static func shortRole(_ role: String) -> String {
        switch role {
        case "AXButton", "AXToolbarButton": return "btn"
        case "AXTextField", "AXSearchField", "AXSecureTextField": return "tf"
        case "AXTextArea": return "ta"
        case "AXStaticText": return "txt"
        case "AXLink": return "link"
        case "AXCheckBox", "AXSwitch": return "chk"
        case "AXRadioButton": return "rad"
        case "AXPopUpButton", "AXMenuButton": return "pop"
        case "AXComboBox": return "combo"
        case "AXMenuItem": return "mi"
        case "AXTab": return "tab"
        case "AXRow", "AXOutlineRow": return "row"
        case "AXCell": return "cell"
        case "AXImage": return "img"
        case "AXWindow": return "win"
        case "AXSheet": return "sheet"
        case "AXToolbar": return "bar"
        case "AXList", "AXOutline", "AXTable": return "list"
        case "AXWebArea": return "web"
        case "AXSlider": return "slider"
        default:
            let stripped = role.hasPrefix("AX") ? String(role.dropFirst(2)) : role
            return stripped.isEmpty ? "el" : stripped.lowercased()
        }
    }

    public static func isInteractive(_ node: AXRawNode) -> Bool {
        if node.focused { return true }
        if interactiveRoles.contains(node.role) { return true }
        return node.actions.contains { interactiveActions.contains($0) }
    }

    public static func format(root: AXRawNode, snapshotId: String, appName: String, windowTitle: String?,
                              pid: Int32, windowId: Int?, options: AXReadOptions,
                              rawTruncated: Bool = false) -> AXFormatOutput {
        let titlePart = (windowTitle?.isEmpty == false) ? " \"\(escape(windowTitle!, maxLen: 80))\"" : ""
        let winPart = windowId.map { " win=\($0)" } ?? ""
        let header = "[snapshot: \(snapshotId) | \(appName)\(titlePart) | pid=\(pid)\(winPart)]"

        var lines: [String] = [header]
        var charCount = header.count
        var entries: [AXFormattedEntry] = []
        var interactiveCount = 0
        var truncated = rawTruncated
        var limitHit = false
        let needle = options.find?.lowercased()

        func visit(_ node: AXRawNode, depth: Int) {
            if limitHit { return }
            if depth > options.maxDepth { return }

            // 의미 없는 단일 자식 래퍼는 들여쓰기를 늘리지 않고 바로 안쪽으로 내려간다
            if isMeaninglessWrapper(node) {
                for child in node.children {
                    visit(child, depth: depth)
                    if limitHit { return }
                }
                return
            }

            let inter = isInteractive(node)
            let label = primaryLabel(for: node)
            let value = cleanedValue(for: node, maxLen: options.scope == .full ? 260 : 120, label: label)
            let includeSelf = shouldEmit(node: node, interactive: inter, label: label, value: value,
                                         options: options, needle: needle)

            var nextDepth = depth
            if includeSelf {
                let ref = "e\(entries.count + 1)"
                let roleS = shortRole(node.role)
                let line = renderLine(ref: ref, roleShort: roleS, label: label, value: value,
                                      node: node, depth: depth, includeBounds: options.includeBounds)
                if entries.count >= options.maxElements || charCount + line.count + 1 > options.maxChars {
                    truncated = true
                    limitHit = true
                    return
                }
                lines.append(line)
                charCount += line.count + 1
                entries.append(AXFormattedEntry(ref: ref, opaqueIndex: node.opaqueIndex,
                                                roleShort: roleS, label: label, frame: node.frame))
                if inter { interactiveCount += 1 }
                nextDepth = depth + 1
            } else if node.role != "AXWindow" && (!label.isEmpty || !value.isEmpty) {
                nextDepth = depth + 1
            }

            for child in node.children {
                visit(child, depth: nextDepth)
                if limitHit { return }
            }
        }

        // 루트(AXWindow)의 자식부터 0단계 들여쓰기로 시작
        for child in root.children {
            visit(child, depth: 0)
            if limitHit { break }
        }

        if truncated {
            lines.append("…(truncated: \(entries.count) elements shown; use find or narrower scope)")
        } else if entries.isEmpty {
            if let f = options.find {
                lines.append("(no elements matched \"\(escape(f, maxLen: 40))\")")
            } else {
                lines.append("(accessibility tree is empty — this app/view may be canvas or custom-drawn; call mac_screenshot if you need to see it)")
            }
        }

        return AXFormatOutput(text: lines.joined(separator: "\n"), entries: entries,
                              truncated: truncated, interactiveCount: interactiveCount)
    }

    private static func isMeaninglessWrapper(_ node: AXRawNode) -> Bool {
        guard wrapperRoles.contains(node.role) else { return false }
        if node.focused { return false }
        if node.actions.contains(where: { interactiveActions.contains($0) }) { return false }
        let hasText = !(node.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            || !(node.description?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            || !(node.value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return !hasText
    }

    private static func shouldEmit(node: AXRawNode, interactive: Bool, label: String, value: String,
                                   options: AXReadOptions, needle: String?) -> Bool {
        if node.role == "AXWindow" { return false }
        if let needle {
            let roleS = shortRole(node.role)
            let hay = "\(label) \(value) \(roleS) \(node.role)".lowercased()
            return hay.contains(needle)
        }
        if interactive {
            // 빈 이름·값·자식 없는 유령 row/cell 은 건너뛴다
            if label.isEmpty && value.isEmpty && !node.focused && (node.role == "AXRow" || node.role == "AXCell") {
                return false
            }
            return true
        }
        switch options.scope {
        case .full:
            return !label.isEmpty || !value.isEmpty
        case .interactive:
            // 제목/헤딩 같은 짧은 핵심 텍스트만 남기고 장문 본문은 건너뛴다
            if node.role == "AXHeading" { return !label.isEmpty || !value.isEmpty }
            return false
        }
    }

    private static func primaryLabel(for node: AXRawNode) -> String {
        let candidates = [node.title, node.description]
        for c in candidates {
            if let s = c?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                return escape(s, maxLen: 80)
            }
        }
        return ""
    }

    private static func cleanedValue(for node: AXRawNode, maxLen: Int, label: String) -> String {
        guard let raw = node.value?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return "" }
        let escaped = escape(raw, maxLen: maxLen)
        if escaped == label { return "" }
        return escaped
    }

    private static func renderLine(ref: String, roleShort: String, label: String, value: String,
                                   node: AXRawNode, depth: Int, includeBounds: Bool) -> String {
        let indent = String(repeating: "  ", count: min(depth, 5))
        var parts: [String] = ["\(indent)\(ref) \(roleShort)"]
        if !label.isEmpty { parts.append("\"\(label)\"") }
        if !value.isEmpty { parts.append("val=\"\(value)\"") }
        if node.focused { parts.append("*focused") }
        if !node.enabled { parts.append("!disabled") }
        if includeBounds, let f = node.frame { parts.append(f.compactString) }
        return parts.joined(separator: " ")
    }

    private static func escape(_ s: String, maxLen: Int) -> String {
        let oneLine = s.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\"", with: "'")
        if oneLine.count <= maxLen { return oneLine }
        return String(oneLine.prefix(maxLen)) + "…"
    }
}
