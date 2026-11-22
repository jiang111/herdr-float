import AppKit
import Carbon
import Combine
import HerdrFloatCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let feed = CoreFeed()
    private let prefs = Preferences()
    private let defaults = UserDefaults.standard
    private let loginItem = LoginItem()
    private var panel: FloatPanel!
    private var placer: ScreenPlacer!
    private var statusMenu: StatusMenu!
    private var hotKey: HotKey!
    private var subscriptions: Set<AnyCancellable> = []

    /// 用户手动隐藏（菜单、快捷键、隐藏按钮），重启后保持
    private var isHidden: Bool {
        get { defaults.bool(forKey: "hidden") }
        set { defaults.set(newValue, forKey: "hidden") }
    }
    /// 「没有任务时自动隐藏」生效期间，用户又手动叫出来看一眼：这次先不自动藏，直到有任务出现
    private var userPeek = false
    private var panelShown = false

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

        panel = FloatPanel(feed: feed, prefs: prefs)
        placer = ScreenPlacer(panel: panel)
        panel.onContentSizeChange = { [weak self] _ in self?.placer.place() }
        panel.onRowClick = { address in Jump.to(terminal: address) }
        panel.onHideRequest = { [weak self] in self?.setHidden(true) }
        panel.onDragEnd = { [weak self] in self?.placer.userDidDrag() }

        statusMenu = StatusMenu(
            placer: placer,
            prefs: prefs,
            loginItem: loginItem,
            actions: .init(
                tasks: { [weak self] in self?.visibleTasks() ?? [] },
                isPanelShown: { [weak self] in self?.panelShown ?? false },
                toggle: { [weak self] in self?.toggle() },
                jump: { address in Jump.to(terminal: address) },
                resetPosition: { [weak self] in self?.placer.resetPosition() }
            )
        )
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_H), modifiers: UInt32(controlKey | optionKey)) { [weak self] in
            self?.toggle()
        }

        // 数据或设置一变：刷新菜单栏数字、外观和自动隐藏（objectWillChange 先于改值触发，挪到下一轮再读）
        feed.objectWillChange.merge(with: prefs.objectWillChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &subscriptions)

        feed.start()
        placer.place()
        refresh()
    }

    private func visibleTasks() -> [AgentTask] {
        prefs.filter.apply(classify(Array(feed.terminals.values)))
    }

    private func refresh() {
        let tasks = visibleTasks()
        statusMenu.update(counts: countTasks(tasks))
        panel.appearance = prefs.nsAppearance
        if !tasks.isEmpty { userPeek = false }
        applyVisibility(tasks: tasks)
    }

    private func applyVisibility(tasks: [AgentTask]) {
        let idleHide = prefs.idleBehavior == .autoHide && feed.connected && tasks.isEmpty && !userPeek
        let show = !isHidden && !idleHide
        guard show != panelShown else { return }
        panelShown = show
        if show { placer.place() }
        panel.setVisible(show)
    }

    private func toggle() {
        if panelShown {
            setHidden(true)
        } else {
            userPeek = true
            setHidden(false)
        }
    }

    private func setHidden(_ hidden: Bool) {
        isHidden = hidden
        if hidden { userPeek = false }
        applyVisibility(tasks: visibleTasks())
    }
}
