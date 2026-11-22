import Foundation

/// 把 Herdr 的 where（「空间 / 目录 › 分支 › 标签」）拆成主标题和所属空间，用来分两级显示。
public struct PlaceParts: Equatable {
    /// 最具体的那段：标签名或会话主题
    public let title: String
    /// 空间名；没有 " / " 时为 nil
    public let space: String?

    public init(title: String, space: String?) {
        self.title = title
        self.space = space
    }
}

public func placeParts(_ place: String) -> PlaceParts {
    var space: String?
    var rest = place
    if let slash = place.range(of: " / ") {
        space = String(place[..<slash.lowerBound])
        rest = String(place[slash.upperBound...])
    }
    let title = rest.components(separatedBy: " › ").last ?? rest
    return PlaceParts(title: title, space: space)
}
