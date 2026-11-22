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
        unsetenv("FAKE_HC_STALL")
        unsetenv("FAKE_HC_SLOWGET")
        unsetenv("FAKE_HC_QUICKREMOVE")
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

    /// hc events 卡住（不退出、也不发心跳）：超时后杀掉重启
    func testRestartsWhenStalled() throws {
        let count = tempDir.appendingPathComponent("count")
        setenv("FAKE_HC_STALL", "1", 1)
        setenv("FAKE_HC_COUNT", count.path, 1)
        let feed = CoreFeed(hcPath: try fakeHC())
        feed.backoff = [0.1]
        feed.stallTimeout = 0.4
        self.feed = feed
        feed.start()
        wait(2.5) { false }
        let launches = (try? String(contentsOf: count, encoding: .utf8))?.split(separator: "\n").count ?? 0
        XCTAssertGreaterThanOrEqual(launches, 2)
    }

    /// 慢的 hc get 在 removed 之后才回来：不能把已删除的终端复活
    func testLateRefetchDoesNotResurrect() throws {
        setenv("FAKE_HC_SLOWGET", "1", 1)
        let feed = CoreFeed(hcPath: try fakeHC())
        self.feed = feed
        feed.start()
        wait(0.25) { false }
        XCTAssertNotNil(feed.terminals["t1"])
        wait(1.5) { false }
        XCTAssertNil(feed.terminals["t1"])
    }

    /// removed 紧跟在 status 事件后（还在 100ms 合并窗口里）：排队中的刷新要取消，终端不能复活
    func testRemovedDuringDebounceCancelsRefetch() throws {
        setenv("FAKE_HC_QUICKREMOVE", "1", 1)
        let feed = CoreFeed(hcPath: try fakeHC())
        self.feed = feed
        feed.start()
        wait(1.2) { false }
        XCTAssertTrue(feed.connected)
        XCTAssertNil(feed.terminals["t1"])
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
