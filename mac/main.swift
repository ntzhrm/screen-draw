// ScreenDraw：驻留在菜单栏（屏幕右上角）的屏幕画笔，在屏幕上随手画、画箭头和方块，框选区域截图。
//
// 点菜单栏图标 →「画笔」「画箭头」或「画方块」进入画图，按住鼠标拖动即可；Esc 结束画图。
// 结束后画好的图形仍留在屏幕上，鼠标可以照常操作下面的程序；「清空全部」把它们去掉。
// 「截图」：按住鼠标拖出矩形，松开就把这块区域（连同上面画的图形）复制到剪贴板；第一次用要允许「屏幕录制」。
// 画图时的按键：P 画笔，A 箭头，R 方块，S 截图，1 红 2 黄 3 蓝，W 粗细（细/中/粗），D 方块边框虚线/实线，⌘Z 撤销，⌫ 清空，Esc 结束。
// 全局快捷键 ⌃⌥A：开始/结束画图；⌃⌥S：截图。

import Carbon.HIToolbox
import Cocoa

enum Tool {
    case arrow
    case rect
    /// 按住鼠标随手画。
    case pen
    /// 截图后贴在屏幕上的图（不是可选的工具）。
    case picture
}

struct Shape {
    var tool: Tool
    var start: CGPoint
    var end: CGPoint
    var color: NSColor
    var colorName: String
    var dashed: Bool
    /// 画的时候选的粗细（Model.widths 的下标）。
    var widthIndex: Int
    /// 画笔经过的点（只有画笔用）。
    var points: [CGPoint] = []
    /// 贴图的图片（只有贴图用），画在 start 到 end 这块区域里。
    var image: NSImage? = nil
}

/// 一档粗细：方块边框、箭头线的线宽和箭头头部的最大长度。
struct PenWidth {
    var name: String
    var rect: CGFloat
    var arrow: CGFloat
    var head: CGFloat
}

final class Model {
    static let shared = Model()
    let colors: [(name: String, color: NSColor)] = [
        ("红", NSColor(srgbRed: 1.00, green: 0.23, blue: 0.19, alpha: 1)),
        ("黄", NSColor(srgbRed: 1.00, green: 0.84, blue: 0.04, alpha: 1)),
        ("蓝", NSColor(srgbRed: 0.04, green: 0.52, blue: 1.00, alpha: 1)),
    ]
    var tool: Tool = .arrow
    var colorIndex = 0
    let widths: [PenWidth] = [
        PenWidth(name: "细", rect: 3, arrow: 4, head: 24),
        PenWidth(name: "中", rect: 5, arrow: 6, head: 30),
        PenWidth(name: "粗", rect: 8, arrow: 10, head: 40),
    ]
    /// 默认「中」。
    var widthIndex = 1
    /// 方块的边框是否虚线。
    var dashed = false
    var drawing = false
    /// 是否在截图（框选区域）状态。
    var shooting = false
    /// 截完后短暂显示的提示；nil 表示不显示。
    var toast: String?
}

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class OverlayView: NSView {
    var shapes: [Shape] = []
    var current: Shape?
    /// 截图时正在拖的选框。
    var selection: (start: CGPoint, end: CGPoint)?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        if Model.shared.drawing {
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if Model.shared.drawing {
            // 几乎看不见的一层底色：保证透明处也能接到鼠标。
            NSColor(white: 0, alpha: 0.01).setFill()
            bounds.fill(using: .sourceOver)
        }
        for shape in shapes {
            render(shape)
        }
        if let shape = current {
            render(shape)
        }
        if let sel = selection {
            drawSelection(OverlayView.rect(sel.start, sel.end))
        }
        if Model.shared.drawing {
            drawHint()
        } else if let toast = Model.shared.toast, window?.frame == NSScreen.screens.first?.frame {
            drawBanner(toast)
        }
    }

    /// 写进 shapes.json 的工具名。
    static func name(of tool: Tool) -> String {
        switch tool {
        case .arrow: return "arrow"
        case .rect: return "rect"
        case .pen: return "pen"
        case .picture: return "image"
        }
    }

    static func rect(_ a: CGPoint, _ b: CGPoint) -> NSRect {
        NSRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    /// 截图选框：深色底线上叠一条白色虚线，深浅背景上都看得清；左上角标出宽×高（像素）。
    private func drawSelection(_ r: NSRect) {
        let dark = NSBezierPath(rect: r)
        dark.lineWidth = 3
        NSColor(white: 0.12, alpha: 1).setStroke()
        dark.stroke()
        let light = NSBezierPath(rect: r)
        light.lineWidth = 1
        let pattern: [CGFloat] = [4, 3]
        light.setLineDash(pattern, count: 2, phase: 0)
        NSColor.white.setStroke()
        light.stroke()
        let scale = window?.backingScaleFactor ?? 1
        let text = "\(Int((r.width * scale).rounded())) × \(Int((r.height * scale).rounded()))"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        var y = r.maxY + 6
        if y + size.height + 4 > bounds.height {
            y = r.maxY - size.height - 8
        }
        let box = NSRect(x: r.minX, y: y, width: size.width + 10, height: size.height + 4)
        NSColor(white: 0, alpha: 0.72).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        (text as NSString).draw(at: NSPoint(x: box.minX + 5, y: box.minY + 2), withAttributes: attrs)
    }

    private func render(_ s: Shape) {
        s.color.setStroke()
        s.color.setFill()
        let w = Model.shared.widths[s.widthIndex]
        switch s.tool {
        case .picture:
            guard let image = s.image else {
                return
            }
            let area = OverlayView.rect(s.start, s.end)
            image.draw(in: area)
            let edge = NSBezierPath(rect: area.insetBy(dx: -0.5, dy: -0.5))
            edge.lineWidth = 1
            NSColor(white: 0.12, alpha: 1).setStroke()
            edge.stroke()
        case .pen:
            if s.points.count < 2 {
                return
            }
            let stroke = NSBezierPath()
            stroke.move(to: s.points[0])
            for p in s.points.dropFirst() {
                stroke.line(to: p)
            }
            stroke.lineWidth = w.arrow
            stroke.lineCapStyle = .round
            stroke.lineJoinStyle = .round
            stroke.stroke()
        case .rect:
            let r = NSRect(
                x: min(s.start.x, s.end.x),
                y: min(s.start.y, s.end.y),
                width: abs(s.end.x - s.start.x),
                height: abs(s.end.y - s.start.y)
            )
            let path = NSBezierPath(rect: r)
            path.lineWidth = w.rect
            if s.dashed {
                // 细线时约 10 像素实线、6 像素空白，线越粗间隔越大。
                let scale = w.rect / 3
                let pattern: [CGFloat] = [10 * scale, 6 * scale]
                path.setLineDash(pattern, count: 2, phase: 0)
            }
            path.stroke()
        case .arrow:
            let dx = s.end.x - s.start.x
            let dy = s.end.y - s.start.y
            let len = hypot(dx, dy)
            if len < 2 {
                return
            }
            let ux = dx / len
            let uy = dy / len
            let head = min(w.head, len * 0.5)
            let half = head * 0.45
            let base = CGPoint(x: s.end.x - ux * head, y: s.end.y - uy * head)
            let line = NSBezierPath()
            line.move(to: s.start)
            line.line(to: base)
            line.lineWidth = w.arrow
            line.lineCapStyle = .round
            line.stroke()
            let tip = NSBezierPath()
            tip.move(to: s.end)
            tip.line(to: CGPoint(x: base.x - uy * half, y: base.y + ux * half))
            tip.line(to: CGPoint(x: base.x + uy * half, y: base.y - ux * half))
            tip.close()
            tip.fill()
        }
    }

    private func drawHint() {
        let m = Model.shared
        if m.shooting {
            drawBanner("截图：按住鼠标拖出要截的区域，松开自动复制到剪贴板      Esc 取消")
            return
        }
        let tool = m.tool == .pen ? "画笔" : (m.tool == .arrow ? "箭头" : "方块")
        let style = m.dashed ? "虚线" : "实线"
        let text = "画图中：\(tool) · \(m.colors[m.colorIndex].name) · \(m.widths[m.widthIndex].name) · 方块\(style)      P 画笔   A 箭头   R 方块   1 红  2 黄  3 蓝   W 粗细   D 虚线/实线   S 截图   ⌘Z 撤销   ⌫ 清空   Esc 结束"
        drawBanner(text)
    }

    /// 屏幕顶部的一条提示。
    private func drawBanner(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let box = NSRect(
            x: (bounds.width - size.width) / 2 - 14,
            y: bounds.height - 80,
            width: size.width + 28,
            height: size.height + 12
        )
        NSColor(white: 0, alpha: 0.72).setFill()
        NSBezierPath(roundedRect: box, xRadius: 8, yRadius: 8).fill()
        (text as NSString).draw(at: NSPoint(x: box.minX + 14, y: box.minY + 6), withAttributes: attrs)
    }

    override func mouseDown(with event: NSEvent) {
        let m = Model.shared
        if !m.drawing {
            return
        }
        let p = convert(event.locationInWindow, from: nil)
        if m.shooting {
            selection = (p, p)
            needsDisplay = true
            return
        }
        let pen = m.colors[m.colorIndex]
        current = Shape(tool: m.tool, start: p, end: p, color: pen.color, colorName: pen.name, dashed: m.dashed, widthIndex: m.widthIndex, points: [p])
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if selection != nil {
            selection?.end = convert(event.locationInWindow, from: nil)
            needsDisplay = true
            return
        }
        if current == nil {
            return
        }
        let p = convert(event.locationInWindow, from: nil)
        current?.end = p
        if current?.tool == .pen, let last = current?.points.last, hypot(p.x - last.x, p.y - last.y) >= 1 {
            current?.points.append(p)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        if let sel = selection {
            let r = OverlayView.rect(sel.start, convert(event.locationInWindow, from: nil))
            selection = nil
            needsDisplay = true
            // 太小当作误点，留在截图状态重新框。
            guard r.width >= 5, r.height >= 5, let frame = window?.frame else {
                return
            }
            // 换成以主屏左上角为原点的屏幕坐标（screencapture 用这个）。
            let top = NSScreen.screens.first?.frame.maxY ?? 0
            let area = CGRect(x: frame.minX + r.minX, y: top - (frame.minY + r.maxY), width: r.width, height: r.height)
            AppDelegate.shared?.takeShot(area, pinOn: self, at: r)
            return
        }
        guard var shape = current else {
            return
        }
        shape.end = convert(event.locationInWindow, from: nil)
        if shape.tool == .pen, let last = shape.points.last, last != shape.end {
            shape.points.append(shape.end)
        }
        current = nil
        // 太小的当作误点，不留图形。画笔看整条线的长度（画个圈时起点终点会重合）。
        if OverlayView.size(of: shape) >= 5 {
            shapes.append(shape)
            AppDelegate.shared?.history.append(self)
            AppDelegate.shared?.exportShapes()
        }
        needsDisplay = true
    }

    /// 图形有多大：画笔是走过的路程，箭头和方块是起点到终点的距离。
    static func size(of s: Shape) -> CGFloat {
        if s.tool != .pen {
            return hypot(s.end.x - s.start.x, s.end.y - s.start.y)
        }
        var total: CGFloat = 0
        for i in s.points.indices.dropFirst() {
            total += hypot(s.points[i].x - s.points[i - 1].x, s.points[i].y - s.points[i - 1].y)
        }
        return total
    }

    override func keyDown(with event: NSEvent) {
        guard let app = AppDelegate.shared else {
            return
        }
        let command = event.modifierFlags.contains(.command)
        switch Int(event.keyCode) {
        case kVK_Escape:
            app.setDrawing(false)
        case kVK_ANSI_Z:
            if command {
                app.undo()
            }
        case kVK_ANSI_P:
            app.pick(tool: .pen)
        case kVK_ANSI_A:
            app.pick(tool: .arrow)
        case kVK_ANSI_R:
            app.pick(tool: .rect)
        case kVK_ANSI_1:
            app.pick(color: 0)
        case kVK_ANSI_2:
            app.pick(color: 1)
        case kVK_ANSI_3:
            app.pick(color: 2)
        case kVK_ANSI_W:
            app.pick(width: (Model.shared.widthIndex + 1) % Model.shared.widths.count)
        case kVK_ANSI_S:
            app.startShot()
        case kVK_ANSI_D:
            app.pick(dashed: !Model.shared.dashed)
        case kVK_Delete:
            app.clearAll()
        default:
            break
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared: AppDelegate?

    let model = Model.shared
    var statusItem: NSStatusItem!
    var windows: [OverlayWindow] = []
    /// 每画一个图形记一次它所在的画布，撤销时从后往前去掉。
    var history: [OverlayView] = []
    var previousApp: NSRunningApplication?
    var hotKey: EventHotKeyRef?
    var shotHotKey: EventHotKeyRef?
    var toastWork: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        buildWindows()
        refresh()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        registerHotKey()
    }

    // MARK: 画布

    private func buildWindows() {
        for window in windows {
            window.orderOut(nil)
        }
        windows = []
        history = []
        for screen in NSScreen.screens {
            let window = OverlayWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.canHide = false
            // 比菜单栏低一级：盖住普通窗口和程序坞，但菜单栏图标照常能点。
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) - 1)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.contentView = OverlayView(frame: NSRect(origin: .zero, size: screen.frame.size))
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    @objc private func screensChanged() {
        let frames = NSScreen.screens.map { $0.frame }
        if frames != windows.map({ $0.frame }) {
            setDrawing(false)
            buildWindows()
        }
    }

    private var views: [OverlayView] {
        windows.compactMap { $0.contentView as? OverlayView }
    }

    // MARK: 状态

    func setDrawing(_ on: Bool) {
        if on == model.drawing {
            refresh()
            return
        }
        model.drawing = on
        if on {
            let front = NSWorkspace.shared.frontmostApplication
            if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                previousApp = front
            }
        }
        for window in windows {
            window.ignoresMouseEvents = !on
            if let view = window.contentView {
                window.invalidateCursorRects(for: view)
            }
        }
        if on {
            NSApp.activate(ignoringOtherApps: true)
            let mouse = NSEvent.mouseLocation
            let target = windows.first(where: { $0.frame.contains(mouse) }) ?? windows.first
            target?.makeKeyAndOrderFront(nil)
            if let view = target?.contentView {
                target?.makeFirstResponder(view)
            }
            for window in windows {
                window.orderFrontRegardless()
            }
        } else {
            model.shooting = false
            for view in views {
                view.current = nil
                view.selection = nil
            }
            // 把键盘还给画图前在用的程序。
            _ = previousApp?.activate(options: [])
            previousApp = nil
        }
        refresh()
    }

    func toggleDrawing() {
        setDrawing(!model.drawing)
    }

    func pick(tool: Tool) {
        model.tool = tool
        model.shooting = false
        for view in views {
            view.selection = nil
        }
        refresh()
    }

    func pick(color: Int) {
        model.colorIndex = color
        refresh()
    }

    func pick(width: Int) {
        model.widthIndex = width
        refresh()
    }

    func pick(dashed: Bool) {
        model.dashed = dashed
        refresh()
    }

    /// 进入截图状态：下一次拖出的矩形就是要截的区域。
    func startShot() {
        model.shooting = true
        for view in views {
            view.current = nil
            view.selection = nil
        }
        setDrawing(true)
    }

    /// 截下屏幕上这块区域（以主屏左上角为原点）放进剪贴板，然后结束画图。
    /// area 用来截图；截好后把图贴回 view 上的 local 这块区域。
    func takeShot(_ area: CGRect, pinOn view: OverlayView, at local: NSRect) {
        setDrawing(false)
        // 先把选框和提示条从屏幕上撤掉，画好的图形留着一起截。
        for view in views {
            view.display()
        }
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            showToast("截图需要「屏幕录制」权限：到 系统设置 → 隐私与安全性 → 屏幕录制 里允许屏幕画笔，再重新打开它", seconds: 6)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            let region = String(format: "%.0f,%.0f,%.0f,%.0f", area.minX, area.minY, area.width, area.height)
            // -x 不放快门声，-c 放进剪贴板，-R 只截这块区域。
            task.arguments = ["-x", "-c", "-R", region]
            task.terminationHandler = { process in
                let ok = process.terminationStatus == 0
                DispatchQueue.main.async {
                    guard ok else {
                        AppDelegate.shared?.showToast("截图失败，请重试")
                        return
                    }
                    AppDelegate.shared?.pin(on: view, at: local)
                    AppDelegate.shared?.showToast("已复制到剪贴板")
                }
            }
            do {
                try task.run()
            } catch {
                self.showToast("截图失败，请重试")
            }
        }
    }

    /// 把剪贴板里刚截的图原位贴在屏幕上，跟画好的图形一样，撤销或清空就去掉。
    func pin(on view: OverlayView, at local: NSRect) {
        guard views.contains(where: { $0 === view }),
              let image = NSPasteboard.general.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage else {
            return
        }
        let shape = Shape(
            tool: .picture,
            start: local.origin,
            end: CGPoint(x: local.maxX, y: local.maxY),
            color: .clear,
            colorName: "",
            dashed: false,
            widthIndex: 0,
            image: image
        )
        view.shapes.append(shape)
        history.append(view)
        refresh()
    }

    func showToast(_ text: String, seconds: Double = 1.5) {
        toastWork?.cancel()
        model.toast = text
        refresh()
        let work = DispatchWorkItem { [weak self] in
            self?.model.toast = nil
            self?.refresh()
        }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func undo() {
        while let view = history.popLast() {
            if !view.shapes.isEmpty {
                view.shapes.removeLast()
                break
            }
        }
        refresh()
    }

    func clearAll() {
        for view in views {
            view.shapes = []
            view.current = nil
        }
        history = []
        refresh()
    }

    /// 状态变了：重画画布、菜单栏图标与菜单。
    private func refresh() {
        for view in views {
            view.needsDisplay = true
        }
        if let button = statusItem.button {
            let name = model.drawing ? "pencil.circle.fill" : "pencil.and.outline"
            if let image = NSImage(systemSymbolName: name, accessibilityDescription: "屏幕画笔") {
                image.isTemplate = true
                button.image = image
                button.title = ""
            } else {
                button.image = nil
                button.title = "画"
            }
            button.contentTintColor = model.drawing ? model.colors[model.colorIndex].color : nil
        }
        statusItem.menu = buildMenu()
        exportShapes()
    }

    /// 把屏幕上的图形记到文件里（坐标以主屏左上角为原点），Claude 读这个文件就知道你画了什么。
    func exportShapes() {
        let dir = NSHomeDirectory() + "/Projects/screen-draw/.dev"
        if !FileManager.default.fileExists(atPath: dir) {
            return
        }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        var list: [[String: Any]] = []
        for window in windows {
            guard let view = window.contentView as? OverlayView else {
                continue
            }
            let origin = window.frame.origin
            for s in view.shapes {
                var entry: [String: Any] = [
                    "tool": OverlayView.name(of: s.tool),
                    "color": s.colorName,
                    "dashed": s.dashed,
                    "width": model.widths[s.widthIndex].name,
                    "x1": Double(origin.x + s.start.x),
                    "y1": Double(top - (origin.y + s.start.y)),
                    "x2": Double(origin.x + s.end.x),
                    "y2": Double(top - (origin.y + s.end.y)),
                ]
                if s.tool == .pen {
                    entry["points"] = s.points.map { [Double(origin.x + $0.x), Double(top - (origin.y + $0.y))] }
                }
                list.append(entry)
            }
        }
        let screens: [[String: Any]] = NSScreen.screens.map { screen in
            [
                "x": Double(screen.frame.minX),
                "y": Double(top - screen.frame.maxY),
                "w": Double(screen.frame.width),
                "h": Double(screen.frame.height),
            ]
        }
        let root: [String: Any] = [
            "updated": ISO8601DateFormatter().string(from: Date()),
            "drawing": model.drawing,
            "screens": screens,
            "shapes": list,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL(fileURLWithPath: dir + "/shapes.json"), options: .atomic)
        }
    }

    // MARK: 菜单

    private func item(_ title: String, _ action: Selector, checked: Bool = false, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        item.tag = tag
        return item
    }

    private func swatch(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3).fill()
            return true
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("画笔", #selector(menuPen), checked: model.drawing && !model.shooting && model.tool == .pen))
        menu.addItem(item("画箭头", #selector(menuArrow), checked: model.drawing && !model.shooting && model.tool == .arrow))
        menu.addItem(item("画方块", #selector(menuRect), checked: model.drawing && !model.shooting && model.tool == .rect))
        menu.addItem(item("截图（框选区域，复制到剪贴板）", #selector(menuShot), checked: model.drawing && model.shooting))
        if model.drawing {
            menu.addItem(item("结束画图（Esc）", #selector(menuStop)))
        }
        menu.addItem(.separator())
        for (index, entry) in model.colors.enumerated() {
            let color = item(entry.name, #selector(menuColor(_:)), checked: model.colorIndex == index, tag: index)
            color.image = swatch(entry.color)
            menu.addItem(color)
        }
        menu.addItem(.separator())
        for (index, entry) in model.widths.enumerated() {
            menu.addItem(item("粗细：\(entry.name)", #selector(menuWidth(_:)), checked: model.widthIndex == index, tag: index))
        }
        menu.addItem(.separator())
        menu.addItem(item("方块边框：实线", #selector(menuSolid), checked: !model.dashed))
        menu.addItem(item("方块边框：虚线", #selector(menuDashed), checked: model.dashed))
        menu.addItem(.separator())
        menu.addItem(item("撤销上一个", #selector(menuUndo)))
        menu.addItem(item("清空全部", #selector(menuClear)))
        menu.addItem(.separator())
        let tip = NSMenuItem(title: "快捷键 ⌃⌥A：开始/结束画图，⌃⌥S：截图", action: nil, keyEquivalent: "")
        tip.isEnabled = false
        menu.addItem(tip)
        menu.addItem(item("退出屏幕画笔", #selector(menuQuit)))
        return menu
    }

    @objc private func menuPen() {
        pick(tool: .pen)
        setDrawing(true)
    }

    @objc private func menuArrow() {
        pick(tool: .arrow)
        setDrawing(true)
    }

    @objc private func menuRect() {
        pick(tool: .rect)
        setDrawing(true)
    }

    @objc private func menuShot() {
        startShot()
    }

    @objc private func menuStop() {
        setDrawing(false)
    }

    @objc private func menuColor(_ sender: NSMenuItem) {
        pick(color: sender.tag)
    }

    @objc private func menuWidth(_ sender: NSMenuItem) {
        pick(width: sender.tag)
    }

    @objc private func menuSolid() {
        pick(dashed: false)
    }

    @objc private func menuDashed() {
        pick(dashed: true)
    }

    @objc private func menuUndo() {
        undo()
    }

    @objc private func menuClear() {
        clearAll()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: 全局快捷键 ⌃⌥A（开始/结束画图）、⌃⌥S（截图）

    private func registerHotKey() {
        let modifiers = UInt32(controlKey | optionKey)
        let drawID = EventHotKeyID(signature: OSType(0x5343_4457), id: 1)
        _ = RegisterEventHotKey(UInt32(kVK_ANSI_A), modifiers, drawID, GetApplicationEventTarget(), 0, &hotKey)
        let shotID = EventHotKeyID(signature: OSType(0x5343_4457), id: 2)
        _ = RegisterEventHotKey(UInt32(kVK_ANSI_S), modifiers, shotID, GetApplicationEventTarget(), 0, &shotHotKey)
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        _ = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                var pressed = EventHotKeyID()
                _ = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &pressed
                )
                let isShot = pressed.id == 2
                DispatchQueue.main.async {
                    if isShot {
                        AppDelegate.shared?.startShot()
                    } else {
                        AppDelegate.shared?.toggleDrawing()
                    }
                }
                return noErr
            },
            1,
            &spec,
            nil,
            nil
        )
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
