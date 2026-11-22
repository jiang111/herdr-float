import Foundation
import HerdrFloatCore

/// 点击一行：让 Herdr 跳到那个 agent，再把 Herdr 拉到前台。
enum Jump {
    static func to(terminal: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            if let tool = CoreFeed.resolveTool("herdr-app"),
               let data = try? JSONSerialization.data(withJSONObject: ["terminal": terminal]),
               let args = String(data: data, encoding: .utf8) {
                run(tool, ["do", "agent.focus", args])  // Herdr 没开或失败都无所谓，下面照样拉起 Herdr
            }
            run("/usr/bin/open", ["-b", "dev.herdr.app"])
        }
    }

    private static func run(_ path: String, _ arguments: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            p.waitUntilExit()
        } catch {
            NSLog("HerdrFloat: 执行 \(path) 失败：\(error)")
        }
    }
}
