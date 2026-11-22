import AppKit
import HerdrFloatCore

/// 把面板放到指定屏幕上，并记住它在每块屏上的位置。
/// - 目标屏和每块屏的偏移存在 UserDefaults（targetScreenID / targetScreenName / offsets）
/// - 屏幕插拔或分辨率变化时重新摆放：目标屏不在就临时放主屏，回来就复位
/// - 只在用户拖完松手时记位置（FloatPanel.onDragEnd），系统因拔屏、睡眠唤醒挪窗口时不记，
///   否则目标屏会被覆盖成主屏，插回外接屏也回不去
@MainActor
final class ScreenPlacer {
    private let panel: NSPanel
    private let defaults = UserDefaults.standard

    init(panel: NSPanel) {
        self.panel = panel
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.place() } }
    }

    var screens: [ScreenInfo] {
        let all = NSScreen.screens
        return all.map { screen in
            ScreenInfo(
                id: Self.id(of: screen),
                name: screen.localizedName,
                visible: screen.visibleFrame,
                isMain: screen == all.first  // 带菜单栏的主显示器
            )
        }
    }

    var targetID: UInt32? {
        (defaults.object(forKey: "targetScreenID") as? Int).map { UInt32($0) }
    }

    func place() {
        guard let screen = pickScreen(savedID: targetID, savedName: defaults.string(forKey: "targetScreenName"), among: screens) else { return }
        let saved = offsets[String(screen.id)]
        let off = saved.flatMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        panel.setFrameOrigin(origin(size: panel.frame.size, offset: off, in: screen.visible))
    }

    /// 把面板放回当前屏幕的右上角（清掉这块屏存的偏移）
    func resetPosition() {
        if let screen = pickScreen(savedID: targetID, savedName: defaults.string(forKey: "targetScreenName"), among: screens) {
            offsets[String(screen.id)] = nil
        }
        place()
    }

    func choose(screenID: UInt32) {
        guard let screen = screens.first(where: { $0.id == screenID }) else { return }
        setTarget(screen)
        place()
    }

    // MARK: -

    private var offsets: [String: [Double]] {
        get { defaults.dictionary(forKey: "offsets") as? [String: [Double]] ?? [:] }
        set { defaults.set(newValue, forKey: "offsets") }
    }

    private func setTarget(_ screen: ScreenInfo) {
        defaults.set(Int(screen.id), forKey: "targetScreenID")
        defaults.set(screen.name, forKey: "targetScreenName")
    }

    /// 用户拖完松手：按 dropDecision 记目标屏和偏移，再摆一次把拖出屏外的部分夹回来
    func userDidDrag() {
        let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        let all = screens
        guard let drop = all.first(where: { $0.visible.contains(center) })
            ?? NSScreen.screens.first(where: { $0.frame.contains(center) }).flatMap({ s in all.first { $0.id == Self.id(of: s) } })
            ?? pickScreen(savedID: nil, savedName: nil, among: all)
        else { return }
        let decision = dropDecision(savedID: targetID, savedName: defaults.string(forKey: "targetScreenName"), screens: all, dropScreenID: drop.id)
        if decision.newTargetID != nil { setTarget(drop) }
        let off = offset(of: panel.frame, in: drop.visible)
        offsets[String(drop.id)] = [Double(off.x), Double(off.y)]
        place()
    }

    private static func id(of screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
