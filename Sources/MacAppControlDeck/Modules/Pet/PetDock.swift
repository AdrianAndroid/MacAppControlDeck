import AppKit
import Combine
import SwiftUI

/// 桌宠底部快捷栏的排序方式。
enum PetDockSortMode: String, CaseIterable, Identifiable {
    case frequency
    case manual
    case recent

    var id: String { rawValue }
    var label: String {
        switch self {
        case .frequency: return "点击频率"
        case .manual: return "手动顺序"
        case .recent: return "最近使用"
        }
    }
}

/// 快捷栏设置：排序、冷却、衰减、显示细节。只影响桌宠栏，不改手机面板顺序。
@MainActor
final class PetDockSettings: ObservableObject {
    static let shared = PetDockSettings()

    private enum Key {
        static let enabled = "pet.dock.enabled"
        static let source = "pet.dock.source"
        static let sort = "pet.dock.sort"
        static let cooldown = "pet.dock.cooldownMinutes"
        static let halfLife = "pet.dock.halfLifeDays"
        static let runningDot = "pet.dock.runningDot"
        static let markLast = "pet.dock.markLastClicked"
        static let wrap = "pet.dock.wrap"
    }

    private let defaults: UserDefaults
    private let notifiesCenter: Bool
    private var loading = true

    @Published var enabled: Bool { didSet { save(Key.enabled, enabled) } }
    @Published var source: PetDockSource { didSet { save(Key.source, source.rawValue) } }
    @Published var sortMode: PetDockSortMode { didSet { save(Key.sort, sortMode.rawValue) } }
    @Published var cooldownMinutes: Int { didSet { save(Key.cooldown, cooldownMinutes) } }
    @Published var halfLifeDays: Int { didSet { save(Key.halfLife, halfLifeDays) } }
    @Published var showRunningDot: Bool { didSet { save(Key.runningDot, showRunningDot) } }
    @Published var markLastClicked: Bool { didSet { save(Key.markLast, markLastClicked) } }
    /// 以桌宠宽度为基准换行显示；关闭则单行 + 长按横向拖动滚动。
    @Published var wrapRows: Bool { didSet { save(Key.wrap, wrapRows) } }

    init(defaults: UserDefaults = .standard, notifiesCenter: Bool = true) {
        self.defaults = defaults
        self.notifiesCenter = notifiesCenter
        enabled = defaults.object(forKey: Key.enabled) as? Bool ?? true
        source = PetDockSource(rawValue: defaults.string(forKey: Key.source) ?? "") ?? .deckApps
        sortMode = PetDockSortMode(rawValue: defaults.string(forKey: Key.sort) ?? "") ?? .frequency
        cooldownMinutes = defaults.object(forKey: Key.cooldown) as? Int ?? 30
        halfLifeDays = defaults.object(forKey: Key.halfLife) as? Int ?? 7
        showRunningDot = defaults.object(forKey: Key.runningDot) as? Bool ?? true
        markLastClicked = defaults.object(forKey: Key.markLast) as? Bool ?? true
        wrapRows = defaults.object(forKey: Key.wrap) as? Bool ?? true
        loading = false
    }

    private func save(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
        guard !loading, notifiesCenter else { return }
        PetDockCenter.shared.settingsChanged()
    }
}

/// 启动统计：按 bundleID 记录点击时间戳，用半衰期算权重，最近点过的打折（冷却）。
@MainActor
final class PetDockStats: ObservableObject {
    static let shared = PetDockStats()

    private enum Key {
        static let events = "pet.dock.launchEvents"
        static let lastClicked = "pet.dock.lastClicked"
    }

    private let defaults: UserDefaults
    private(set) var events: [String: [Double]] = [:]
    @Published private(set) var lastClickedID: String?
    private let maxEventsPerApp = 40

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    func record(bundleID: String, at date: Date = Date()) {
        guard !bundleID.isEmpty else { return }
        var list = events[bundleID] ?? []
        list.append(date.timeIntervalSince1970)
        if list.count > maxEventsPerApp { list.removeFirst(list.count - maxEventsPerApp) }
        events[bundleID] = list
        lastClickedID = bundleID
        persist()
    }

    /// 半衰期衰减后的权重；冷却期内再乘 0.4。
    func score(bundleID: String, settings: PetDockSettings = .shared, now: Date = Date()) -> Double {
        guard let list = events[bundleID], !list.isEmpty else { return 0 }
        let nowTS = now.timeIntervalSince1970
        let halfLife = Double(max(1, settings.halfLifeDays)) * 86_400
        var total = 0.0
        for ts in list {
            let age = max(0, nowTS - ts)
            total += pow(0.5, age / halfLife)
        }
        if settings.cooldownMinutes > 0, let last = list.last,
           nowTS - last < Double(settings.cooldownMinutes) * 60 {
            total *= 0.4
        }
        return total
    }

    func isCooling(bundleID: String, settings: PetDockSettings = .shared, now: Date = Date()) -> Bool {
        guard settings.cooldownMinutes > 0,
              let last = events[bundleID]?.last else { return false }
        return now.timeIntervalSince1970 - last < Double(settings.cooldownMinutes) * 60
    }

    func reset() {
        events = [:]
        persist()
        PetDockCenter.shared.statsChanged()
    }

    private func load() {
        lastClickedID = defaults.string(forKey: Key.lastClicked)
        guard let data = defaults.data(forKey: Key.events),
              let decoded = try? JSONDecoder().decode([String: [Double]].self, from: data) else { return }
        events = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(events) {
            defaults.set(data, forKey: Key.events)
        }
        defaults.set(lastClickedID, forKey: Key.lastClicked)
    }

    /// 最近点击的应用退出后取消标记，避免"明明关了还灰着"。
    func clearLastClickedIfNotRunning(running: [NSRunningApplication] = NSWorkspace.shared.runningApplications) {
        guard let id = lastClickedID,
              !running.contains(where: { $0.bundleIdentifier == id })
        else { return }
        lastClickedID = nil
        persist()
    }
}

/// 桌宠快捷栏：独立小窗口贴在桌宠下方，所有皮肤共用。
///
/// 列表来源可以是手机 Deck 的应用按钮，也可以是当前运行中的应用；
/// 排序、点击、悬停与拖动全部复用同一条链路。
@MainActor
final class PetDockCenter {
    static let shared = PetDockCenter()

    private var panel: NSPanel?
    private var hosting: NSHostingView<PetDockView>?
    private var visible = false
    private var petVisible = false
    private var lastPetFrame: NSRect = .zero
    private var lastSize: PetSize = .medium
    private var lastSignature = ""
    private var lastCount = 0
    private var builtSize: PetSize?
    private var builtWidth: CGFloat = -1
    private var builtDockOnly = false
    private var dockOnly = false
    private var dockOnlyWidth: CGFloat = 420
    private var dragOrigin: NSPoint?
    private var dragMouseStart: NSPoint?
    private var dragScreenID: String?

    private var buttonsCancellable: AnyCancellable?

    private init() {
        // 增删应用按钮会改变条宽或让来源从空变为非空，需要重排窗口。
        buttonsCancellable = DeckState.shared.$buttons
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.petVisible else { return }
                self.refreshContent(force: false)
            }
    }

    private var contentApps: [ButtonConfig] {
        PetDockFeed.apps(for: PetDockSettings.shared.source, configured: DeckState.shared.appButtons)
    }

    private func signature(_ apps: [ButtonConfig]) -> String {
        PetDockSettings.shared.source.rawValue + "|" + apps.map(\.id).joined(separator: ",")
    }

    func settingsChanged() {
        syncRootView()
        guard petVisible else { return }
        refreshContent(force: true)
    }

    func statsChanged() {
        syncRootView()
    }

    /// 只在尺寸/宽度变化时重建 SwiftUI 根视图。
    /// 桌宠拖动/缩放会频繁触发 updatePetFrame，无脑重建会把正在进行的点击手势打断。
    private func syncRootView() {
        let width = dockOnly ? dockOnlyWidth : lastPetFrame.width
        if builtSize == lastSize, abs(builtWidth - width) < 0.5, builtDockOnly == dockOnly { return }
        builtSize = lastSize
        builtWidth = width
        builtDockOnly = dockOnly
        hosting?.rootView = PetDockView(size: lastSize, width: width)
    }

    func show(petFrame: NSRect, size: PetSize) {
        lastPetFrame = petFrame
        lastSize = size
        petVisible = true
        AppDockOrdering.shared.resortNow()
        refreshContent(force: true)
    }

    func hide() {
        petVisible = false
        hideDock()
        hideDockOnly()
    }

    // MARK: - 仅快捷栏模式

    var isDockOnlyVisible: Bool { dockOnly && visible }

    /// 进入仅快捷栏模式：隐藏桌宠但保留/创建快捷栏，栏宽沿用传入的桌宠窗口宽度。
    func enterDockOnly(width: CGFloat) {
        dockOnly = true
        petVisible = true
        dockOnlyWidth = max(240, width > 0 ? width : 420)
        dragOrigin = nil
        dragMouseStart = nil
        AppDockOrdering.shared.resortNow()
        refreshContent(force: true)
    }

    func exitDockOnly() {
        guard dockOnly else { return }
        dockOnly = false
        dragOrigin = nil
        builtDockOnly = !dockOnly     // 强制下帧按桌宠宽度重建
        hideDockOnly()
        petVisible = false
    }

    /// 系统拖动结束后调用：把窗口原点按屏幕归一化保存。
    func endDockDrag() {
        defer {
            dragOrigin = nil
            dragMouseStart = nil
        }
        guard dockOnly, let panel else { return }
        let visible = dockOnlyVisibleFrame()
        guard visible.width > 0, visible.height > 0 else { return }
        let anchor = CGPoint(x: (panel.frame.minX - visible.minX) / visible.width,
                             y: (panel.frame.minY - visible.minY) / visible.height)
        PetSettings.shared.saveDockAnchor(anchor, for: dragScreenID ?? dockScreenID())
        PetDockHandlePanel.shared.update(dockFrame: panel.frame)
    }

    // MARK: - 手柄拖动（手柄是独立小面板，拖动时它自己不动，事件不会丢）

    func beginHandleDrag() {
        guard dockOnly, let panel else { return }
        dragOrigin = panel.frame.origin
        dragScreenID = currentDockScreenID(for: panel.frame)
        dragMouseStart = NSEvent.mouseLocation
    }

    func dragHandleWithMouse() {
        guard dockOnly, let panel, let origin = dragOrigin, let start = dragMouseStart else { return }
        let now = NSEvent.mouseLocation
        let visible = dockOnlyVisibleFrame()
        let target = PetDockPlacement.clampOrigin(
            NSPoint(x: origin.x + (now.x - start.x), y: origin.y + (now.y - start.y)),
            dockSize: panel.frame.size,
            visibleFrame: visible)
        panel.setFrameOrigin(target)
        PetDockHandlePanel.shared.update(dockFrame: panel.frame)
    }

    func endHandleDrag() {
        endDockDrag()
    }

    func hideDockOnly() {
        guard dockOnly else { return }
        visible = false
        PetDockTooltip.shared.hide()
        PetDockHandlePanel.shared.hide()
        panel?.orderOut(nil)
    }

    private func dockScreenID() -> String {
        PetGeometry.screenID(for: NSScreen.main ?? NSScreen.screens.first ?? NSScreen.screens[0])
    }

    private func currentDockScreenID(for frame: NSRect) -> String {
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) }
            ?? NSScreen.main
        return screen.map { PetGeometry.screenID(for: $0) } ?? dockScreenID()
    }

    private func dockOnlyVisibleFrame() -> NSRect {
        (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(origin: .zero, size: NSSize(width: 1920, height: 1080))
    }

    /// 悬停提示需要知道快捷栏当前在屏幕上的位置与可滚动偏移。
    var dockFrame: NSRect? { panel?.frame }

    func shutdown() {
        petVisible = false
        hideDock()
        panel = nil
        hosting = nil
        lastSignature = ""
    }

    func updatePetFrame(_ frame: NSRect, size: PetSize) {
        if size == lastSize, frame == lastPetFrame { return }
        lastPetFrame = frame
        lastSize = size
        if visible { relayout(count: lastCount) }
    }

    /// 视图检测到运行列表变化后调用。
    func dockContentChanged() {
        guard petVisible else { return }
        refreshContent(force: false)
    }

    // MARK: - 内容与几何

    /// 按当前来源同步内容与窗口；`force` 用于改设置时无条件重排。
    private func refreshContent(force: Bool) {
        let apps = contentApps
        let signature = signature(apps)
        guard force || signature != lastSignature else { return }
        lastSignature = signature

        guard PetDockSettings.shared.enabled, !apps.isEmpty else {
            hideDock()
            return
        }
        ensurePanel()
        visible = true
        // 运行来源最前面多一格刷新按钮，条宽要把它算进去，否则最后一格会被裁掉。
        relayout(count: PetDockLayout.tileCount(appCount: apps.count,
                                                hasRefresh: PetDockLayout.hasRefresh(source: PetDockSettings.shared.source)))
    }

    private func hideDock() {
        visible = false
        PetDockTooltip.shared.hide()
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        /* 仅栏模式靠手柄 performDrag 移动窗口，必须允许 movable；普通模式窗口位置由桌宠驱动。 */
        panel.isMovable = true
        let hosting = NSHostingView(rootView: PetDockView(size: lastSize, width: lastPetFrame.width))
        builtSize = lastSize
        builtWidth = lastPetFrame.width
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        self.panel = panel
        self.hosting = hosting
    }

    private func relayout(count: Int) {
        if dockOnly { relayoutDockOnly(count: count); return }
        guard let panel else { return }
        PetDockTooltip.shared.hide()
        let metrics = PetDockMetrics(size: lastSize, width: lastPetFrame.width)
        syncRootView()
        lastCount = count
        let wrapped = PetDockSettings.shared.wrapRows
        let dockWidth = metrics.dockWidth(count: count, wrapped: wrapped)
        let dockHeight = metrics.dockHeight(count: count, wrapped: wrapped)
        let size = NSSize(width: dockWidth, height: dockHeight)
        let visible = NSScreen.screens.first { $0.frame.contains(NSPoint(x: lastPetFrame.midX,
                                                                        y: lastPetFrame.midY)) }?
            .visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(origin: .zero, size: NSSize(width: 1920, height: 1080))
        let origin = PetDockPlacement.origin(petFrame: lastPetFrame, dockSize: size, visibleFrame: visible)
        let target = NSRect(origin: origin, size: size)
        if panel.frame != target {
            PetDockTooltip.shared.hide()
            if panel.frame.size != size {
                panel.setFrame(target, display: true)
            } else {
                panel.setFrameOrigin(origin)
            }
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func relayoutDockOnly(count: Int) {
        guard let panel else { return }
        PetDockTooltip.shared.hide()
        let metrics = PetDockMetrics(size: lastSize, width: dockOnlyWidth)
        syncRootView()
        lastCount = count
        let wrapped = PetDockSettings.shared.wrapRows
        let width = metrics.dockWidth(count: count, wrapped: wrapped)
        let contentHeight = metrics.dockHeight(count: count, wrapped: wrapped)
        let size = NSSize(width: width, height: contentHeight)
        let visible = dockOnlyVisibleFrame()

        let origin: NSPoint
        if let saved = PetSettings.shared.savedDockAnchor(for: dockScreenID()), visible.width > 0 {
            origin = PetDockPlacement.clampOrigin(
                NSPoint(x: visible.minX + saved.x * visible.width,
                        y: visible.minY + saved.y * visible.height),
                dockSize: size,
                visibleFrame: visible)
        } else {
            origin = PetDockPlacement.defaultDockOnlyOrigin(dockSize: size, visibleFrame: visible)
        }

        let target = NSRect(origin: origin, size: size)
        if panel.frame != target {
            if panel.frame.size != size {
                panel.setFrame(target, display: true)
            } else {
                panel.setFrameOrigin(origin)
            }
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
        PetDockHandlePanel.shared.show(above: target)
    }
}

/// 快捷栏尺寸：宽度跟随桌宠窗口，高度与图标按档位等比，不再有箭头/页点占位。
struct PetDockMetrics {
    let size: PetSize
    let width: CGFloat

    /// 上下内边距，决定条高；留够 8pt 让运行圆点（略微溢出图标 1pt）完整显示。
    var paddingY: CGFloat { 8 }
    /// 左右内边距，比上下略小一点，贴边更紧凑。
    var paddingX: CGFloat { 4 }
    var tile: CGFloat {
        switch size {
        case .small: return 30
        case .medium: return 36
        case .large: return 42
        }
    }
    /// 鼠标操作，不需要为防误触留大缝；2px 紧贴，视觉更像一条 Dock。
    var spacing: CGFloat { 2 }
    var height: CGFloat { tile + paddingY * 2 }
    var gap: CGFloat { 0 }

    /// 图标不足一屏时的内容宽度（左右各留 paddingX）。
    func contentWidth(count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return CGFloat(count) * tile + CGFloat(count - 1) * spacing + paddingX * 2
    }

    /// 条宽取「内容宽度」与「桌宠窗口宽度」的较小值：图标少时收缩，图标多时撑满靠拖动滚动。
    func dockWidth(count: Int, wrapped: Bool = false) -> CGFloat {
        guard count > 0 else { return 0 }
        if wrapped {
            let cols = CGFloat(columns(count: count))
            let content = cols * tile + (cols - 1) * spacing + paddingX * 2
            return min(width, content)
        }
        return min(width, contentWidth(count: count))
    }

    // MARK: - 换行（以桌宠窗口宽度为基准）

    /// 每行能放几格：按桌宠宽度扣掉左右内边距，至少 1 格。
    func columns(count: Int) -> Int {
        guard count > 0, width > 0 else { return max(1, count) }
        let usable = max(tile, width - paddingX * 2)
        let per = Int(floor((usable + spacing) / (tile + spacing)))
        return max(1, min(count, per))
    }

    func rows(count: Int) -> Int {
        let cols = columns(count: count)
        return Int(ceil(Double(count) / Double(cols)))
    }

    /// 换行后的整体高度：行数 × 格高 + 行距 + 上下内边距。
    func dockHeight(count: Int, wrapped: Bool) -> CGFloat {
        guard wrapped, count > 0 else { return height }
        let r = CGFloat(rows(count: count))
        return r * tile + (r - 1) * spacing + paddingY * 2
    }
}

/// 仅快捷栏模式左上角的四向手柄：独立的小 NSPanel，拖动时只移动快捷栏主面板。
/// 手柄窗口自身不动，mouseDragged 不会像 SwiftUI 手势那样在窗口移动后丢失。
@MainActor
final class PetDockHandlePanel {
    static let shared = PetDockHandlePanel()
    static let size = NSSize(width: 22, height: 22)
    private static let gap: CGFloat = 6
    private static let leading: CGFloat = 4

    private var panel: NSPanel?
    private var view: HandleView?

    func show(above dockFrame: NSRect) {
        guard let panel = ensurePanel() else { return }
        panel.setFrame(Self.frame(dockFrame: dockFrame), display: true)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func update(dockFrame: NSRect) {
        guard let panel, panel.isVisible else { return }
        panel.setFrame(Self.frame(dockFrame: dockFrame), display: true)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    /// 手柄落点：贴快捷栏左上角外侧；顶部放不下时翻到快捷栏下沿左侧。
    static func frame(dockFrame: NSRect) -> NSRect {
        let visible = (NSScreen.screens.first { $0.frame.contains(NSPoint(x: dockFrame.midX, y: dockFrame.midY)) }?
            .visibleFrame) ?? NSRect(origin: .zero, size: NSSize(width: 1920, height: 1080))
        var x = dockFrame.minX + leading
        x = max(visible.minX + 4, min(x, visible.maxX - size.width - 4))
        var y = dockFrame.maxY + gap
        if y + size.height > visible.maxY - 4 {
            y = dockFrame.minY - size.height - gap
        }
        y = max(visible.minY + 4, min(y, visible.maxY - size.height - 4))
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    private func ensurePanel() -> NSPanel? {
        if let panel { return panel }
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        let view = HandleView()
        panel.contentView = view
        self.panel = panel
        self.view = view
        return panel
    }

    final class HandleView: NSView {
        private var hovering = false {
            didSet { needsDisplay = true }
        }
        private var tracking: NSTrackingArea?

        override var acceptsFirstResponder: Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracking { removeTrackingArea(tracking) }
            let area = NSTrackingArea(rect: bounds,
                                      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                      owner: self)
            addTrackingArea(area)
            tracking = area
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            let local = superview.map { convert(point, from: $0) } ?? point
            return bounds.contains(local) ? self : nil
        }

        override func mouseDown(with event: NSEvent) {
            NSCursor.closedHand.push()
            PetDockCenter.shared.beginHandleDrag()
        }

        override func mouseDragged(with event: NSEvent) {
            PetDockCenter.shared.dragHandleWithMouse()
        }

        override func mouseUp(with event: NSEvent) {
            NSCursor.pop()
            PetDockCenter.shared.endHandleDrag()
        }

        override func mouseEntered(with event: NSEvent) {
            hovering = true
        }

        override func mouseExited(with event: NSEvent) {
            hovering = false
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
            let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
            NSColor.black.withAlphaComponent(hovering ? 0.4 : 0.24).setFill()
            path.fill()
            NSColor.white.withAlphaComponent(0.16).setStroke()
            path.lineWidth = 1
            path.stroke()

            guard let base = NSImage(systemSymbolName: "arrow.up.and.down.and.arrow.left.and.right",
                                      accessibilityDescription: nil) else { return }
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
                .applying(.init(paletteColors: [NSColor.white.withAlphaComponent(hovering ? 0.95 : 0.62)]))
            guard let tinted = base.withSymbolConfiguration(config) else { return }
            let size = tinted.size
            let target = NSRect(x: rect.midX - size.width / 2,
                                y: rect.midY - size.height / 2,
                                width: size.width,
                                height: size.height)
            tinted.draw(in: target)
        }
    }
}
