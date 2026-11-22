import AppKit
import HerdrFloatCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let feed = CoreFeed()
    private var panel: FloatPanel!

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = FloatPanel(feed: feed)
        panel.onContentSizeChange = { [weak self] _ in self?.placeTopRight() }
        panel.onRowClick = { address in NSLog("HerdrFloat: 点击 \(address)") }
        panel.onHideRequest = { [weak self] in self?.panel.setVisible(false) }
        feed.start()
        placeTopRight()
        panel.setVisible(true)
    }

    private func placeTopRight() {
        guard let screen = NSScreen.main else { return }
        panel.setFrameOrigin(origin(size: panel.frame.size, offset: nil, in: screen.visibleFrame))
    }
}
