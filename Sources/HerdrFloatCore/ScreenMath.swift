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

/// 面板相对可见区域的位置：x 是到左边或右边的距离（fromRight），y 是到顶边或底边的距离（fromBottom）。
/// 按离得近的那条边记：靠右的变宽时往左长（迷你胶囊展开时右边不动），靠下的变高时往上长（吸在下方角落时底边距不变）。
public struct PanelOffset: Equatable {
    public var x: CGFloat
    public var y: CGFloat
    public var fromRight: Bool
    public var fromBottom: Bool

    public init(x: CGFloat, y: CGFloat, fromRight: Bool, fromBottom: Bool = false) {
        self.x = x
        self.y = y
        self.fromRight = fromRight
        self.fromBottom = fromBottom
    }
}

/// 偏移 → 窗口原点（AppKit 左下角坐标）。没有偏移时放右上角；结果夹在可见区域内。
public func origin(size: CGSize, offset: PanelOffset?, in visible: CGRect) -> CGPoint {
    let off = offset ?? PanelOffset(x: margin, y: margin, fromRight: true)
    let x = off.fromRight ? visible.maxX - off.x - size.width : visible.minX + off.x
    let y = off.fromBottom ? visible.minY + off.y : visible.maxY - off.y - size.height
    return CGPoint(
        x: min(max(x, visible.minX), visible.maxX - size.width),
        y: min(max(y, visible.minY), visible.maxY - size.height)
    )
}

/// 窗口 frame → 偏移，是 origin 的逆运算：中心在右半边按右边缘记，在下半边按底边记。
public func offset(of frame: CGRect, in visible: CGRect) -> PanelOffset {
    let fromRight = frame.midX > visible.midX
    let fromBottom = frame.midY < visible.midY
    return PanelOffset(
        x: fromRight ? visible.maxX - frame.maxX : frame.minX - visible.minX,
        y: fromBottom ? frame.minY - visible.minY : visible.maxY - frame.maxY,
        fromRight: fromRight,
        fromBottom: fromBottom
    )
}

/// 存进 UserDefaults 的格式：[x, y, 是否按右边缘, 是否按底边]
public func encodeOffset(_ o: PanelOffset) -> [Double] {
    [Double(o.x), Double(o.y), o.fromRight ? 1 : 0, o.fromBottom ? 1 : 0]
}

/// 读回偏移，兼容老格式：
/// - 三元素 [x, y, 按右边缘]：按顶边
/// - 两元素 [x, y]：到左边缘、到顶边，按标准卡片尺寸（320×84）换算后重新判断离哪边近
public func decodeOffset(_ a: [Double], in visible: CGRect) -> PanelOffset? {
    switch a.count {
    case 4...: return PanelOffset(x: a[0], y: a[1], fromRight: a[2] != 0, fromBottom: a[3] != 0)
    case 3: return PanelOffset(x: a[0], y: a[1], fromRight: a[2] != 0)
    case 2:
        let frame = CGRect(x: visible.minX + a[0], y: visible.maxY - a[1] - 84, width: 320, height: 84)
        return offset(of: frame, in: visible)
    default: return nil
    }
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
