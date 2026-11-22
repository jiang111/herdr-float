import AppKit

/// 开机启动开关，由 LoginItem 实现。
protocol LoginItemToggle: AnyObject {
    var isEnabled: Bool { get }
    func setEnabled(_ on: Bool)
}

/// 菜单栏图标：左键单击切换显示/隐藏，右键弹出菜单（显示/隐藏、显示在哪块屏、开机启动、退出）。
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let placer: ScreenPlacer
    private let isHidden: () -> Bool
    private let toggle: () -> Void
    private let loginItem: LoginItemToggle?

    init(placer: ScreenPlacer, isHidden: @escaping () -> Bool, toggle: @escaping () -> Void, loginItem: LoginItemToggle?) {
        self.placer = placer
        self.isHidden = isHidden
        self.toggle = toggle
        self.loginItem = loginItem
        super.init()
        if let button = item.button {
            let image = NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: "Herdr Float")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Herdr Float：单击显示/隐藏，右键打开菜单"
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggle()
        }
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.delegate = self

        let toggleItem = NSMenuItem(title: isHidden() ? "显示悬浮窗" : "隐藏悬浮窗", action: #selector(toggleClicked), keyEquivalent: "h")
        toggleItem.keyEquivalentModifierMask = [.control, .option]
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())

        let screensItem = NSMenuItem(title: "显示在", action: nil, keyEquivalent: "")
        let screensMenu = NSMenu()
        let target = placer.targetID
        let screens = placer.screens
        let current = target.flatMap { id in screens.first { $0.id == id } } ?? screens.first { $0.isMain }
        for screen in screens {
            let entry = NSMenuItem(title: screen.name, action: #selector(screenClicked(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = NSNumber(value: screen.id)
            entry.state = screen.id == current?.id ? .on : .off
            screensMenu.addItem(entry)
        }
        screensItem.submenu = screensMenu
        menu.addItem(screensItem)

        if let loginItem {
            let login = NSMenuItem(title: "开机启动", action: #selector(loginClicked), keyEquivalent: "")
            login.target = self
            login.state = loginItem.isEnabled ? .on : .off
            menu.addItem(login)
        }

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 Herdr Float", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)

        item.menu = menu
        item.button?.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        item.menu = nil  // 不清掉的话左键单击也会弹菜单
    }

    @objc private func toggleClicked() { toggle() }

    @objc private func screenClicked(_ sender: NSMenuItem) {
        guard let id = (sender.representedObject as? NSNumber)?.uint32Value else { return }
        placer.choose(screenID: id)
    }

    @objc private func loginClicked() {
        guard let loginItem else { return }
        loginItem.setEnabled(!loginItem.isEnabled)
    }
}
