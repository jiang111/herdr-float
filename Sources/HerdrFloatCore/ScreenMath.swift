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

/// 面板相对可见区域的位置：y 是到顶边的距离；x 是到左边或右边的距离（fromRight）。
/// 靠右的面板按右边缘记，变宽时往左长（迷你胶囊展开时右边不动）。
public struct PanelOffset: Equatable {
    public var x: CGFloat
    public var y: CGFloat
    public var fromRight: Bool

    public init(x: CGFloat, y: CGFloat, fromRight: Bool) {
        self.x = x
        self.y = y
        self.fromRight = fromRight
    }
}

/// 偏移 → 窗口原点（AppKit 左下角坐标）。没有偏移时放右上角；结果夹在可见区域内。
public func origin(size: CGSize, offset: PanelOffset?, in visible: CGRect) -> CGPoint {
    let off = offset ?? PanelOffset(x: margin, y: margin, fromRight: true)
    let x = off.fromRight ? visible.maxX - off.x - size.width : visible.minX + off.x
    let y = visible.maxY - off.y - size.height
    return CGPoint(
        x: min(max(x, visible.minX), visible.maxX - size.width),
        y: min(max(y, visible.minY), visible.maxY - size.height)
    )
}

/// 窗口 frame → 偏移，是 origin 的逆运算：中心在右半边就按右边缘记，否则按左边缘记。
public func offset(of frame: CGRect, in visible: CGRect) -> PanelOffset {
    let fromRight = frame.midX > visible.midX
    return PanelOffset(
        x: fromRight ? visible.maxX - frame.maxX : frame.minX - visible.minX,
        y: visible.maxY - frame.maxY,
        fromRight: fromRight
    )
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
