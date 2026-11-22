/// 「显示哪些任务」设置：悬浮窗和菜单栏数字都按它过滤。
public struct TaskFilter: Equatable {
    public var blocked: Bool
    public var working: Bool
    public var finished: Bool

    public init(blocked: Bool = true, working: Bool = true, finished: Bool = true) {
        self.blocked = blocked
        self.working = working
        self.finished = finished
    }

    public func apply(_ tasks: [AgentTask]) -> [AgentTask] {
        tasks.filter { task in
            switch task.kind {
            case .blocked: return blocked
            case .working: return working
            case .finished: return finished
            }
        }
    }
}

public struct TaskCounts: Equatable {
    public let blocked: Int
    public let working: Int
    public let finished: Int

    public init(blocked: Int, working: Int, finished: Int) {
        self.blocked = blocked
        self.working = working
        self.finished = finished
    }
}

public func countTasks(_ tasks: [AgentTask]) -> TaskCounts {
    TaskCounts(
        blocked: tasks.filter { $0.kind == .blocked }.count,
        working: tasks.filter { $0.kind == .working }.count,
        finished: tasks.filter { $0.kind == .finished }.count
    )
}

/// 菜单栏图标旁的文字：进行中的数量，加上等你处理的「!N」（橙色）。为 0 的部分是空串。
public func menuBarText(_ counts: TaskCounts) -> (working: String, blocked: String) {
    (counts.working > 0 ? "\(counts.working)" : "", counts.blocked > 0 ? "!\(counts.blocked)" : "")
}
