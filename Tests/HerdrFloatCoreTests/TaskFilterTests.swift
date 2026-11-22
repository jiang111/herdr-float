import XCTest
@testable import HerdrFloatCore

final class TaskFilterTests: XCTestCase {
    private func task(_ id: String, _ kind: TaskKind) -> AgentTask {
        AgentTask(id: id, kind: kind, appName: "Claude Code", iconKey: "claude", place: id, detail: "", since: nil)
    }

    private lazy var all = [task("b", .blocked), task("w1", .working), task("w2", .working), task("f", .finished)]

    func testFilterKeepsOnlyCheckedKinds() {
        XCTAssertEqual(TaskFilter().apply(all).map(\.id), ["b", "w1", "w2", "f"])
        XCTAssertEqual(TaskFilter(blocked: true, working: false, finished: false).apply(all).map(\.id), ["b"])
        XCTAssertEqual(TaskFilter(blocked: false, working: true, finished: true).apply(all).map(\.id), ["w1", "w2", "f"])
    }

    func testCounts() {
        XCTAssertEqual(countTasks(all), TaskCounts(blocked: 1, working: 2, finished: 1))
        XCTAssertEqual(countTasks([]), TaskCounts(blocked: 0, working: 0, finished: 0))
    }

    func testMenuBarText() {
        XCTAssertEqual(menuBarText(TaskCounts(blocked: 1, working: 2, finished: 1)).working, "2")
        XCTAssertEqual(menuBarText(TaskCounts(blocked: 1, working: 2, finished: 1)).blocked, "!1")
        XCTAssertEqual(menuBarText(TaskCounts(blocked: 0, working: 0, finished: 3)).working, "")
        XCTAssertEqual(menuBarText(TaskCounts(blocked: 0, working: 0, finished: 3)).blocked, "")
    }
}
