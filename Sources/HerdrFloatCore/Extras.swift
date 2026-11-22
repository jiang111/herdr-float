import CoreGraphics
import Foundation

// MARK: - 吸附四角

/// 拖完松手时，窗口离某个角的两条边都在 threshold 以内（含稍微拖出屏外），就吸到这个角，留 margin。
/// 只靠近一条边或在中间时返回 nil。
public func snapOrigin(frame: CGRect, visible: CGRect, threshold: CGFloat = 48, margin: CGFloat = 12) -> CGPoint? {
    let nearLeft = frame.minX - visible.minX <= threshold
    let nearRight = visible.maxX - frame.maxX <= threshold
    let nearBottom = frame.minY - visible.minY <= threshold
    let nearTop = visible.maxY - frame.maxY <= threshold
    guard (nearLeft || nearRight) && (nearTop || nearBottom) else { return nil }
    let x = nearLeft ? visible.minX + margin : visible.maxX - margin - frame.width
    let y = nearBottom ? visible.minY + margin : visible.maxY - margin - frame.height
    return CGPoint(x: x, y: y)
}

// MARK: - 等你处理超时提醒

/// 一次「卡住」的标识：同一终端再次卡住时 since 不同，算新的一次
public func reminderKey(_ task: AgentTask) -> String {
    "\(task.id)@\(task.since?.timeIntervalSince1970 ?? 0)"
}

/// 等你处理超过 after 秒、这次卡住还没提醒过的任务
public func dueReminders(_ tasks: [AgentTask], now: Date, after: TimeInterval, reminded: Set<String>) -> [AgentTask] {
    tasks.filter { task in
        guard task.kind == .blocked, let since = task.since else { return false }
        return now.timeIntervalSince(since) >= after && !reminded.contains(reminderKey(task))
    }
}

// MARK: - 图标

/// 单色图标（用 currentColor 着色）要当模板图渲染，否则在深色背景上是黑的
public func svgUsesCurrentColor(_ svg: String) -> Bool {
    svg.contains("currentColor")
}

// MARK: - 透明度

/// 鼠标不在悬浮窗上时的透明度（0~1），按有没有进行中的任务分两档，各自直接生效
public struct OpacityLevels: Equatable {
    /// 有进行中的任务
    public var working: Double
    /// 没有进行中的任务（空闲胶囊或只剩刚完成的）
    public var idle: Double

    public init(working: Double, idle: Double) {
        self.working = working
        self.idle = idle
    }
}

/// 悬浮窗整体透明度：鼠标在上面或有等你处理的任务时不透明；否则直接取「工作中」或「空闲」。最低 15%。
public func panelOpacity(hovering: Bool, hasBlocked: Bool, hasActive: Bool, levels: OpacityLevels) -> Double {
    if hovering || hasBlocked { return 1 }
    return max(0.15, hasActive ? levels.working : levels.idle)
}
