import Foundation

/// agent 用 OSC 7501 上报的状态（herdr-core 原样转发）。
public struct TerminalStatus: Decodable, Equatable {
    public var state: String
    public var msg: String?
    public var app: String?
    public var kind: String?

    private enum CodingKeys: String, CodingKey { case state, msg, app, kind }

    /// state 缺了记成 unknown，不让整个终端解码失败
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = try c.decodeIfPresent(String.self, forKey: .state) ?? "unknown"
        msg = try c.decodeIfPresent(String.self, forKey: .msg)
        app = try c.decodeIfPresent(String.self, forKey: .app)
        kind = try c.decodeIfPresent(String.self, forKey: .kind)
    }

    public init(state: String, msg: String? = nil, app: String? = nil, kind: String? = nil) {
        self.state = state
        self.msg = msg
        self.app = app
        self.kind = kind
    }
}

/// herdr-core 里一个终端的事实。除 address 外字段都可能缺，缺了就用默认值。
public struct Terminal: Decodable, Equatable {
    public var address: String
    public var state: String
    public var status: TerminalStatus?
    public var statusMs: Int64?
    public var turn: Int
    public var labels: [String: String]
    public var title: String

    public init(
        address: String,
        state: String = "live",
        status: TerminalStatus? = nil,
        statusMs: Int64? = nil,
        turn: Int = 0,
        labels: [String: String] = [:],
        title: String = ""
    ) {
        self.address = address
        self.state = state
        self.status = status
        self.statusMs = statusMs
        self.turn = turn
        self.labels = labels
        self.title = title
    }

    /// status_ms 换成 Date
    public var statusDate: Date? {
        statusMs.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
    }

    private enum CodingKeys: String, CodingKey {
        case address, state, status, turn, labels, title
        case statusMs = "status_ms"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        address = try c.decode(String.self, forKey: .address)
        state = try c.decodeIfPresent(String.self, forKey: .state) ?? "live"
        status = try c.decodeIfPresent(TerminalStatus.self, forKey: .status)
        statusMs = try c.decodeIfPresent(Int64.self, forKey: .statusMs)
        turn = try c.decodeIfPresent(Int.self, forKey: .turn) ?? 0
        labels = try c.decodeIfPresent([String: String].self, forKey: .labels) ?? [:]
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
    }
}
