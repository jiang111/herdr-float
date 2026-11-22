import AppKit
import HerdrFloatCore

/// 菜单里的设置项，存在 UserDefaults。
@MainActor
final class Preferences: ObservableObject {
    enum IdleBehavior: String { case capsule, autoHide }
    enum Appearance: String { case system, light, dark }
    /// 迷你：只显示计数的胶囊，鼠标移上去展开；标准：320 宽两行；大：420 宽三行
    enum Style: String { case mini, standard, large }

    private let defaults = UserDefaults.standard

    @Published var filter: TaskFilter {
        didSet {
            defaults.set(filter.blocked, forKey: "showBlocked")
            defaults.set(filter.working, forKey: "showWorking")
            defaults.set(filter.finished, forKey: "showFinished")
        }
    }

    @Published var idleBehavior: IdleBehavior {
        didSet { defaults.set(idleBehavior.rawValue, forKey: "idleBehavior") }
    }

    @Published var appearance: Appearance {
        didSet { defaults.set(appearance.rawValue, forKey: "appearance") }
    }

    @Published var style: Style {
        didSet { defaults.set(style.rawValue, forKey: "style") }
    }

    /// 鼠标不在悬浮窗上时的透明度（0.2~1），工作中 / 空闲各一档；鼠标在上面或有等你处理的任务时不透明
    @Published var workingOpacity: Double {
        didSet { defaults.set(workingOpacity, forKey: "workingOpacity") }
    }
    @Published var idleOpacity: Double {
        didSet { defaults.set(idleOpacity, forKey: "idleOpacity") }
    }
    /// 背景毛玻璃的浓淡（0~1）：调低更通透，文字不跟着变淡
    @Published var glassOpacity: Double {
        didSet { defaults.set(glassOpacity, forKey: "glassOpacity") }
    }

    var opacityLevels: OpacityLevels {
        OpacityLevels(working: workingOpacity, idle: idleOpacity)
    }

    /// 共享屏幕、录屏、截图时不出现
    @Published var hideWhenSharing: Bool {
        didSet { defaults.set(hideWhenSharing, forKey: "hideWhenSharing") }
    }

    /// 等你处理超过 5 分钟还没理：菜单栏图标闪一下，再发一次通知
    @Published var remindBlocked: Bool {
        didSet { defaults.set(remindBlocked, forKey: "remindBlocked") }
    }

    init() {
        let store = UserDefaults.standard
        func flag(_ key: String) -> Bool { store.object(forKey: key) as? Bool ?? true }
        filter = TaskFilter(blocked: flag("showBlocked"), working: flag("showWorking"), finished: flag("showFinished"))
        idleBehavior = IdleBehavior(rawValue: store.string(forKey: "idleBehavior") ?? "") ?? .capsule
        appearance = Appearance(rawValue: store.string(forKey: "appearance") ?? "") ?? .system
        style = Style(rawValue: store.string(forKey: "style") ?? "") ?? .standard
        func level(_ key: String, _ fallback: Double) -> Double {
            min(1, max(0.2, store.object(forKey: key) as? Double ?? fallback))
        }
        // 旧版「鼠标不在时变淡」关掉过的，默认不变淡
        let noDim = store.object(forKey: "dimWhenIdle") as? Bool == false
        workingOpacity = level("workingOpacity", noDim ? 1 : 0.7)
        idleOpacity = level("idleOpacity", noDim ? 1 : 0.5)
        glassOpacity = min(1, max(0, store.object(forKey: "glassOpacity") as? Double ?? 1))
        hideWhenSharing = flag("hideWhenSharing")
        remindBlocked = flag("remindBlocked")
    }

    var nsAppearance: NSAppearance? {
        switch appearance {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}
