import XCTest
@testable import HerdrFloatCore

final class FeedLineTests: XCTestCase {
    func testSnapshot() {
        let line = #"{"channel":null,"seq":900,"terminals":[{"address":"t9","state":"live","status":{"app":"claude-code","state":"idle"},"status_ms":1795265447881,"turn":4,"labels":{"herdr.seen":"4","herdr.space":"sp1","where":"whmcs_monitor / Vps.taxi 网站监控"},"title":"Vps.taxi 网站监控"}]}"#
        guard case let .snapshot(seq, terminals) = parseFeedLine(line) else {
            return XCTFail("应解析为快照")
        }
        XCTAssertEqual(seq, 900)
        XCTAssertEqual(terminals.count, 1)
        XCTAssertEqual(terminals[0].address, "t9")
        XCTAssertEqual(terminals[0].statusMs, 1795265447881)
        XCTAssertEqual(terminals[0].turn, 4)
        XCTAssertEqual(terminals[0].status?.app, "claude-code")
        XCTAssertEqual(terminals[0].labels["where"], "whmcs_monitor / Vps.taxi 网站监控")
    }

    func testEvent() {
        let line = #"{"jsonrpc":"2.0","method":"event","params":{"data":{"labels":{}},"seq":916,"terminal":"t23","type":"labels"}}"#
        XCTAssertEqual(parseFeedLine(line), .event(type: "labels", terminal: "t23", seq: 916))
    }

    func testHeartbeat() {
        XCTAssertEqual(parseFeedLine(#"{"jsonrpc":"2.0","method":"heartbeat"}"#), .heartbeat)
    }

    func testMissedWithSnapshot() {
        let withSnapshot = #"{"jsonrpc":"2.0","method":"missed","params":{"seq":5,"terminals":[{"address":"t1"}]}}"#
        guard case let .snapshot(seq, terminals) = parseFeedLine(withSnapshot) else {
            return XCTFail("带 terminals 的 missed 应当作快照")
        }
        XCTAssertEqual(seq, 5)
        XCTAssertEqual(terminals.map(\.address), ["t1"])
        XCTAssertEqual(parseFeedLine(#"{"jsonrpc":"2.0","method":"missed","params":{}}"#), .missed)
    }

    func testGarbage() {
        XCTAssertEqual(parseFeedLine("not json"), .ignored)
        XCTAssertEqual(parseFeedLine(""), .ignored)
    }

    func testDecodesSparseTerminal() throws {
        let t = try JSONDecoder().decode(Terminal.self, from: Data(#"{"address":"t5","status":null}"#.utf8))
        XCTAssertEqual(t.address, "t5")
        XCTAssertNil(t.status)
        XCTAssertEqual(t.turn, 0)
        XCTAssertEqual(t.state, "live")
        XCTAssertTrue(t.labels.isEmpty)
        XCTAssertEqual(t.title, "")
    }

    /// 快照里有坏条目：跳过它，其余照常
    func testSnapshotSkipsBadTerminals() {
        let line = #"{"seq":7,"terminals":[{"address":"t1"},{"turn":"bad"},{"address":"t3","status":{"msg":"x"}}]}"#
        guard case let .snapshot(_, terminals) = parseFeedLine(line) else { return XCTFail("应解析为快照") }
        XCTAssertEqual(terminals.map(\.address), ["t1", "t3"])
        XCTAssertEqual(terminals[1].status?.state, "unknown")
    }
}
