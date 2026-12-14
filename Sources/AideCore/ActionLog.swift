import Foundation

/// Aide(AI)가 한 턴에서 실제로 한 일 — 메뉴 "최근 한 일"에 보이고, 되돌리기를 부탁할 때 AI 에 넘긴다
public struct ActionRecord: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var date: Date
    public var request: String
    public var actions: [String]
    public var answer: String
    public init(id: UUID = UUID(), date: Date = Date(), request: String, actions: [String], answer: String) {
        self.id = id; self.date = date; self.request = request; self.actions = actions; self.answer = answer
    }
}

public enum ActionLog {
    public static var defaultURL: URL { AideFiles.url("actions") }
    public static let keep = 40

    public static func load(_ url: URL = defaultURL) -> [ActionRecord] { AideFiles.load([ActionRecord].self, from: url) ?? [] }

    public static func append(_ r: ActionRecord, to url: URL = defaultURL) {
        var list = load(url)
        list.insert(r, at: 0)
        try? AideFiles.save(Array(list.prefix(keep)), to: url)
    }

    /// 무언가를 바꾸는 도구인지 (보기·읽기·검색은 기록하지 않는다)
    public static func isAction(_ name: String) -> Bool {
        let short = shortName(name)
        if ["Bash", "Write", "Edit", "MultiEdit", "NotebookEdit", "shell", "apply_patch"].contains(short) { return true }
        if name.hasPrefix("AGY.") {
            return ["run_command", "write_to_file", "replace_file_content", "multi_replace_file_content", "send_command_input"].contains(String(name.dropFirst(4)))
        }
        if short.hasPrefix("aide_") { return false }   // 루틴·예약 저장은 따로 보여 준다
        if let f = short.first, f.isUppercase { return false }   // 그 밖의 Claude 내장 도구 (Read, WebSearch…)
        if ["end_session", "start_session", "move_cursor", "set_agent_cursor_enabled", "set_agent_cursor_motion", "set_agent_cursor_style",
            "chrome_scroll", "win_scroll", "win_clipboard", "scroll", "zoom", "launch_app", "bring_to_front"].contains(short) { return false }
        return ToolKind.classify(short) == .act
    }

    static func shortName(_ name: String) -> String {
        if name.hasPrefix("mcp__"), let r = name.range(of: "__", options: .backwards) { return String(name[r.upperBound...]) }
        if name.hasPrefix("AGY.") { return String(name.dropFirst(4)) }
        return name
    }

    // 무엇을 했는지 보여 줄 때 쓸 입력값 (앞의 것부터)
    static let detailKeys = ["command", "file_path", "path", "url", "text", "value", "keys", "key", "query", "element_description",
                             "description", "label", "title", "name", "CommandLine", "TargetFile", "AbsolutePath", "Url", "Text", "ref"]

    /// 도구 입력에서 짧은 설명 한 줄
    public static func summarize(_ input: Any?) -> String? {
        if let s = input as? String {
            if let d = s.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) { return summarize(o) }
            return clip(s)
        }
        guard let o = input as? [String: Any] else { return nil }
        for k in detailKeys {
            if let v = o[k] as? String, !v.isEmpty { return clip(v) }
            if let v = o[k] as? [String], !v.isEmpty { return clip(v.joined(separator: " ")) }
            if let v = o[k] as? Int { return "#\(v)" }
        }
        if let inner = o["arguments"] ?? o["Arguments"] ?? o["input"] { return summarize(inner) }
        return nil
    }

    static func clip(_ s: String, _ n: Int = 90) -> String {
        let one = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return one.count > n ? String(one.prefix(n)) + "…" : one
    }

    public static func describe(_ name: String, detail: String?) -> String {
        let n = shortName(name)
        guard let d = detail, !d.isEmpty else { return n }
        return "\(n) — \(d)"
    }

    /// 메뉴 "되돌리기" → AI 에 보낼 부탁
    public static func undoPrompt(_ r: ActionRecord) -> String {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        let list = r.actions.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        return L("""
        [되돌리기 부탁] Aide 가 \(f.string(from: r.date))에 "\(r.request)" 요청을 하면서 아래 일을 했다:
        \(list)
        이 일을 할 수 있는 만큼 원래대로 되돌려라(문서는 ⌘Z·이전 내용 복원, 옮긴 파일은 제자리로, 만든 파일은 휴지통으로). 보낸 메일·결제처럼 되돌릴 수 없는 것은 되돌릴 수 없다고 말하라. 무엇을 되돌렸는지 짧게 말하라.
        """, """
        [Undo request] At \(f.string(from: r.date)) Aide did the following for the request "\(r.request)":
        \(list)
        Undo as much of it as you can (⌘Z or restore earlier content in documents, move files back, put created files in the Trash). Say plainly what can't be undone, like a sent email or a payment. Briefly say what you undid.
        """)
    }
}
