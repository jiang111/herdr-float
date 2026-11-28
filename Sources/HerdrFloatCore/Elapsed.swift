import Foundation

/// 「59秒」「3分12秒」「1小时5分」；不足 1 秒按 1 秒算。
public func formatElapsed(_ seconds: TimeInterval) -> String {
    let total = max(1, Int(seconds.rounded()))
    let h = total / 3600
    let m = total % 3600 / 60
    let s = total % 60
    if h > 0 { return tr("%1$lld小时%2$lld分", h, m) }
    if m > 0 { return tr("%1$lld分%2$lld秒", m, s) }
    return tr("%lld秒", s)
}
