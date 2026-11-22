import AppKit
import Carbon
import Combine
import HerdrFloatCore
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let feed = CoreFeed()
    private let prefs = Preferences()
    private let loginItem = LoginItem()
    private var panel: FloatPanel!
    private var placer: ScreenPlacer!
    private var statusMenu: StatusMenu!
    private var hotKey: HotKey!
    private var subscriptions: Set<AnyCancellable> = []

    /// 「没有任务时自动隐藏」生效期间被手动叫出来看一眼：这次先不藏，直到有任务出现（只在内存里）
    private var peek = false
    private var panelShown = false
    /// 已经提醒过的「卡住」（reminderKey），每次卡住只提醒一次
    private var reminded: Set<String> = []
    private var reminderTimer: Timer?

    /// 显示状态：手动隐藏（持久化，存在 Preferences）+ 看一眼
    private var visibility: VisibilityState {
        get { VisibilityState(userHidden: prefs.userHidden, peek: peek) }
        set {
            prefs.userHidden = newValue.userHidden
            peek = newValue.peek
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 单实例：手动双击加开机启动可能起两个。只让后启动的退出，两个同时起也只会退一个
        let me = NSRunningApplication.current
        let older = NSRunningApplication.runningApplications(withBundleIdentifier: LoginItem.label).contains { other in
            guard other.processIdentifier != me.processIdentifier else { return false }
            let a = other.launchDate ?? .distantPast, b = me.launchDate ?? .distantPast
            return a < b || (a == b && other.processIdentifier < me.processIdentifier)
        }
        if older {
            NSApp.terminate(nil)
            return
        }
        // 首次启动默认打开开机启动
        if !prefs.loginItemInitialized {
            loginItem.setEnabled(true)
            prefs.loginItemInitialized = true
        }
        loginItem.repairPathIfNeeded()

        panel = FloatPanel(feed: feed, prefs: prefs)
        placer = ScreenPlacer(panel: panel)
        panel.onContentSizeChange = { [weak self] _ in self?.placer.place() }
        panel.onRowClick = { address in Jump.to(terminal: address) }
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
                resetPosition: { [weak self] in self?.placer.resetPosition() },
                appearanceChanged: { [weak self] in self?.refresh() }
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

        UNUserNotificationCenter.current().delegate = self
        requestNotificationPermission()
        reminderTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkReminders() }
        }

        feed.start()
        placer.place()
        refresh()
    }

    /// 悬浮窗隐藏时再双击 App（或 open 一次）：把它叫出来
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panelShown { toggle() }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        feed.stop()
    }

    // MARK: - 等你处理超时提醒

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if !granted { NSLog("HerdrFloat: 没拿到通知权限 \(error.map { "\($0)" } ?? "")，超时提醒只闪菜单栏图标") }
        }
    }

    private func checkReminders() {
        let blocked = classify(Array(feed.terminals.values)).filter { $0.kind == .blocked }
        reminded = reminded.intersection(blocked.map(reminderKey))  // 不再卡着的就忘掉
        let due = dueReminders(blocked, now: Date(), after: blockedReminderDelay, reminded: reminded)
        guard !due.isEmpty else { return }
        due.forEach { reminded.insert(reminderKey($0)) }
        statusMenu.flash()
        for task in due { postReminder(task) }
    }

    private func postReminder(_ task: AgentTask) {
        let parts = placeParts(task.place)
        let content = UNMutableNotificationContent()
        content.title = blockedReminderTitle(appName: task.appName)
        content.subtitle = [parts.space, parts.title].compactMap { $0 }.joined(separator: " › ")
        content.body = task.detail
        content.sound = .default
        content.userInfo = ["terminal": task.id]
        let request = UNNotificationRequest(identifier: reminderKey(task), content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { NSLog("HerdrFloat: 发提醒失败 \(error)") }
        }
    }

    /// 点通知：跳到那个 agent
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let terminal = response.notification.request.content.userInfo["terminal"] as? String {
            Jump.to(terminal: terminal)
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    private func visibleTasks() -> [AgentTask] {
        prefs.filter.apply(classify(Array(feed.terminals.values)))
    }

    private func refresh() {
        let tasks = visibleTasks()
        statusMenu.update(counts: countTasks(tasks))
        panel.appearance = prefs.nsAppearance
        panel.hasBlocked = tasks.contains { $0.kind == .blocked }
        panel.hasActive = tasks.contains { $0.kind != .finished }
        panel.levels = prefs.opacityLevels
        panel.glassOpacity = prefs.glassOpacity
        panel.sharingType = prefs.hideWhenSharing ? .none : .readOnly
        if !tasks.isEmpty { peek = false }
        applyVisibility(tasks: tasks)
    }

    private func applyVisibility(tasks: [AgentTask]) {
        let show = shouldShowPanel(visibility, autoHide: prefs.idleBehavior == .autoHide, connected: feed.connected, hasTasks: !tasks.isEmpty)
        guard show != panelShown else { return }
        panelShown = show
        if show { placer.place() }
        panel.setVisible(show)
    }

    /// 快捷键、菜单栏图标、菜单项、重开 App 都走这里（规则见 toggledVisibility）
    private func toggle() {
        let tasks = visibleTasks()
        visibility = toggledVisibility(visibility, shown: panelShown, autoHide: prefs.idleBehavior == .autoHide, connected: feed.connected, hasTasks: !tasks.isEmpty)
        applyVisibility(tasks: tasks)
    }
}
