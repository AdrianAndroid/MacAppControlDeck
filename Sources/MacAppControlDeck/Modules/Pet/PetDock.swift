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
    private var barDragMonitor: Any?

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
        hosting?.rootView = PetDockView(size: lastSize, width: width, dockOnly: dockOnly)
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
    }

    // MARK: - 整条栏拖动（仅栏模式下栏内任意位置按下都能拖，图标点击不受影响）

    /// 本次按下是否已越过阈值变成拖动：为 true 时图标点击不再触发，直到下一次按下才复位。
    private(set) var isBarDragging = false

    var barDragSwallowsClick: Bool { isBarDragging }

    /// 监听快捷栏上的左键事件来移动窗口，事件原样返回，不影响 SwiftUI 的点击与右键菜单。
    private func ensureBarDragMonitor() {
        guard barDragMonitor == nil else { return }
        barDragMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) {
            [weak self] event in
            self?.handleBarMouseEvent(event)
            return event
        }
    }

    private func handleBarMouseEvent(_ event: NSEvent) {
        guard dockOnly, let panel else { return }
        switch event.type {
        case .leftMouseDown:
            guard event.window === panel else { return }
            beginBarDrag()
        case .leftMouseDragged:
            guard dragMouseStart != nil else { return }
            dragBarWithMouse()
        case .leftMouseUp:
            guard dragMouseStart != nil else { return }
            endBarDrag()
        default:
            break
        }
    }

    func beginBarDrag() {
        guard dockOnly, let panel else { return }
        guard PetDockBarDrag.arms(dockOnly: true) else { return }
        isBarDragging = false
        dragOrigin = panel.frame.origin
        dragScreenID = currentDockScreenID(for: panel.frame)
        dragMouseStart = NSEvent.mouseLocation
    }

    func dragBarWithMouse() {
        guard dockOnly, let panel, let origin = dragOrigin, let start = dragMouseStart else { return }
        let now = NSEvent.mouseLocation
        let delta = CGPoint(x: now.x - start.x, y: now.y - start.y)
        if !isBarDragging {
            guard PetDockBarDrag.exceededThreshold(from: start, to: now) else { return }
            isBarDragging = true
            PetDockTooltip.shared.hide()
        }
        let visible = dockOnlyVisibleFrame()
        let target = PetDockPlacement.clampOrigin(
            NSPoint(x: origin.x + delta.x, y: origin.y + delta.y),
            dockSize: panel.frame.size,
            visibleFrame: visible)
        panel.setFrameOrigin(target)
    }

    func endBarDrag() {
        defer {
            dragOrigin = nil
            dragMouseStart = nil
        }
        guard isBarDragging else { return }
        endDockDrag()
        /* isBarDragging 保持到下一次 mouseDown 才复位：SwiftUI 的点击可能在 mouseUp 之后才回调，
           提前复位会让「从图标拖走整条栏」顺手把应用打开。 */
    }

    func hideDockOnly() {
        guard dockOnly else { return }
        visible = false
        PetDockTooltip.shared.hide()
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
        if let barDragMonitor { NSEvent.removeMonitor(barDragMonitor) }
        barDragMonitor = nil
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
        /* 仅栏模式由拖动条 / 整条栏拖动按屏幕坐标移动窗口；普通模式窗口位置由桌宠驱动。 */
        panel.isMovable = true
        let hosting = PetDockHostingView(rootView: PetDockView(size: lastSize,
                                                              width: lastPetFrame.width,
                                                              dockOnly: dockOnly))
        builtSize = lastSize
        builtWidth = lastPetFrame.width
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.backgroundColor = NSColor.clear.cgColor
        self.panel = panel
        self.hosting = hosting
        ensureBarDragMonitor()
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
        // 单行溢出模式才需要横向滚动；换行模式把偏移复位。
        PetDockScroll.shared.setLimit(wrapped ? 0 : max(0, metrics.contentWidth(count: count) - dockWidth))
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
        PetDockScroll.shared.setLimit(wrapped ? 0 : max(0, metrics.contentWidth(count: count) - width))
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

/// 整条栏拖动的判定规则：只有「仅快捷栏」形态允许整条栏跟手移动。
enum PetDockBarDrag {
    /// 小于该位移仍算点击，不移动整条栏。
    static let threshold: CGFloat = 4

    static func arms(dockOnly: Bool) -> Bool {
        dockOnly
    }

    static func exceededThreshold(from start: CGPoint, to current: CGPoint) -> Bool {
        hypot(current.x - start.x, current.y - start.y) >= threshold
    }
}

/// 单行溢出模式的横向滚动量：滚轮 / 触控板与长按横向拖动共用一份状态。
@MainActor
final class PetDockScroll: ObservableObject {
    static let shared = PetDockScroll()

    @Published private(set) var offset: CGFloat = 0
    private var limit: CGFloat = 0

    /// 内容超出栏宽的部分（负数方向）；换行模式传 0。
    func setLimit(_ value: CGFloat) {
        let next = Swift.max(0, value)
        guard abs(next - limit) > 0.5 else { return }
        limit = next
        setOffset(offset)
    }

    /// 偏移永远落在 `-limit ... 0`。
    func setOffset(_ value: CGFloat) {
        let next = Swift.min(0, Swift.max(-limit, value))
        guard next != offset else { return }
        offset = next
    }

    func scroll(by delta: CGFloat) {
        setOffset(offset + delta)
    }

    func reset() {
        limit = 0
        offset = 0
    }
}

/// 快捷栏内容宿主：只接管滚轮，鼠标点击 / 拖动仍由 SwiftUI 与快捷栏自己的事件监听处理。
final class PetDockHostingView: NSHostingView<PetDockView> {
    /// 单行溢出模式用滚轮 / 触控板横向滚动图标，不再靠横向长按拖动。
    override func scrollWheel(with event: NSEvent) {
        guard !PetDockSettings.shared.wrapRows else {
            super.scrollWheel(with: event)
            return
        }
        let dx = abs(event.scrollingDeltaX) >= abs(event.scrollingDeltaY)
            ? event.scrollingDeltaX
            : event.scrollingDeltaY
        PetDockScroll.shared.scroll(by: -dx)
    }
}
