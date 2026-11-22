import AppKit
import HerdrFloatCore
import SwiftUI

/// 任务状态的颜色，界面里只从这里取（符号和文案在 Core 的 TaskKind 上）
extension TaskKind {
    var nsColor: NSColor {
        switch self {
        case .blocked: return .systemOrange
        case .working: return .systemBlue
        case .finished: return .systemGreen
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}
