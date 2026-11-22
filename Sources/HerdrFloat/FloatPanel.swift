import AppKit
import Combine
import HerdrFloatCore
import SwiftUI

/// 鼠标是否在悬浮窗上：迷你样式据此展开，「鼠标不在时变淡」据此调透明度。
/// 移入立即生效；移出延迟 0.25 秒，避免划过边缘时来回闪。
@MainActor
final class HoverState: ObservableObject {
    @Published private(set) var inside = false
    private var pendingExit: DispatchWorkItem?

    func set(_ value: Bool) {
        pendingExit?.cancel()
        if value {
            if !inside { inside = true }
        } else {
            let work = DispatchWorkItem { [weak self] in self?.inside = false }
            pendingExit = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }
}

/// 全局悬浮面板：不抢焦点，浮在所有窗口之上，所有桌面和全屏 App 里都显示。
/// 按住拖动挪窗口（超过 3pt 才算拖），单击一行交给 onRowClick。
final class FloatPanel: NSPanel {
    var onContentSizeChange: ((CGSize) -> Void)?
    var onRowClick: ((String) -> Void)?
    var onHideRequest: (() -> Void)?
    var onDragEnd: (() -> Void)?

    let hover = HoverState()

    /// 透明度输入：有等你处理 / 有进行中的任务、三档透明度。改了立即生效（菜单里拖滑块要实时看到）
    var hasBlocked = false { didSet { if hasBlocked != oldValue { updateAlpha(animated: true) } } }
    var hasActive = false { didSet { if hasActive != oldValue { updateAlpha(animated: true) } } }
    var levels = OpacityLevels(working: 0.7, idle: 0.5) { didSet { if levels != oldValue { updateAlpha(animated: false) } } }
    /// 背景毛玻璃浓淡：只影响底，不影响文字
    var glassOpacity: CGFloat = 1 { didSet { effect.alphaValue = glassOpacity } }

    private let container = TrackingView()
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
        allowsToolTipsWhenApplicationIsInactive = true  // App 从不激活，不开的话悬停提示永远不出来

        // 层次：容器（跟踪鼠标、保留一层几乎看不见的底，背景调到全透明时也能点和拖）→ 毛玻璃 → 内容
        container.onHover = { [weak self] inside in
            self?.hover.set(inside)
        }
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.01).cgColor
        container.layer?.cornerCurve = .continuous
        container.layer?.cornerRadius = 14
        contentView = container

        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.frame = container.bounds
        effect.autoresizingMask = [.width, .height]
        container.addSubview(effect)

        let root = TaskListView(
            feed: feed,
            prefs: prefs,
            hover: hover,
            onClick: { [weak self] address in self?.onRowClick?(address) },
            onHide: { [weak self] in self?.onHideRequest?() },
            onSize: { [weak self] size in self?.fit(to: size) }
        )
        hosting = DraggableHostingView(rootView: root)
        hosting.sizingOptions = []
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        effect.maskImage = Self.roundedMask(radius: 14)

        hoverObservation = hover.$inside.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateAlpha(animated: true) }
        }
    }

    private var hoverObservation: Any?

    /// 当前应有的整体透明度（见 panelOpacity）
    private var restingAlpha: CGFloat {
        CGFloat(panelOpacity(hovering: hover.inside, hasBlocked: hasBlocked, hasActive: hasActive, levels: levels))
    }

    private func updateAlpha(animated: Bool) {
        guard wantVisible else { return }
        fade(to: restingAlpha, animated: animated, duration: 0.2)
    }

    /// 显示 / 隐藏都用淡入淡出，进出走同一条路径
    /// 淡出没结束又被叫显示时，旧的淡出完成回调不能再把窗口收掉
    func setVisible(_ visible: Bool, animated: Bool = true) {
        wantVisible = visible
        if visible {
            if !isVisible { alphaValue = animated ? 0 : restingAlpha }
            orderFrontRegardless()
            // 窗口出现在静止的指针下面时系统不发 mouseEntered，自己补一次
            if frame.contains(NSEvent.mouseLocation) { hover.set(true) }
            fade(to: restingAlpha, animated: animated)
        } else {
            fade(to: 0, animated: animated) { [weak self] in
                guard let self, !self.wantVisible else { return }
                self.orderOut(nil)
            }
        }
    }

    private func fade(to alpha: CGFloat, animated: Bool, duration: TimeInterval = 0.18, then done: (() -> Void)? = nil) {
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || alpha == 0 || alpha == 1 else {
            alphaValue = alpha
            done?()
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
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
            let radius = size.height <= 34 ? size.height / 2 : cardRadius
            effect.maskImage = Self.roundedMask(radius: radius)
            container.layer?.cornerRadius = radius
            invalidateShadow()
            if isVisible && frame.contains(NSEvent.mouseLocation) { hover.set(true) }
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

/// 鼠标进出跟踪（App 不激活时也要生效，所以用 activeAlways）
final class TrackingView: NSView {
    var onHover: ((Bool) -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
}

/// 第一下点击就响应（面板不会成为 key window）。
final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
