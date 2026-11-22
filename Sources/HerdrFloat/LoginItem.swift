import Foundation

/// 开机启动：~/Library/LaunchAgents/local.herdr-float.plist（RunAtLoad，不 KeepAlive，从菜单退出后不会被拉起）。
/// 打开时只写文件，不 bootstrap：bootstrap 会立刻再起一个实例；下次登录时 launchd 自己会加载。
final class LoginItem: LoginItemToggle {
    static let label = "local.herdr-float"

    private var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(Self.label).plist")
    }

    var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    func setEnabled(_ on: Bool) {
        on ? enable() : disable()
    }

    private func enable() {
        guard let executable = Bundle.main.executablePath else { return }
        let plist: [String: Any] = [
            "Label": Self.label,
            "ProgramArguments": [executable],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
        ]
        do {
            try FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL, options: .atomic)
        } catch {
            NSLog("HerdrFloat: 写开机启动 plist 失败：\(error)")
        }
    }

    private func disable() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = ["bootout", "gui/\(getuid())/\(Self.label)"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()  // 没加载过会失败，忽略
        try? FileManager.default.removeItem(at: plistURL)
    }
}
