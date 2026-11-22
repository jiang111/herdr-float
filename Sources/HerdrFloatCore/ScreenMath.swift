import CoreGraphics

/// 一块屏幕的信息（visible 是去掉菜单栏和 Dock 后的区域，AppKit 坐标）。
public struct ScreenInfo: Equatable {
    public let id: UInt32
    public let name: String
    public let visible: CGRect
    public let isMain: Bool

    public init(id: UInt32, name: String, visible: CGRect, isMain: Bool) {
        self.id = id
        self.name = name
        self.visible = visible
        self.isMain = isMain
    }
}

/// 选屏：先按 id，再按名称，再取主屏，最后取第一块。
public func pickScreen(savedID: UInt32?, savedName: String?, among screens: [ScreenInfo]) -> ScreenInfo? {
    if let savedID, let s = screens.first(where: { $0.id == savedID }) { return s }
    if let savedName, let s = screens.first(where: { $0.name == savedName }) { return s }
    return screens.first(where: \.isMain) ?? screens.first
}

private let margin: CGFloat = 24

/// 偏移（相对可见区域左上角，x 向右、y 向下）→ 窗口原点（AppKit 左下角坐标）。
/// 没有偏移时放右上角；结果夹在可见区域内。
public func origin(size: CGSize, offset: CGPoint?, in visible: CGRect) -> CGPoint {
    let off = offset ?? CGPoint(x: visible.width - size.width - margin, y: margin)
    let x = visible.minX + off.x
    let y = visible.maxY - off.y - size.height
    return CGPoint(
        x: min(max(x, visible.minX), visible.maxX - size.width),
        y: min(max(y, visible.minY), visible.maxY - size.height)
    )
}

/// 窗口 frame → 相对可见区域左上角的偏移，是 origin 的逆运算。
public func offset(of frame: CGRect, in visible: CGRect) -> CGPoint {
    CGPoint(x: frame.minX - visible.minX, y: visible.maxY - frame.maxY)
}

/// 用户拖完松手后怎么记：
/// - 目标屏在线（或从没选过）：落点屏成为新的目标屏
/// - 目标屏被拔掉、正临时放在主屏：只记落点屏上的偏移，不改目标，插回来还能回去
public func dropDecision(savedID: UInt32?, savedName: String?, screens: [ScreenInfo], dropScreenID: UInt32) -> (newTargetID: UInt32?, offsetScreenID: UInt32) {
    let targetOnline = savedID == nil
        || screens.contains { $0.id == savedID }
        || (savedName != nil && screens.contains { $0.name == savedName })
    return (targetOnline ? dropScreenID : nil, dropScreenID)
}
