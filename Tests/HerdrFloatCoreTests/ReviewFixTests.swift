import XCTest
@testable import HerdrFloatCore

/// 第二轮审查的修复
final class ReviewFixTests: XCTestCase {
    override class func setUp() { L10n.language = "zh-Hans" }

    private let visible = CGRect(x: 0, y: 0, width: 1512, height: 944)

    // MARK: 显示 / 隐藏（自动隐藏下叫出再收起，不能把「手动隐藏」存下来）

    func testPeekThenHideDuringAutoHideKeepsAutoHide() {
        var s = VisibilityState(userHidden: false, peek: false)
        XCTAssertFalse(shouldShowPanel(s, autoHide: true, connected: true, hasTasks: false))
        s = toggledVisibility(s, shown: false, autoHide: true, connected: true, hasTasks: false)
        XCTAssertTrue(shouldShowPanel(s, autoHide: true, connected: true, hasTasks: false))
        s = toggledVisibility(s, shown: true, autoHide: true, connected: true, hasTasks: false)
        XCTAssertFalse(s.userHidden)
        XCTAssertFalse(shouldShowPanel(s, autoHide: true, connected: true, hasTasks: false))
        // 有任务了照样自动出现
        XCTAssertTrue(shouldShowPanel(s, autoHide: true, connected: true, hasTasks: true))
    }

    func testHideWithTasksIsRemembered() {
        let s = toggledVisibility(VisibilityState(userHidden: false, peek: false), shown: true, autoHide: true, connected: true, hasTasks: true)
        XCTAssertTrue(s.userHidden)
        XCTAssertFalse(shouldShowPanel(s, autoHide: true, connected: true, hasTasks: true))
        let shown = toggledVisibility(s, shown: false, autoHide: true, connected: true, hasTasks: true)
        XCTAssertTrue(shouldShowPanel(shown, autoHide: true, connected: true, hasTasks: true))
    }

    func testCapsuleModeHideIsRemembered() {
        let s = toggledVisibility(VisibilityState(userHidden: false, peek: false), shown: true, autoHide: false, connected: true, hasTasks: false)
        XCTAssertTrue(s.userHidden)
    }

    // MARK: 吸到下方角：按底边记，高度变了底边距不变

    func testBottomAnchoredKeepsBottomEdge() {
        let off = PanelOffset(x: 12, y: 12, fromRight: true, fromBottom: true)
        let short = origin(size: CGSize(width: 99, height: 34), offset: off, in: visible)
        let tall = origin(size: CGSize(width: 320, height: 188), offset: off, in: visible)
        XCTAssertEqual(short.y, 12)
        XCTAssertEqual(tall.y, 12)
    }

    func testOffsetPicksNearerVerticalSide() {
        XCTAssertEqual(offset(of: CGRect(x: 1180, y: 12, width: 320, height: 84), in: visible), PanelOffset(x: 12, y: 12, fromRight: true, fromBottom: true))
        XCTAssertEqual(offset(of: CGRect(x: 1180, y: 848, width: 320, height: 84), in: visible), PanelOffset(x: 12, y: 12, fromRight: true, fromBottom: false))
    }

    // MARK: 偏移存取（从 ScreenPlacer 挪进来）

    func testOffsetStorageRoundTrip() {
        let o = PanelOffset(x: 12, y: 30, fromRight: true, fromBottom: true)
        XCTAssertEqual(decodeOffset(encodeOffset(o), in: visible), o)
    }

    func testLegacyOffsetFormats() {
        // 三元素：[x, y, 按右边缘]，按顶边
        XCTAssertEqual(decodeOffset([12, 106, 1], in: visible), PanelOffset(x: 12, y: 106, fromRight: true, fromBottom: false))
        // 两元素：到左边缘，按标准卡片宽度换算；落在右半边的改按右边缘
        XCTAssertEqual(decodeOffset([1133, 12], in: visible), PanelOffset(x: 1512 - 1133 - 320, y: 12, fromRight: true, fromBottom: false))
        XCTAssertNil(decodeOffset([1], in: visible))
    }

    // MARK: 文案与用时

    func testElapsedText() {
        let now = Date(timeIntervalSince1970: 1000)
        func task(_ kind: TaskKind, _ since: TimeInterval?) -> AgentTask {
            AgentTask(id: "t", kind: kind, appName: "", iconKey: "", place: "", detail: "", since: since.map { Date(timeIntervalSince1970: $0) })
        }
        XCTAssertEqual(elapsedText(task(.working, 808), now: now), "3分12秒")
        XCTAssertEqual(elapsedText(task(.finished, 808), now: now), "3分12秒前")
        XCTAssertEqual(elapsedText(task(.blocked, nil), now: now), "")
    }

    func testKindLabelsAreConsistent() {
        XCTAssertEqual(TaskKind.blocked.label, "等你处理")
        XCTAssertEqual(TaskKind.working.label, "进行中")
        XCTAssertEqual(TaskKind.finished.label, "刚完成")
        XCTAssertEqual(TaskKind.finished.shortLabel, "刚完成")
        XCTAssertEqual(TaskKind.blocked.shortLabel, "等你")
        XCTAssertEqual(TaskKind.allCases, [.blocked, .working, .finished])
    }

    func testReminderDelayDrivesText() {
        XCTAssertEqual(blockedReminderDelay, 300)
        XCTAssertEqual(blockedReminderTitle(appName: "Claude Code"), "⚠️ Claude Code 等你处理超过 5 分钟")
    }

    // MARK: 透明度下限 15% 要能调到

    func testOpacityFloorIsReachable() {
        XCTAssertEqual(minimumOpacity, 0.15)
        XCTAssertEqual(panelOpacity(hovering: false, hasBlocked: false, hasActive: false, levels: OpacityLevels(working: minimumOpacity, idle: minimumOpacity)), 0.15, accuracy: 0.0001)
    }
}
