import XCTest
@testable import HerdrFloatCore

final class ClassifyTests: XCTestCase {
    private func term(
        _ address: String,
        state: String? = "working",
        kind: String? = nil,
        msg: String? = nil,
        since: Int64? = 1_000_000,
        turn: Int = 1,
        seen: String? = nil,
        space: Bool = true,
        live: Bool = true,
        place: String? = "空间 / 目录 › 标签",
        title: String = ""
    ) -> Terminal {
        var labels: [String: String] = [:]
        if space { labels["herdr.space"] = "sp1" }
        if let seen { labels["herdr.seen"] = seen }
        if let place { labels["where"] = place }
        return Terminal(
            address: address,
            state: live ? "live" : "finished",
            status: state.map { TerminalStatus(state: $0, msg: msg, app: "claude-code", kind: kind) },
            statusMs: since,
            turn: turn,
            labels: labels,
            title: title
        )
    }

    func testBuckets() {
        let tasks = classify([
            term("t3", state: "done", turn: 3, seen: "2"),
            term("t1", state: "blocked"),
            term("t2", state: "working"),
            term("t4", state: "done", turn: 3, seen: "3"),
            term("t5", state: "working", space: false),
            term("t6", state: nil),
            term("t7", state: "working", live: false),
        ])
        XCTAssertEqual(tasks.map(\.id), ["t1", "t2", "t3"])
        XCTAssertEqual(tasks.map(\.kind), [.blocked, .working, .finished])
        XCTAssertEqual(tasks[0].appName, "Claude Code")
        XCTAssertEqual(tasks[0].iconKey, "claude")
        XCTAssertEqual(tasks[0].place, "空间 / 目录 › 标签")
        XCTAssertEqual(tasks[1].since, Date(timeIntervalSince1970: 1000))
    }

    func testOrderWithinKind() {
        let tasks = classify([
            term("w200", state: "working", since: 200_000),
            term("w100", state: "working", since: 100_000),
            term("wnil", state: "working", since: nil),
            term("f100", state: "done", since: 100_000, turn: 2, seen: "1"),
            term("f200", state: "done", since: 200_000, turn: 2, seen: "1"),
        ])
        XCTAssertEqual(tasks.map(\.id), ["w100", "w200", "wnil", "f200", "f100"])
    }

    /// 调用方传入的开始时间优先于 status_ms
    func testSinceOverride() {
        let tasks = classify([term("t1", state: "working", since: 1_000_000)], since: ["t1": Date(timeIntervalSince1970: 500)])
        XCTAssertEqual(tasks[0].since, Date(timeIntervalSince1970: 500))
        XCTAssertEqual(classify([term("t2", state: "working", since: 1_000_000)], since: ["t1": Date()])[0].since, Date(timeIntervalSince1970: 1000))
    }

    func testBlockedDetail() {
        XCTAssertEqual(classify([term("a", state: "blocked", kind: "permission", msg: "wants Bash")])[0].detail, "要批准权限：wants Bash")
        XCTAssertEqual(classify([term("a", state: "blocked", kind: "question")])[0].detail, "在问你问题")
        XCTAssertEqual(classify([term("a", state: "blocked", kind: "auth", msg: "")])[0].detail, "要登录")
        XCTAssertEqual(classify([term("a", state: "blocked")])[0].detail, "在等你处理")
    }

    func testFallbackPlaceAndDetail() {
        XCTAssertEqual(classify([term("t1", place: nil, title: "X")])[0].place, "X")
        XCTAssertEqual(classify([term("t1", place: nil)])[0].place, "t1")
        XCTAssertEqual(classify([term("t1", state: "idle", turn: 1, seen: "abc")]).map(\.kind), [.finished])
        XCTAssertEqual(classify([term("t1", state: "working")])[0].detail, "正在干活")
        XCTAssertEqual(classify([term("t1", state: "working", msg: "改 bug 中")])[0].detail, "改 bug 中")
        XCTAssertEqual(classify([term("t1", state: "done", turn: 1)])[0].detail, "已完成")
    }

    func testCatalog() {
        XCTAssertEqual(AppCatalog.displayName("claude-code"), "Claude Code")
        XCTAssertEqual(AppCatalog.iconKey("claude-code"), "claude")
        XCTAssertEqual(AppCatalog.iconKey("agy"), "antigravity")
        XCTAssertEqual(AppCatalog.displayName("opencode"), "OpenCode")
        XCTAssertEqual(AppCatalog.iconKey("foo"), "foo")
        XCTAssertEqual(AppCatalog.displayName("foo"), "foo")
        XCTAssertEqual(AppCatalog.iconKey(nil), "agent")
        XCTAssertEqual(AppCatalog.displayName(nil), "Agent")
    }

    func testElapsed() {
        XCTAssertEqual(formatElapsed(0.2), "1秒")
        XCTAssertEqual(formatElapsed(59), "59秒")
        XCTAssertEqual(formatElapsed(192), "3分12秒")
        XCTAssertEqual(formatElapsed(3900), "1小时5分")
    }
}
