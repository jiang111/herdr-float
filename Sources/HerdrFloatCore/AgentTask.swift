import Foundation

public enum TaskKind: Int, Comparable {
    case blocked = 0   // 等你处理
    case working = 1   // 正在干活
    case finished = 2  // 刚完成，你还没看

    public static func < (a: TaskKind, b: TaskKind) -> Bool { a.rawValue < b.rawValue }
}

/// 悬浮窗里的一行。
public struct AgentTask: Equatable, Identifiable {
    public let id: String
    public let kind: TaskKind
    public let appName: String
    public let iconKey: String
    public let place: String
    public let detail: String
    public let since: Date?
}

/// 终端 → 要显示的任务，已排好序。
/// 「刚完成」和 Herdr 自己的 done 同一口径：离开 working 后 turn 会加 1，你在 Herdr 里看过会把 herdr.seen 追上 turn。
/// `since` 是调用方自己记下的「进入当前状态的时刻」（CoreFeed.stateSince），优先于 status_ms：
/// status_ms 会随进度文字刷新，拿它算用时会每一步都从头算。
public func classify(_ terminals: [Terminal], since: [String: Date] = [:]) -> [AgentTask] {
    let tasks = terminals.compactMap { task(for: $0, since: since[$0.address]) }
    return tasks.sorted { a, b in
        if a.kind != b.kind { return a.kind < b.kind }
        switch (a.since, b.since) {
        case let (x?, y?) where x != y:
            return a.kind == .finished ? x > y : x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return a.id < b.id
        }
    }
}

private func task(for t: Terminal, since tracked: Date?) -> AgentTask? {
    guard t.state == "live", t.labels["herdr.space"] != nil, let status = t.status else { return nil }
    let msg = status.msg?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let kind: TaskKind
    let detail: String
    switch status.state {
    case "blocked":
        kind = .blocked
        let reason = blockedReason(status.kind)
        detail = msg.isEmpty ? reason : "\(reason)：\(msg)"
    case "working":
        kind = .working
        detail = msg.isEmpty ? "正在干活" : msg
    default:
        let seen = t.labels["herdr.seen"].flatMap { Int($0) } ?? 0
        guard t.turn > seen else { return nil }
        kind = .finished
        detail = msg.isEmpty ? "已完成" : msg
    }
    let place = [t.labels["where"], t.title, t.address]
        .compactMap { $0 }
        .first { !$0.isEmpty } ?? t.address
    return AgentTask(
        id: t.address,
        kind: kind,
        appName: AppCatalog.displayName(status.app),
        iconKey: AppCatalog.iconKey(status.app),
        place: place,
        detail: detail,
        since: tracked ?? t.statusDate
    )
}

private func blockedReason(_ kind: String?) -> String {
    switch kind {
    case "permission": return "要批准权限"
    case "question": return "在问你问题"
    case "auth": return "要登录"
    default: return "在等你处理"
    }
}
