import XCTest
@testable import HerdrFloatCore

final class ScreenMathTests: XCTestCase {
    private let main = ScreenInfo(id: 1, name: "内建视网膜显示器", visible: CGRect(x: 0, y: 0, width: 1512, height: 944), isMain: true)
    private let dell = ScreenInfo(id: 2, name: "DELL U2720Q", visible: CGRect(x: 1512, y: 0, width: 2560, height: 1415), isMain: false)

    func testPickFallsBackToMain() {
        XCTAssertEqual(pickScreen(savedID: 7, savedName: nil, among: [dell, main]), main)
        XCTAssertNil(pickScreen(savedID: 1, savedName: nil, among: []))
    }

    func testPickReturnsWhenBack() {
        XCTAssertEqual(pickScreen(savedID: 2, savedName: nil, among: [main, dell]), dell)
        XCTAssertEqual(pickScreen(savedID: 99, savedName: "DELL U2720Q", among: [main, dell]), dell)
    }

    func testOriginDefaultTopRight() {
        XCTAssertEqual(origin(size: CGSize(width: 320, height: 100), offset: nil, in: main.visible), CGPoint(x: 1168, y: 820))
    }

    func testOriginRoundTrip() {
        let frame = CGRect(x: 1700, y: 300, width: 320, height: 180)
        let off = offset(of: frame, in: dell.visible)
        XCTAssertEqual(origin(size: frame.size, offset: off, in: dell.visible), frame.origin)
    }

    func testOriginClampedInsideVisible() {
        let size = CGSize(width: 320, height: 100)
        let o = origin(size: size, offset: PanelOffset(x: 5000, y: 5000, fromRight: false), in: main.visible)
        XCTAssertLessThanOrEqual(o.x + size.width, main.visible.maxX)
        XCTAssertGreaterThanOrEqual(o.y, main.visible.minY)
        let neg = origin(size: size, offset: PanelOffset(x: -500, y: -500, fromRight: true), in: main.visible)
        XCTAssertGreaterThanOrEqual(neg.x, main.visible.minX)
        XCTAssertLessThanOrEqual(neg.y + size.height, main.visible.maxY)
    }

    func testTopLeftStaysWhenHeightChanges() {
        let off = PanelOffset(x: 40, y: 60, fromRight: false)
        let a = origin(size: CGSize(width: 320, height: 100), offset: off, in: main.visible)
        let b = origin(size: CGSize(width: 320, height: 300), offset: off, in: main.visible)
        XCTAssertEqual(a.y + 100, b.y + 300)
        XCTAssertEqual(a.x, b.x)
    }

    /// 靠右的窗口变宽（迷你胶囊展开）时右边缘不动，往左长
    func testRightAnchoredKeepsRightEdge() {
        let off = PanelOffset(x: 24, y: 24, fromRight: true)
        let small = origin(size: CGSize(width: 50, height: 28), offset: off, in: main.visible)
        let wide = origin(size: CGSize(width: 320, height: 84), offset: off, in: main.visible)
        XCTAssertEqual(small.x + 50, wide.x + 320)
        XCTAssertEqual(small.x + 50, main.visible.maxX - 24)
    }

    /// 窗口在屏幕右半边就按右边缘记，左半边按左边缘记
    func testOffsetPicksNearerSide() {
        XCTAssertEqual(offset(of: CGRect(x: 1100, y: 800, width: 320, height: 84), in: main.visible), PanelOffset(x: 92, y: 60, fromRight: true))
        XCTAssertEqual(offset(of: CGRect(x: 100, y: 800, width: 320, height: 84), in: main.visible), PanelOffset(x: 100, y: 60, fromRight: false))
    }

    // 拖完松手后的决定：目标屏在线就改成落点屏；目标屏被拔掉（正临时放在主屏）就只存偏移、不改目标
    func testDropSetsTargetWhenTargetConnected() {
        let d = dropDecision(savedID: 2, savedName: nil, screens: [main, dell], dropScreenID: 1)
        XCTAssertEqual(d.newTargetID, 1)
        XCTAssertEqual(d.offsetScreenID, 1)
    }

    func testDropKeepsTargetDuringFallback() {
        let d = dropDecision(savedID: 2, savedName: "DELL U2720Q", screens: [main], dropScreenID: 1)
        XCTAssertNil(d.newTargetID)
        XCTAssertEqual(d.offsetScreenID, 1)
    }

    func testDropWithoutSavedTarget() {
        XCTAssertEqual(dropDecision(savedID: nil, savedName: nil, screens: [main, dell], dropScreenID: 2).newTargetID, 2)
    }

    func testDropTargetMatchedByName() {
        XCTAssertEqual(dropDecision(savedID: 99, savedName: "DELL U2720Q", screens: [main, dell], dropScreenID: 1).newTargetID, 1)
    }
}
