import XCTest
@testable import HerdrFloatCore

final class PlacePartsTests: XCTestCase {
    func testSplitsSpaceAndTab() {
        XCTAssertEqual(placeParts("一体机后期处理库 / orbis_pp › App与Server使用教程"), PlaceParts(title: "App与Server使用教程", space: "一体机后期处理库"))
        XCTAssertEqual(placeParts("Orbis 生产检测 / orbis_product › flow-review › 命令整体流程"), PlaceParts(title: "命令整体流程", space: "Orbis 生产检测"))
    }

    func testNoTabSegment() {
        XCTAssertEqual(placeParts("~ / herdr 任务完成通知"), PlaceParts(title: "herdr 任务完成通知", space: "~"))
        XCTAssertEqual(placeParts("synview / develop"), PlaceParts(title: "develop", space: "synview"))
    }

    func testPlainText() {
        XCTAssertEqual(placeParts("t9"), PlaceParts(title: "t9", space: nil))
        XCTAssertEqual(placeParts("A › B"), PlaceParts(title: "B", space: nil))
    }
}
