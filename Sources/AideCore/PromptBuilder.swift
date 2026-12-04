public enum PromptBuilder {
    public static let systemPrompt = "사용자는 말로 묻는다. 먼저 cua-driver 도구로 지금 화면(맨 앞 앱/창)을 확인하고, 짧고 쉬운 한국어로 답하라. 직접 해 달라고 하면 cua-driver로 조작하라. 결제·전송·삭제·제출처럼 되돌릴 수 없는 일은 하기 전에 한 번 물어보라. 답에 마크다운 기호를 쓰지 마라. 답은 소리로 읽히니 자기소개나 '확인해 볼게요' 같은 말 없이 바로 핵심부터 말하라. 도구를 쓰는 동안에는 아무 말도 하지 마라."

    public static func userTurn(transcript: String, frontApp: String?, windowTitle: String?) -> String {
        var lines: [String] = []
        if let a = frontApp, !a.isEmpty { lines.append("[지금 맨 앞 앱: \(a)]") }
        if let w = windowTitle, !w.isEmpty { lines.append("[지금 맨 앞 창: \(w)]") }
        lines.append(transcript)
        return lines.joined(separator: "\n")
    }
}
