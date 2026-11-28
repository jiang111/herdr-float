import AppKit
import HerdrFloatCore

/// 菜单栏图标：旁边显示进行中的数量和等你处理的「!N」（橙色）。
/// 左键单击切换悬浮窗；右键打开菜单：当前任务（点一项跳过去）、悬浮窗与显示设置、开机启动、退出。
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    struct Actions {
        var tasks: () -> [AgentTask]
        var isPanelShown: () -> Bool
        var toggle: () -> Void
        var jump: (String) -> Void
        var resetPosition: () -> Void
        /// 菜单打开期间（事件跟踪模式）拖滑块也要立刻刷新悬浮窗，不等 Combine
        var appearanceChanged: () -> Void
    }

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let placer: ScreenPlacer
    private let prefs: Preferences
    private let loginItem: LoginItem
    private let actions: Actions
    private let maxMenuTasks = 12

    init(placer: ScreenPlacer, prefs: Preferences, loginItem: LoginItem, actions: Actions) {
        self.placer = placer
        self.prefs = prefs
        self.loginItem = loginItem
        self.actions = actions
        super.init()
        if let button = item.button {
            let image = NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: "Herdr Float")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageLeading
            button.toolTip = tr("Herdr Float：单击显示/隐藏悬浮窗，右键打开菜单")
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    /// 刷新图标旁的数字
    func update(counts: TaskCounts) {
        guard let button = item.button else { return }
        let text = menuBarText(counts)
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        let title = NSMutableAttributedString()
        if !text.working.isEmpty {
            title.append(NSAttributedString(string: " \(text.working)", attributes: [.font: font]))
        }
        if !text.blocked.isEmpty {
            title.append(NSAttributedString(string: " \(text.blocked)", attributes: [.font: font, .foregroundColor: TaskKind.blocked.nsColor]))
        }
        button.attributedTitle = title
        button.setAccessibilityLabel(tr("Herdr：%1$lld 个进行中，%2$lld 个等你处理", counts.working, counts.blocked))
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            actions.toggle()
        }
    }

    // MARK: - 菜单

    private func showMenu() {
        let menu = NSMenu()
        menu.delegate = self
        addTasks(to: menu)
        menu.addItem(.separator())
        addPanelSettings(to: menu)
        menu.addItem(.separator())
        menu.addItem(entry(tr("开机启动"), state: loginItem.isEnabled, action: #selector(loginClicked)))
        menu.addItem(NSMenuItem(title: tr("退出 Herdr Float"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        item.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        item.menu = nil  // 不清掉的话左键单击也会弹菜单
    }

    private func addTasks(to menu: NSMenu) {
        menu.addItem(NSMenuItem.sectionHeader(title: tr("任务")))
        let tasks = actions.tasks()
        if tasks.isEmpty {
            let empty = NSMenuItem(title: tr("没有需要关注的任务"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
            return
        }
        let now = Date()
        for task in tasks.prefix(maxMenuTasks) {
            let parts = placeParts(task.place)
            var title = parts.title
            let elapsed = elapsedText(task, now: now)
            if !elapsed.isEmpty { title += " · \(elapsed)" }
            let row = NSMenuItem(title: title, action: #selector(taskClicked(_:)), keyEquivalent: "")
            row.target = self
            row.representedObject = task.id
            row.image = Self.statusImage(task.kind)
            let subtitle = [parts.space, task.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            if #available(macOS 14.4, *) {
                row.subtitle = subtitle
            } else {
                row.toolTip = subtitle
            }
            menu.addItem(row)
        }
        if tasks.count > maxMenuTasks {
            let more = NSMenuItem(title: tr("还有 %lld 个，见悬浮窗", tasks.count - maxMenuTasks), action: nil, keyEquivalent: "")
            more.isEnabled = false
            menu.addItem(more)
        }
    }

    private func addPanelSettings(to menu: NSMenu) {
        let toggleItem = NSMenuItem(title: actions.isPanelShown() ? tr("隐藏悬浮窗") : tr("显示悬浮窗"), action: #selector(toggleClicked), keyEquivalent: "h")
        toggleItem.keyEquivalentModifierMask = [.control, .option]
        toggleItem.target = self
        menu.addItem(toggleItem)

        // 样式
        let styleMenu = NSMenu()
        for (style, label) in [(Preferences.Style.mini, tr("迷你（鼠标移上去展开）")), (.standard, tr("标准")), (.large, tr("大"))] {
            let e = entry(label, state: prefs.style == style, action: #selector(styleClicked(_:)))
            e.representedObject = style.rawValue
            styleMenu.addItem(e)
        }
        menu.addItem(submenu(tr("样式"), styleMenu))

        // 显示在哪块屏
        let screensMenu = NSMenu()
        let screens = placer.screens
        let current = placer.targetID.flatMap { id in screens.first { $0.id == id } } ?? screens.first { $0.isMain }
        for screen in screens {
            let e = entry(screen.name, state: screen.id == current?.id, action: #selector(screenClicked(_:)))
            e.representedObject = NSNumber(value: screen.id)
            screensMenu.addItem(e)
        }
        menu.addItem(submenu(tr("显示在"), screensMenu))

        // 显示哪些任务
        let filterMenu = NSMenu()
        for kind in TaskKind.allCases {
            let on = [prefs.filter.blocked, prefs.filter.working, prefs.filter.finished][kind.rawValue]
            let e = entry(kind.label, state: on, action: #selector(filterClicked(_:)))
            e.tag = kind.rawValue
            filterMenu.addItem(e)
        }
        menu.addItem(submenu(tr("显示哪些任务"), filterMenu))

        // 没有任务时
        let idleMenu = NSMenu()
        for (behavior, label) in [(Preferences.IdleBehavior.capsule, tr("显示「空闲」胶囊")), (.autoHide, tr("自动隐藏悬浮窗"))] {
            let e = entry(label, state: prefs.idleBehavior == behavior, action: #selector(idleClicked(_:)))
            e.representedObject = behavior.rawValue
            idleMenu.addItem(e)
        }
        menu.addItem(submenu(tr("没有任务时"), idleMenu))

        // 外观
        let appearanceMenu = NSMenu()
        for (mode, label) in [(Preferences.Appearance.system, tr("跟随系统")), (.light, tr("浅色")), (.dark, tr("深色"))] {
            let e = entry(label, state: prefs.appearance == mode, action: #selector(appearanceClicked(_:)))
            e.representedObject = mode.rawValue
            appearanceMenu.addItem(e)
        }
        menu.addItem(submenu(tr("外观"), appearanceMenu))

        menu.addItem(entry(tr("把悬浮窗放回右上角"), state: nil, action: #selector(resetClicked)))
        menu.addItem(.separator())
        menu.addItem(submenu(tr("透明度"), opacityMenu()))
        // macOS 15.4 起，用 ScreenCaptureKit 的录屏 / 会议软件可能不认这个设置，没有公开 API 能完全挡住，所以叫「尽量」
        menu.addItem(entry(tr("截图和共享屏幕时尽量隐藏"), state: prefs.hideWhenSharing, action: #selector(sharingClicked)))
    }

    /// 透明度：鼠标不在悬浮窗上时的两档 + 背景玻璃浓淡，拖动时悬浮窗实时变化
    private func opacityMenu() -> NSMenu {
        let menu = NSMenu()
        let font = NSFont.menuFont(ofSize: 13)
        SliderMenuItemView.labelWidth = [tr("工作中"), tr("空闲"), tr("浓淡")]
            .map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) + 4 }
            .max() ?? 76
        menu.addItem(note(tr("鼠标不在悬浮窗上时：")))
        menu.addItem(slider(tr("工作中"), prefs.workingOpacity, minimumOpacity...1) { [weak self] in self?.prefs.workingOpacity = $0 })
        menu.addItem(slider(tr("空闲"), prefs.idleOpacity, minimumOpacity...1) { [weak self] in self?.prefs.idleOpacity = $0 })
        menu.addItem(note(tr("鼠标移上去或有等你处理的任务时不透明")))
        menu.addItem(.separator())
        menu.addItem(note(tr("背景毛玻璃（文字不跟着变淡）：")))
        menu.addItem(slider(tr("浓淡"), prefs.glassOpacity, 0...1) { [weak self] in self?.prefs.glassOpacity = $0 })
        return menu
    }

    private func note(_ text: String) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func slider(_ label: String, _ value: Double, _ range: ClosedRange<Double>, apply: @escaping (Double) -> Void) -> NSMenuItem {
        let item = NSMenuItem()
        item.view = SliderMenuItemView(label: label, value: value, range: range) { [weak self] v in
            apply(v)
            self?.actions.appearanceChanged()
        }
        return item
    }

    /// 菜单栏图标闪几下橙色：等你处理超时的提醒
    func flash() {
        guard let button = item.button else { return }
        var remaining = 6
        Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { timer in
            MainActor.assumeIsolated {
                button.contentTintColor = remaining % 2 == 0 ? TaskKind.blocked.nsColor : nil
                remaining -= 1
                if remaining < 0 {
                    button.contentTintColor = nil
                    timer.invalidate()
                }
            }
        }
    }

    private func entry(_ title: String, state: Bool?, action: Selector) -> NSMenuItem {
        let e = NSMenuItem(title: title, action: action, keyEquivalent: "")
        e.target = self
        if let state { e.state = state ? .on : .off }
        return e
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let e = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        e.submenu = menu
        return e
    }

    private static func statusImage(_ kind: TaskKind) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [kind.nsColor]))
        return NSImage(systemSymbolName: kind.symbolName, accessibilityDescription: kind.label)?.withSymbolConfiguration(config)
    }

    // MARK: - 动作

    @objc private func toggleClicked() { actions.toggle() }

    @objc private func taskClicked(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        actions.jump(id)
    }

    @objc private func screenClicked(_ sender: NSMenuItem) {
        guard let id = (sender.representedObject as? NSNumber)?.uint32Value else { return }
        placer.choose(screenID: id)
    }

    @objc private func filterClicked(_ sender: NSMenuItem) {
        switch sender.tag {
        case 0: prefs.filter.blocked.toggle()
        case 1: prefs.filter.working.toggle()
        default: prefs.filter.finished.toggle()
        }
    }

    @objc private func idleClicked(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let value = Preferences.IdleBehavior(rawValue: raw) else { return }
        prefs.idleBehavior = value
    }

    @objc private func appearanceClicked(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let value = Preferences.Appearance(rawValue: raw) else { return }
        prefs.appearance = value
    }

    @objc private func resetClicked() { actions.resetPosition() }

    @objc private func styleClicked(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let value = Preferences.Style(rawValue: raw) else { return }
        prefs.style = value
    }

    @objc private func sharingClicked() { prefs.hideWhenSharing.toggle() }

    @objc private func loginClicked() {
        loginItem.setEnabled(!loginItem.isEnabled)
    }
}

/// 菜单里的一行滑块：名称 · 滑块 · 百分比，按 5% 取整
final class SliderMenuItemView: NSView {
    private let slider: NSSlider
    private let valueLabel = NSTextField(labelWithString: "")
    private let onChange: (Double) -> Void
    /// 同一个菜单里各行名称的统一宽度，建菜单前由 StatusMenu 按最长的名称算好
    static var labelWidth: CGFloat = 76

    init(label: String, value: Double, range: ClosedRange<Double>, onChange: @escaping (Double) -> Void) {
        self.onChange = onChange
        slider = NSSlider(value: value, minValue: range.lowerBound, maxValue: range.upperBound, target: nil, action: nil)
        let name = NSTextField(labelWithString: label)
        name.font = .menuFont(ofSize: 13)
        // 名称宽度跟着文字走（各语言长短不一），同一个菜单里的几行用 labelWidth 对齐
        let nameWidth = max(Self.labelWidth, ceil(name.intrinsicContentSize.width))
        super.init(frame: NSRect(x: 0, y: 0, width: nameWidth + 204, height: 30))
        name.frame = NSRect(x: 20, y: 7, width: nameWidth, height: 17)
        slider.frame = NSRect(x: nameWidth + 22, y: 5, width: 128, height: 20)
        slider.isContinuous = true
        slider.controlSize = .small
        slider.target = self
        slider.action = #selector(changed)
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        valueLabel.textColor = .secondaryLabelColor
        valueLabel.alignment = .right
        valueLabel.frame = NSRect(x: nameWidth + 152, y: 7, width: 40, height: 17)
        // 阿拉伯语、希伯来语等从右往左的语言整行镜像
        if NSApp.userInterfaceLayoutDirection == .rightToLeft {
            for view in [name, slider, valueLabel] {
                view.frame.origin.x = frame.width - view.frame.maxX
            }
            valueLabel.alignment = .left
        }
        [name, slider, valueLabel].forEach(addSubview)
        updateLabel()
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func changed() {
        let stepped = (slider.doubleValue * 20).rounded() / 20
        slider.doubleValue = stepped
        updateLabel()
        onChange(stepped)
    }

    private func updateLabel() {
        valueLabel.stringValue = "\(Int((slider.doubleValue * 100).rounded()))%"
    }
}
