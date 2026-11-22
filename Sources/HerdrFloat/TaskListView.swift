import AppKit
import HerdrFloatCore
import SwiftUI

// 视觉规格（按 apple-design 定）：
// - 卡片：宽 320，连续圆角 14，系统材质 + 0.5pt 描边，跟随系统深浅色
// - 顶栏 28pt：「Herdr」+ 各状态计数 + 隐藏按钮（不用记快捷键也能收起）
// - 行 50pt：左侧状态符号（等你=橙色感叹号，干活=系统小转圈，完成=绿色对勾，不只靠颜色区分），
//   主标题用最具体的标签名，第二行是「空间 · 进度」；行之间不用分割线，用间距和悬停/按下的圆角高亮
// - 列表增删用临界阻尼弹簧（response 0.35，damping 1），系统开了「减弱动态效果」就只淡入淡出

let cardWidth: CGFloat = 320
let cardRadius: CGFloat = 14
let headerHeight: CGFloat = 28
let maxVisibleRows = 6
private let listPadding: CGFloat = 6

/// 标准：320 宽、每行两行字；大：380 宽，标题行带空间名，进度原文最多两行
struct CardLayout {
    let width: CGFloat
    let rowHeight: CGFloat
    let large: Bool
    static let standard = CardLayout(width: cardWidth, rowHeight: 50, large: false)
    static let large = CardLayout(width: 380, rowHeight: 62, large: true)
}

struct TaskListView: View {
    @ObservedObject var feed: CoreFeed
    @ObservedObject var prefs: Preferences
    @ObservedObject var hover: HoverState
    var onClick: (String) -> Void
    var onHide: () -> Void
    var onSize: (CGSize) -> Void

    var body: some View {
        // 内容按理想尺寸排版，尺寸一变就报给面板调整窗口大小
        content
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { onSize($0) }
    }

    @ViewBuilder
    private var content: some View {
        let tasks = prefs.filter.apply(classify(Array(feed.terminals.values)))
        if !feed.connected {
            CapsuleLabel(text: "Herdr · 未连接", symbol: "bolt.horizontal.circle", tint: .secondary)
        } else if tasks.isEmpty {
            CapsuleLabel(text: "Herdr · 空闲", symbol: "checkmark.circle", tint: .green)
        } else if prefs.style == .mini && !hover.inside {
            MiniCapsule(counts: countTasks(tasks))
        } else {
            Card(tasks: tasks, layout: prefs.style == .large ? .large : .standard, onClick: onClick, onHide: onHide)
        }
    }
}

// MARK: - 卡片

private struct Card: View {
    let tasks: [AgentTask]
    let layout: CardLayout
    let onClick: (String) -> Void
    let onHide: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Header(tasks: tasks, onHide: onHide)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                rows(now: context.date)
            }
        }
        .frame(width: layout.width)
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
        )
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.35, dampingFraction: 1), value: tasks.map(\.id))
    }

    @ViewBuilder
    private func rows(now: Date) -> some View {
        let stack = VStack(spacing: 2) {
            ForEach(tasks) { task in
                Button { onClick(task.id) } label: { TaskRow(task: task, now: now, layout: layout) }
                    .buttonStyle(RowButtonStyle())
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, listPadding)
        .padding(.bottom, listPadding)

        if tasks.count > maxVisibleRows {
            ScrollView(.vertical, showsIndicators: false) { stack }
                .frame(height: CGFloat(maxVisibleRows) * (layout.rowHeight + 2) + listPadding)
        } else {
            stack
        }
    }
}

private struct Header: View {
    let tasks: [AgentTask]
    let onHide: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("Herdr")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            count(.blocked, "等你", .orange)
            count(.working, "进行中", .blue)
            count(.finished, "完成", .green)
            Button(action: onHide) {
                Image(systemName: "minus")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("隐藏（⌃⌥H）")
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(height: headerHeight)
    }

    @ViewBuilder
    private func count(_ kind: TaskKind, _ label: String, _ color: Color) -> some View {
        let n = tasks.filter { $0.kind == kind }.count
        if n > 0 {
            HStack(spacing: 3) {
                Circle().fill(color).frame(width: 5, height: 5)
                Text("\(n) \(label)")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 行

private struct TaskRow: View {
    let task: AgentTask
    let now: Date
    let layout: CardLayout

    var body: some View {
        let parts = placeParts(task.place)
        HStack(alignment: layout.large ? .top : .center, spacing: 10) {
            StatusGlyph(kind: task.kind)
                .frame(width: 16)
                .padding(.top, layout.large ? 2 : 0)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    AgentIconView(key: task.iconKey)
                    Text(parts.title)
                        .font(.system(size: layout.large ? 13 : 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if layout.large, let space = parts.space, !space.isEmpty {
                        Text(space)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 6)
                    Text(elapsed)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .layoutPriority(1)
                }
                if layout.large {
                    // 大：进度原文最多两行
                    Text(task.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary.opacity(0.8))
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(subtitle(parts))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .padding(.vertical, layout.large ? 8 : 0)
        }
        .padding(.horizontal, 8)
        .frame(height: layout.rowHeight, alignment: layout.large ? .top : .center)
        .contentShape(Rectangle())
        .help("\(task.appName) · \(task.place)\n\(task.detail)")
    }

    private func subtitle(_ parts: PlaceParts) -> String {
        guard let space = parts.space, !space.isEmpty else { return task.detail }
        return "\(space) · \(task.detail)"
    }

    private var elapsed: String {
        guard let since = task.since else { return "" }
        let text = formatElapsed(now.timeIntervalSince(since))
        return task.kind == .finished ? "\(text)前" : text
    }
}

/// 程序图标；单色图标（currentColor）当模板图，跟随文字颜色，深色下不会是黑的
private struct AgentIconView: View {
    let key: String

    var body: some View {
        let icon = AgentIcon.image(key)
        Image(nsImage: icon.image)
            .renderingMode(icon.template ? .template : .original)
            .resizable()
            .interpolation(.high)
            .foregroundStyle(.secondary)
            .frame(width: 13, height: 13)
    }
}

/// 迷你：只显示各状态数量的胶囊，鼠标移上去展开成标准卡片
private struct MiniCapsule: View {
    let counts: TaskCounts

    var body: some View {
        HStack(spacing: 12) {
            chip(counts.blocked, "exclamationmark.circle.fill", .orange, "等你")
            chip(counts.working, "circle.dotted.circle", .blue, "进行中")
            chip(counts.finished, "checkmark.circle.fill", .green, "完成")
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
        .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .fixedSize()
        .help("等你处理 \(counts.blocked) · 进行中 \(counts.working) · 刚完成 \(counts.finished)")
    }

    @ViewBuilder
    private func chip(_ n: Int, _ symbol: String, _ color: Color, _ label: String) -> some View {
        if n > 0 {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(color)
                Text("\(n)")
                    .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StatusGlyph: View {
    let kind: TaskKind

    var body: some View {
        switch kind {
        case .blocked:
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(.white, .orange)
        case .working:
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.75)
                .frame(width: 16, height: 16)
        case .finished:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(.white, .green)
        }
    }
}

/// 按下立刻高亮（不等松手），悬停时淡淡一层
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration)
    }

    private struct RowBody: View {
        let configuration: Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.06 : 0))
                )
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .onHover { hovering = $0 }
        }
    }
}

// MARK: - 胶囊

private struct CapsuleLabel: View {
    let text: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 14)
        .frame(height: 32)
        .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .fixedSize()
    }
}

/// Herdr 的程序图标：~/.config/herdr-app/icons/<key>.svg，找不到用 agent.svg。
/// 用 currentColor 的单色图标标成模板图。
enum AgentIcon {
    private static var cache: [String: (image: NSImage, template: Bool)] = [:]

    static func image(_ key: String) -> (image: NSImage, template: Bool) {
        if let hit = cache[key] { return hit }
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/herdr-app/icons")
        var result: (image: NSImage, template: Bool) = (NSImage(systemSymbolName: "sparkle", accessibilityDescription: nil) ?? NSImage(), true)
        for name in [key, "agent"] {
            let url = dir.appendingPathComponent("\(name).svg")
            if let image = NSImage(contentsOf: url) {
                let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                result = (image, svgUsesCurrentColor(text))
                break
            }
        }
        cache[key] = result
        return result
    }
}
