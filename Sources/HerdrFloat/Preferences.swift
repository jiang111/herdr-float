import AppKit
import HerdrFloatCore

/// 菜单里的设置项，存在 UserDefaults。
@MainActor
final class Preferences: ObservableObject {
    enum IdleBehavior: String { case capsule, autoHide }
    enum Appearance: String { case system, light, dark }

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

    init() {
        let store = UserDefaults.standard
        func flag(_ key: String) -> Bool { store.object(forKey: key) as? Bool ?? true }
        filter = TaskFilter(blocked: flag("showBlocked"), working: flag("showWorking"), finished: flag("showFinished"))
        idleBehavior = IdleBehavior(rawValue: store.string(forKey: "idleBehavior") ?? "") ?? .capsule
        appearance = Appearance(rawValue: store.string(forKey: "appearance") ?? "") ?? .system
    }

    var nsAppearance: NSAppearance? {
        switch appearance {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}
