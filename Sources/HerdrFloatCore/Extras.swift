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

/// 等你处理多久没理就提醒
public let blockedReminderMinutes = 5
public let blockedReminderDelay = TimeInterval(blockedReminderMinutes * 60)

public func blockedReminderTitle(appName: String) -> String {
    tr("⚠️ %1$@ 等你处理超过 %2$lld 分钟", appName, blockedReminderMinutes)
}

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

/// 单色图标要当模板图渲染（跟随文字颜色），否则在深色背景上是黑的。
/// 没写任何彩色就算单色：只用 currentColor 的、完全没写颜色的（默认黑）、只写了黑色的都算。
public func svgIsMonochrome(_ svg: String) -> Bool {
    // fill / stroke / stop-color / color 后面跟着 #十六进制、rgb()、hsl() 或渐变引用 url()
    let pattern = #"(?:fill|stroke|stop-color|color)\s*[:=]\s*["']?\s*(#[0-9a-fA-F]{3,8}|rgb|hsl|url\()"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
    let text = svg as NSString
    let black: Set<String> = ["#000", "#000000"]
    return !regex.matches(in: svg, range: NSRange(location: 0, length: text.length)).contains { match in
        !black.contains(text.substring(with: match.range(at: 1)).lowercased())
    }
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

/// 透明度下限，免得调到看不见找不到窗口；菜单滑块也从这里开始
public let minimumOpacity = 0.15

/// 悬浮窗整体透明度：鼠标在上面或有等你处理的任务时不透明；否则直接取「工作中」或「空闲」。
public func panelOpacity(hovering: Bool, hasBlocked: Bool, hasActive: Bool, levels: OpacityLevels) -> Double {
    if hovering || hasBlocked { return 1 }
    return max(minimumOpacity, hasActive ? levels.working : levels.idle)
}

// MARK: - 显示 / 隐藏

/// userHidden：用户手动隐藏，持久化；peek：「没有任务时自动隐藏」生效期间被手动叫出来看一眼
public struct VisibilityState: Equatable {
    public var userHidden: Bool
    public var peek: Bool

    public init(userHidden: Bool, peek: Bool) {
        self.userHidden = userHidden
        self.peek = peek
    }
}

/// 该不该显示：手动隐藏了就不显示；开了自动隐藏、已连接、没有任务、又不是在「看一眼」时也不显示
public func shouldShowPanel(_ s: VisibilityState, autoHide: Bool, connected: Bool, hasTasks: Bool) -> Bool {
    if s.userHidden { return false }
    return !(autoHide && connected && !hasTasks && !s.peek)
}

/// 切换一次（快捷键、菜单栏图标、菜单项）：
/// - 显示中、又正处在自动隐藏的条件下（只是在看一眼）：结束「看一眼」，不记成手动隐藏，有任务了照样自动出现
/// - 其余显示中：记成手动隐藏
/// - 隐藏中：取消手动隐藏，并算作「看一眼」（自动隐藏期间也能叫出来）
public func toggledVisibility(_ s: VisibilityState, shown: Bool, autoHide: Bool, connected: Bool, hasTasks: Bool) -> VisibilityState {
    if shown {
        let onlyPeeking = autoHide && connected && !hasTasks
        return VisibilityState(userHidden: !onlyPeeking, peek: false)
    }
    return VisibilityState(userHidden: false, peek: true)
}
