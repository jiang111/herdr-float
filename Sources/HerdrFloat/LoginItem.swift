import Foundation

/// 开机启动：~/Library/LaunchAgents/work.newtab.herdr-float.plist（RunAtLoad，不 KeepAlive，从菜单退出后不会被拉起）。
/// 打开时只写文件，不 bootstrap：bootstrap 会立刻再起一个实例；下次登录时 launchd 自己会加载。
final class LoginItem {
    static let label = "work.newtab.herdr-float"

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

    /// App 挪过位置（比如从 ~/Applications 装到 /Applications）时，plist 里还是旧路径，开机会起不来：已开启的话按当前路径重写
    func repairPathIfNeeded() {
        guard isEnabled,
              let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let path = (plist["ProgramArguments"] as? [String])?.first,
              path != Bundle.main.executablePath
        else { return }
        enable()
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

    /// 只删 plist，不 bootout：登录时拉起的进程就是这个 job，bootout 会让 launchd 当场把 App 杀掉。
    /// plist 没了下次登录就不会再加载；job 没设 KeepAlive，本次会话里也不会再拉起 App。
    private func disable() {
        try? FileManager.default.removeItem(at: plistURL)
    }
}
