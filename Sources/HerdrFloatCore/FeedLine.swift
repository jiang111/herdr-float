import Foundation

/// `hc events --json` 输出的一行。
public enum FeedLine: Equatable {
    /// 全量快照：订阅开始时一份，落后（missed）后再来一份
    case snapshot(seq: UInt64, terminals: [Terminal])
    /// 某个终端有变化；具体内容由调用方用 `hc get` 重新拉
    case event(type: String, terminal: String, seq: UInt64)
    case heartbeat
    /// 订阅落后，新快照随后就到
    case missed
    /// 坏行或不认识的行
    case ignored
}

/// 解析一行；坏行返回 `.ignored`，从不抛错。
public func parseFeedLine(_ line: String) -> FeedLine {
    guard let data = line.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return .ignored }

    let params = object["params"] as? [String: Any]
    if let snapshot = decodeSnapshot(object) ?? params.flatMap(decodeSnapshot) {
        return snapshot
    }

    switch object["method"] as? String {
    case "heartbeat":
        return .heartbeat
    case "missed":
        return .missed
    case "event":
        guard let params,
              let type = params["type"] as? String,
              let terminal = params["terminal"] as? String
        else { return .ignored }
        return .event(type: type, terminal: terminal, seq: uint64(params["seq"]))
    default:
        return .ignored
    }
}

/// 逐条解码：坏条目跳过并写日志，不连累整份快照
private func decodeSnapshot(_ object: [String: Any]) -> FeedLine? {
    guard let raw = object["terminals"] as? [Any] else { return nil }
    let decoder = JSONDecoder()
    var terminals: [Terminal] = []
    var skipped = 0
    for item in raw {
        if let data = try? JSONSerialization.data(withJSONObject: item),
           let terminal = try? decoder.decode(Terminal.self, from: data) {
            terminals.append(terminal)
        } else {
            skipped += 1
        }
    }
    if skipped > 0 { NSLog("HerdrFloat: 快照里有 \(skipped) 个终端解析失败，已跳过") }
    return .snapshot(seq: uint64(object["seq"]), terminals: terminals)
}

private func uint64(_ value: Any?) -> UInt64 {
    (value as? NSNumber)?.uint64Value ?? 0
}
