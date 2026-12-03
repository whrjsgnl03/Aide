public enum ToolKind: Equatable {
    case look, act

    public static func classify(_ toolName: String) -> ToolKind {
        var name = toolName
        if name.hasPrefix("mcp__"), let r = name.range(of: "__", options: .backwards) {
            name = String(name[r.upperBound...])
        }
        if name.hasPrefix("get_") || name.hasPrefix("list_") { return .look }
        if ["zoom", "parse_visual_regions", "check_permissions", "screenshot"].contains(name) { return .look }
        return .act
    }
}
