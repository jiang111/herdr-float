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

    func testSvgMonochrome() {
        XCTAssertTrue(svgIsMonochrome(#"<svg stroke="currentColor"></svg>"#))
        XCTAssertFalse(svgIsMonochrome(##"<svg fill="#D97757"></svg>"##))
        // 完全没写颜色的（如 gemini.svg）默认是黑的，也要当模板图
        XCTAssertTrue(svgIsMonochrome(#"<svg viewBox="0 0 24 24"><path d="M11 19Q12 21 12 24"/></svg>"#))
        XCTAssertTrue(svgIsMonochrome(#"<svg fill="none"><path fill="black" d="M0 0"/></svg>"#))
        // 渐变、rgb()、style 里写的颜色都算彩色
        XCTAssertFalse(svgIsMonochrome(#"<svg><path fill="url(#g)"/></svg>"#))
        XCTAssertFalse(svgIsMonochrome(#"<svg><path style="fill:rgb(1,2,3)"/></svg>"#))
        // 有彩色又有 currentColor 的，按彩色原样画
        XCTAssertFalse(svgIsMonochrome(##"<svg><path fill="currentColor"/><path fill="#F34E3F"/></svg>"##))
    }
}

final class OpacityTests: XCTestCase {
    private let levels = OpacityLevels(working: 0.7, idle: 0.5)

    /// 有等你处理的任务：不管鼠标在不在都不透明
    func testBlockedIsAlwaysOpaque() {
        XCTAssertEqual(panelOpacity(hovering: false, hasBlocked: true, hasActive: true, levels: levels), 1.0)
    }

    /// 鼠标在上面：不透明，方便看
    func testHoveringIsOpaque() {
        XCTAssertEqual(panelOpacity(hovering: true, hasBlocked: false, hasActive: true, levels: levels), 1.0)
        XCTAssertEqual(panelOpacity(hovering: true, hasBlocked: false, hasActive: false, levels: levels), 1.0)
    }

    /// 鼠标移开：直接用「工作中」或「空闲」的值，不相乘
    func testAwayUsesLevelDirectly() {
        XCTAssertEqual(panelOpacity(hovering: false, hasBlocked: false, hasActive: true, levels: levels), 0.7, accuracy: 0.0001)
        XCTAssertEqual(panelOpacity(hovering: false, hasBlocked: false, hasActive: false, levels: levels), 0.5, accuracy: 0.0001)
    }

    /// 无论怎么调都不低于 15%，免得找不到窗口
    func testFloor() {
        let faint = OpacityLevels(working: 0.05, idle: 0.05)
        XCTAssertEqual(panelOpacity(hovering: false, hasBlocked: false, hasActive: false, levels: faint), 0.15, accuracy: 0.0001)
    }
}
