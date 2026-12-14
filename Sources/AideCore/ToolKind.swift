public enum ToolKind: Equatable {
    case look, act

    public static func classify(_ toolName: String) -> ToolKind {
        // Claude 내장 도구(ToolSearch, Skill 등)는 대문자로 시작하고 화면을 건드리지 않는다
        if let f = toolName.first, f.isUppercase { return .look }
        var name = toolName
        if name.hasPrefix("mcp__"), let r = name.range(of: "__", options: .backwards) {
            name = String(name[r.upperBound...])
        }
        if name.hasPrefix("get_") || name.hasPrefix("list_") { return .look }
        if ["zoom", "parse_visual_regions", "check_permissions", "screenshot",
            "chrome_read", "chrome_tabs",
            "mac_apps", "mac_windows", "mac_read", "mac_screenshot",
            "win_apps", "win_windows", "win_read", "win_screenshot"].contains(name) { return .look }
        return .act
    }
}
