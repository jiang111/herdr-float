// 生成 App 图标：Resources/AppIcon.icns（以及 1024 预览图 Resources/AppIcon.png）
// 用法：swift scripts/make-icon.swift
// 造型按 macOS 图标网格：1024 画布里 824 的圆角方块，深靛蓝渐变底，三张叠放的卡片，
// 最前面那张上有橙 / 蓝 / 绿三个状态点（等你处理 / 进行中 / 刚完成）。
import AppKit

func render(size: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
        let s = size / 1024
        let ctx = NSGraphicsContext.current!.cgContext

        // 底：圆角方块 + 投影
        let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
        let bodyPath = CGPath(roundedRect: body, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 28 * s, color: NSColor.black.withAlphaComponent(0.35).cgColor)
        ctx.addPath(bodyPath)
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(bodyPath)
        ctx.clip()
        let colors = [NSColor(red: 0.20, green: 0.24, blue: 0.62, alpha: 1).cgColor,
                      NSColor(red: 0.07, green: 0.09, blue: 0.27, alpha: 1).cgColor] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
        // 上沿一圈柔和的高光（渐变，没有硬边）
        let shine = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [NSColor.white.withAlphaComponent(0.10).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
                               locations: [0, 1])!
        ctx.drawLinearGradient(shine, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.midY), options: [])
        ctx.restoreGState()

        // 三张叠放的卡片（后面的更窄更淡）
        func card(_ rect: CGRect, alpha: CGFloat) {
            let path = CGPath(roundedRect: rect, cornerWidth: 46 * s, cornerHeight: 46 * s, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -6 * s), blur: 18 * s, color: NSColor.black.withAlphaComponent(0.25).cgColor)
            ctx.addPath(path)
            ctx.setFillColor(NSColor.white.withAlphaComponent(alpha).cgColor)
            ctx.fillPath()
            ctx.restoreGState()
        }
        card(CGRect(x: 312 * s, y: 600 * s, width: 400 * s, height: 120 * s), alpha: 0.35)
        card(CGRect(x: 272 * s, y: 520 * s, width: 480 * s, height: 140 * s), alpha: 0.6)
        let front = CGRect(x: 232 * s, y: 300 * s, width: 560 * s, height: 280 * s)
        card(front, alpha: 0.97)

        // 前卡片上的三行：状态点 + 一条灰色「文字」
        let dots: [NSColor] = [.systemOrange, .systemBlue, .systemGreen]
        for (i, color) in dots.enumerated() {
            let cy = front.maxY - (70 + CGFloat(i) * 70) * s
            ctx.setFillColor(color.cgColor)
            ctx.fillEllipse(in: CGRect(x: front.minX + 50 * s, y: cy - 20 * s, width: 40 * s, height: 40 * s))
            ctx.setFillColor(NSColor(white: 0.55, alpha: 0.55).cgColor)
            let bar = CGRect(x: front.minX + 115 * s, y: cy - 12 * s, width: (i == 1 ? 300 : 360) * s, height: 24 * s)
            ctx.addPath(CGPath(roundedRect: bar, cornerWidth: 12 * s, cornerHeight: 12 * s, transform: nil))
            ctx.fillPath()
        }
        return true
    }
}

func png(_ image: NSImage, pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try png(render(size: CGFloat(px)), pixels: px).write(to: iconset.appendingPathComponent(name))
    }
}
try png(render(size: 1024), pixels: 1024).write(to: root.appendingPathComponent("Resources/AppIcon.png"))
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try p.run()
p.waitUntilExit()
print(p.terminationStatus == 0 ? "已生成 Resources/AppIcon.icns" : "iconutil 失败")
