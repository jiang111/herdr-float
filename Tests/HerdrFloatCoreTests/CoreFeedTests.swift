import XCTest
@testable import HerdrFloatCore

@MainActor
final class CoreFeedTests: XCTestCase {
    private var feed: CoreFeed?
    private var tempDir: URL!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        feed?.stop()
        feed = nil
        unsetenv("FAKE_HC_EXIT")
        unsetenv("FAKE_HC_COUNT")
        unsetenv("FAKE_HC_GET_STATE")
        try? FileManager.default.removeItem(at: tempDir)
    }

    /// 把假 hc 拷到临时目录并加执行权限（资源拷贝不保证保留权限）
    private func fakeHC() throws -> String {
        let src = try XCTUnwrap(Bundle.module.url(forResource: "fake-hc", withExtension: "sh", subdirectory: "Fixtures"))
        let dst = tempDir.appendingPathComponent("hc")
        try FileManager.default.copyItem(at: src, to: dst)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dst.path)
        return dst.path
    }

    private func wait(_ seconds: TimeInterval, until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(seconds)
        while !done() && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
    }

    func testSnapshotThenRefetch() throws {
        let feed = CoreFeed(hcPath: try fakeHC())
        self.feed = feed
        feed.start()
        wait(2) { feed.terminals["t1"]?.title == "refetched" }
        XCTAssertTrue(feed.connected)
        XCTAssertEqual(feed.terminals["t1"]?.title, "refetched")
    }

    /// 状态没变（还是 working）、只是 status_ms 刷新了：开始时间不能跟着变
    func testStateSinceIgnoresMsgUpdates() throws {
        let feed = CoreFeed(hcPath: try fakeHC())
        self.feed = feed
        feed.start()
        wait(2) { feed.terminals["t1"]?.title == "refetched" }
        XCTAssertEqual(feed.terminals["t1"]?.statusMs, 5000)
        XCTAssertEqual(feed.stateSince["t1"], Date(timeIntervalSince1970: 1))
    }

    /// 状态真的变了（working → idle）：开始时间记成看到变化的那一刻
    func testStateSinceResetsOnTransition() throws {
        setenv("FAKE_HC_GET_STATE", "idle", 1)
        let feed = CoreFeed(hcPath: try fakeHC())
        self.feed = feed
        let before = Date()
        feed.start()
        wait(2) { feed.terminals["t1"]?.status?.state == "idle" }
        let since = try XCTUnwrap(feed.stateSince["t1"])
        XCTAssertGreaterThanOrEqual(since, before)
    }

    func testRestartsAfterExit() throws {
        let count = tempDir.appendingPathComponent("count")
        setenv("FAKE_HC_EXIT", "1", 1)
        setenv("FAKE_HC_COUNT", count.path, 1)
        let feed = CoreFeed(hcPath: try fakeHC())
        feed.backoff = [0.1]
        self.feed = feed
        feed.start()
        wait(1.5) { false }
        let launches = (try? String(contentsOf: count, encoding: .utf8))?.split(separator: "\n").count ?? 0
        XCTAssertGreaterThanOrEqual(launches, 3)
        XCTAssertFalse(feed.connected)
    }
}
