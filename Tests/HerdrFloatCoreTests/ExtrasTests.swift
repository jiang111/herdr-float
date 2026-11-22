import XCTest
@testable import HerdrFloatCore

final class ExtrasTests: XCTestCase {
    private let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)

    // MARK: 吸附四角

    func testSnapTopRight() {
        let frame = CGRect(x: 1512 - 320 - 20, y: 944 - 84 - 30, width: 320, height: 84)
        XCTAssertEqual(snapOrigin(frame: frame, visible: visible), CGPoint(x: 1512 - 320 - 12, y: 944 - 84 - 12))
    }

    func testSnapBottomLeftEvenWhenSlightlyOutside() {
        let frame = CGRect(x: -10, y: 30, width: 320, height: 84)
        XCTAssertEqual(snapOrigin(frame: frame, visible: visible), CGPoint(x: 12, y: 12))
    }

    func testNoSnapInMiddleOrNearOneEdge() {
        XCTAssertNil(snapOrigin(frame: CGRect(x: 600, y: 400, width: 320, height: 84), visible: visible))
        XCTAssertNil(snapOrigin(frame: CGRect(x: 600, y: 944 - 84 - 10, width: 320, height: 84), visible: visible))
    }

    // MARK: 等你处理超时提醒

    private func task(_ id: String, _ kind: TaskKind, since: TimeInterval?) -> AgentTask {
        AgentTask(id: id, kind: kind, appName: "Claude Code", iconKey: "claude", place: id, detail: "", since: since.map { Date(timeIntervalSince1970: $0) })
    }

    func testDueRemindersOnlyBlockedPastThreshold() {
        let now = Date(timeIntervalSince1970: 1000)
        let tasks = [task("old", .blocked, since: 600), task("new", .blocked, since: 900), task("w", .working, since: 0), task("x", .blocked, since: nil)]
        XCTAssertEqual(dueReminders(tasks, now: now, after: 300, reminded: []).map(\.id), ["old"])
    }

    func testDueRemindersOncePerEpisode() {
        let now = Date(timeIntervalSince1970: 1000)
        let t = task("old", .blocked, since: 600)
        XCTAssertTrue(dueReminders([t], now: now, after: 300, reminded: [reminderKey(t)]).isEmpty)
        // 同一个终端后来又一次卡住（since 变了），算新的一次
        let again = task("old", .blocked, since: 650)
        XCTAssertEqual(dueReminders([again], now: now, after: 300, reminded: [reminderKey(t)]).map(\.id), ["old"])
    }

    // MARK: 图标

    func testSvgCurrentColor() {
        XCTAssertTrue(svgUsesCurrentColor(#"<svg stroke="currentColor"></svg>"#))
        XCTAssertFalse(svgUsesCurrentColor(##"<svg fill="#D97757"></svg>"##))
    }
}
