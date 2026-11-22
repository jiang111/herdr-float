/// status.app → Herdr 的图标名和给人看的名字。
public enum AppCatalog {
    private static let table: [String: (icon: String, name: String)] = [
        "claude-code": ("claude", "Claude Code"),
        "claude": ("claude", "Claude Code"),
        "codex": ("codex", "Codex"),
        "opencode": ("opencode", "OpenCode"),
        "antigravity": ("antigravity", "Antigravity"),
        "agy": ("antigravity", "Antigravity"),
        "gemini": ("gemini", "Gemini"),
        "cursor": ("cursor", "Cursor"),
        "copilot": ("copilot", "Copilot"),
        "amp": ("amp", "Amp"),
        "pi": ("pi", "Pi"),
    ]

    /// 对应 `~/.config/herdr-app/icons/<iconKey>.svg`
    public static func iconKey(_ app: String?) -> String {
        guard let app else { return "agent" }
        return table[app]?.icon ?? app
    }

    public static func displayName(_ app: String?) -> String {
        guard let app else { return "Agent" }
        return table[app]?.name ?? app
    }
}
