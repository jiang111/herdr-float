import Foundation

public enum TaskKind: Int, Comparable, CaseIterable {
    case blocked = 0   // 等你处理
    case working = 1   // 正在运行
    case finished = 2  // 刚完成，你还没看

    public static func < (a: TaskKind, b: TaskKind) -> Bool { a.rawValue < b.rawValue }

    /// 菜单里用的全称
    public var label: String {
        switch self {
        case .blocked: return tr("等你处理")
        case .working: return tr("进行中")
        case .finished: return tr("刚完成")
        }
    }

    /// 顶栏计数、迷你胶囊里用的短称
    public var shortLabel: String {
        self == .blocked ? tr("等你") : label
    }

    /// SF Symbol（悬浮窗里的「进行中」用系统转圈，不用这个）
    public var symbolName: String {
        switch self {
        case .blocked: return "exclamationmark.circle.fill"
        case .working: return "circle.dotted.circle"
        case .finished: return "checkmark.circle.fill"
        }
    }
}

/// 行和菜单里的用时：进行中 / 等你处理是「3分12秒」，刚完成是「3分12秒前」，没有时间是空串
public func elapsedText(_ task: AgentTask, now: Date) -> String {
    guard let since = task.since else { return "" }
    let text = formatElapsed(now.timeIntervalSince(since))
    return task.kind == .finished ? tr("%@前", text) : text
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
/// 用时取 status_ms：herdr-core 只在状态词（working / idle…）变化时更新它，进度文字变化不会刷新。
public func classify(_ terminals: [Terminal]) -> [AgentTask] {
    let tasks = terminals.compactMap(task(for:))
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

private func task(for t: Terminal) -> AgentTask? {
    guard t.state == "live", t.labels["herdr.space"] != nil, let status = t.status else { return nil }
    let msg = status.msg?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let kind: TaskKind
    let detail: String
    switch status.state {
    case "blocked":
        kind = .blocked
        let reason = blockedReason(status.kind)
        detail = msg.isEmpty ? reason : tr("%1$@：%2$@", reason, msg)
    case "working":
        kind = .working
        detail = msg.isEmpty ? tr("正在运行") : msg
    default:
        let seen = t.labels["herdr.seen"].flatMap { Int($0) } ?? 0
        guard t.turn > seen else { return nil }
        kind = .finished
        detail = msg.isEmpty ? tr("已完成") : msg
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
        since: t.statusDate
    )
}

private func blockedReason(_ kind: String?) -> String {
    switch kind {
    case "permission": return tr("要批准权限")
    case "question": return tr("在问你问题")
    case "auth": return tr("要登录")
    default: return tr("在等你处理")
    }
}
