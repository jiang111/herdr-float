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
