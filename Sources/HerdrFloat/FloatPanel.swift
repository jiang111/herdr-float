import AppKit
import HerdrFloatCore
import SwiftUI

/// 全局悬浮面板：不抢焦点，浮在所有窗口之上，所有桌面和全屏 App 里都显示。
/// 按住拖动挪窗口（超过 3pt 才算拖），单击一行交给 onRowClick。
final class FloatPanel: NSPanel {
    var onContentSizeChange: ((CGSize) -> Void)?
    var onRowClick: ((String) -> Void)?
    var onHideRequest: (() -> Void)?
    var onDragEnd: (() -> Void)?

    private let effect = NSVisualEffectView()
    private var hosting: DraggableHostingView<TaskListView>!
    private var dragStart: NSPoint?
    private var dragOrigin: NSPoint?
    private var dragging = false
    private var wantVisible = false

    init(feed: CoreFeed, prefs: Preferences) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: cardWidth, height: 28),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true

        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        contentView = effect

        let root = TaskListView(
            feed: feed,
            prefs: prefs,
            onClick: { [weak self] address in self?.onRowClick?(address) },
            onHide: { [weak self] in self?.onHideRequest?() },
            onSize: { [weak self] size in self?.fit(to: size) }
        )
        hosting = DraggableHostingView(rootView: root)
        hosting.sizingOptions = []
        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        effect.maskImage = Self.roundedMask(radius: 14)
    }

    /// 显示 / 隐藏都用淡入淡出，进出走同一条路径
    /// 淡出没结束又被叫显示时，旧的淡出完成回调不能再把窗口收掉
    func setVisible(_ visible: Bool, animated: Bool = true) {
        wantVisible = visible
        if visible {
            if !isVisible { alphaValue = animated ? 0 : 1 }
            orderFrontRegardless()
            fade(to: 1, animated: animated)
        } else {
            fade(to: 0, animated: animated) { [weak self] in
                guard let self, !self.wantVisible else { return }
                self.orderOut(nil)
            }
        }
    }

    private func fade(to alpha: CGFloat, animated: Bool, then done: (() -> Void)? = nil) {
        guard animated else {
            alphaValue = alpha
            done?()
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = alpha
        }, completionHandler: done)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// 按 SwiftUI 报来的内容尺寸调整大小，保持左上角不动，再通知外面重新摆位置。
    func fit(to raw: CGSize) {
        let size = CGSize(width: ceil(raw.width), height: ceil(raw.height))
        guard size.width > 0, size.height > 0 else { return }
        if size != frame.size {
            let topLeft = NSPoint(x: frame.minX, y: frame.maxY)
            setFrame(NSRect(x: topLeft.x, y: topLeft.y - size.height, width: size.width, height: size.height), display: true)
            effect.maskImage = Self.roundedMask(radius: size.height <= 30 ? size.height / 2 : cardRadius)
            invalidateShadow()
        }
        onContentSizeChange?(size)
    }

    /// 自己跟手拖动：窗口原点 = 按下时的原点 + 指针位移，保留抓取点，1:1 跟随。
    /// 不用 performDrag：它交给窗口服务器跟踪，实测时位移不准、有时不动。
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            dragStart = NSEvent.mouseLocation
            dragOrigin = frame.origin
            dragging = false
        case .leftMouseDragged:
            if let start = dragStart, let origin = dragOrigin {
                let now = NSEvent.mouseLocation
                let dx = now.x - start.x, dy = now.y - start.y
                if !dragging, hypot(dx, dy) > 3 {
                    dragging = true
                    cancelPress()
                }
                if dragging {
                    setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
                    return
                }
            }
        case .leftMouseUp:
            let wasDragging = dragging
            dragStart = nil
            dragOrigin = nil
            dragging = false
            if wasDragging {  // 按下态已在开始拖动时取消，这次松手不算点击
                onDragEnd?()
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }

    /// 补一个落在窗口外的松手：行的按下高亮复位，又不会触发点击
    private func cancelPress() {
        guard let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 0
        ) else { return }
        super.sendEvent(up)
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.set()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// 第一下点击就响应（面板不会成为 key window）。
final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
