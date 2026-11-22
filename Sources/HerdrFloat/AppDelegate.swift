import AppKit
import Carbon
import HerdrFloatCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let feed = CoreFeed()
    private let defaults = UserDefaults.standard
    private var panel: FloatPanel!
    private var placer: ScreenPlacer!
    private var statusMenu: StatusMenu!
    private var hotKey: HotKey!

    private var isHidden: Bool {
        get { defaults.bool(forKey: "hidden") }
        set { defaults.set(newValue, forKey: "hidden") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = FloatPanel(feed: feed)
        placer = ScreenPlacer(panel: panel)
        panel.onContentSizeChange = { [weak self] _ in self?.placer.place() }
        panel.onRowClick = { address in NSLog("HerdrFloat: 点击 \(address)") }
        panel.onHideRequest = { [weak self] in self?.setHidden(true) }

        statusMenu = StatusMenu(
            placer: placer,
            isHidden: { [weak self] in self?.isHidden ?? false },
            toggle: { [weak self] in self?.toggle() },
            loginItem: nil
        )
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_H), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
            self?.toggle()
        }

        feed.start()
        placer.place()
        if !isHidden { panel.setVisible(true) }
    }

    private func toggle() {
        setHidden(!isHidden)
    }

    private func setHidden(_ hidden: Bool) {
        isHidden = hidden
        if !hidden { placer.place() }
        panel.setVisible(!hidden)
    }
}
