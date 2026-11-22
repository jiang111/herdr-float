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
    private let loginItem = LoginItem()

    private var isHidden: Bool {
        get { defaults.bool(forKey: "hidden") }
        set { defaults.set(newValue, forKey: "hidden") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 单实例：手动双击加开机启动可能起两个，后来的直接退出
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: LoginItem.label)
            .filter { $0.processIdentifier != me }
        if !others.isEmpty {
            NSApp.terminate(nil)
            return
        }
        // 首次启动默认打开开机启动
        if !defaults.bool(forKey: "loginItemInitialized") {
            loginItem.setEnabled(true)
            defaults.set(true, forKey: "loginItemInitialized")
        }

        panel = FloatPanel(feed: feed)
        placer = ScreenPlacer(panel: panel)
        panel.onContentSizeChange = { [weak self] _ in self?.placer.place() }
        panel.onRowClick = { address in Jump.to(terminal: address) }
        panel.onHideRequest = { [weak self] in self?.setHidden(true) }

        statusMenu = StatusMenu(
            placer: placer,
            isHidden: { [weak self] in self?.isHidden ?? false },
            toggle: { [weak self] in self?.toggle() },
            loginItem: loginItem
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
