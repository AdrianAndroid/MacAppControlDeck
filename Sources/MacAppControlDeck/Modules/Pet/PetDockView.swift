import AppKit
import Combine
import SwiftUI

/// 桌宠底部快捷栏：单行、宽度等于桌宠窗口，超出部分靠长按拖动横向滚动。
/// 没有箭头、没有页点、没有翻页；图标顺序只由排序规则决定，拖动只移动视口。
/// 列表来源由 `PetDockSettings.source` 决定：Deck 配置的应用，或当前运行中的应用。
struct PetDockView: View {
    let size: PetSize
    /// 桌宠窗口宽度：换行模式以它为基准分列。
    let width: CGFloat

    @ObservedObject private var settings = PetDockSettings.shared
    @ObservedObject private var stats = PetDockStats.shared
    @ObservedObject private var deck = DeckState.shared
    @ObservedObject private var ordering = AppDockOrdering.shared

    @State private var runningApps: [ButtonConfig]

    @State private var offset: CGFloat = 0
    @State private var dragStart: CGFloat = 0
    @State private var scrolling = false
    @State private var hoveredID: String?
    @State private var runningBundleIDs: Set<String> = []
    @State private var tooltipWork: DispatchWorkItem?
    @State private var tooltipID: String?
    @State private var refreshSpin: Double = 0

    init(size: PetSize, width: CGFloat = 0) {
        self.size = size
        self.width = width
        _runningApps = State(initialValue: PetDockFeed.apps(for: PetDockSettings.shared.source,
                                                           configured: DeckState.shared.appButtons))
    }

    private var metrics: PetDockMetrics { PetDockMetrics(size: size, width: width) }

    private var wrapped: Bool { settings.wrapRows }

    /// 运行来源下最前面多一格刷新按钮。
    private var showsRefresh: Bool { PetDockLayout.hasRefresh(source: settings.source) }

    private static let refreshID = "pet.dock.refresh"

    /// 当前来源的原始列表；排序仍交给共享服务。
    private var sourceApps: [ButtonConfig] {
        settings.source == .runningApps ? runningApps : deck.appButtons
    }

    private var apps: [ButtonConfig] {
        ordering.orderedApps(from: sourceApps)
    }

    var body: some View {
        GeometryReader { geo in
            let spacing = metrics.spacing
            let tile = metrics.tile
            let padding = metrics.paddingX
            let count = PetDockLayout.tileCount(appCount: apps.count, hasRefresh: showsRefresh)
            let contentWidth = metrics.contentWidth(count: count)
            let maxScroll = max(0, contentWidth - geo.size.width)
            let columns = metrics.columns(count: count)

            Group {
                if wrapped {
                    VStack(alignment: .leading, spacing: spacing) {
                        ForEach(0..<metrics.rows(count: count), id: \.self) { row in
                            HStack(spacing: spacing) {
                                ForEach(0..<columns, id: \.self) { col in
                                    let index = row * columns + col
                                    if index < count {
                                        tileContent(index: index,
                                                    tile: tile,
                                                    anchorX: padding + CGFloat(col) * (tile + spacing) + tile / 2)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, padding)
                    .padding(.vertical, metrics.paddingY)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                } else {
                    HStack(spacing: spacing) {
                        ForEach(0..<count, id: \.self) { index in
                            tileContent(index: index,
                                        tile: tile,
                                        anchorX: padding + CGFloat(index) * (tile + spacing) + tile / 2
                                            + clampedOffset(maxScroll))
                        }
                    }
                    .padding(.horizontal, padding)
                    .frame(width: contentWidth, height: metrics.height, alignment: .leading)
                    .offset(x: clampedOffset(maxScroll))
                    .frame(width: geo.size.width, height: metrics.height, alignment: .leading)
                    .clipped()
                    .mask(
                        HStack(spacing: 0) {
                            if clampedOffset(maxScroll) < -0.5 {
                                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 16)
                            }
                            Rectangle()
                            if clampedOffset(maxScroll) > -maxScroll + 0.5 {
                                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 16)
                            }
                        }
                    )
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !wrapped else { return }
                        if abs(value.translation.width) >= 3 {
                            if !scrolling { cancelTooltip() }
                            scrolling = true
                        }
                        guard scrolling else { return }
                        if dragStart == 0 { dragStart = offset }
                        offset = dragStart + value.translation.width
                    }
                    .onEnded { value in
                        offset = clampedOffset(maxScroll)
                        dragStart = 0
                        let moved = abs(value.translation.width) >= 3 || abs(value.translation.height) >= 3
                        scrolling = false
                        guard !moved else { return }
                        if wrapped {
                            activateWrapped(at: value.startLocation,
                                            columns: columns,
                                            spacing: spacing, tile: tile, padding: padding)
                        } else {
                            activateAt(localX: value.startLocation.x,
                                       width: geo.size.width,
                                       spacing: spacing, tile: tile, padding: padding)
                        }
                    }
            )
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.black.opacity(0.22))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1))
            )
            .onAppear {
                refreshRunning()
                stats.clearLastClickedIfNotRunning()
            }
            .onReceive(Timer.publish(every: 3, on: .main, in: .common).autoconnect()) { _ in
                refreshRunning()
                stats.clearLastClickedIfNotRunning()
            }
            .onReceive(deck.$buttons) { _ in
                refreshRunning()
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(
                for: NSWorkspace.didTerminateApplicationNotification)) { _ in
                // 退出（含右键菜单退出）是异步的：进程真正结束后立刻重读列表，不等 3 秒轮询。
                refreshRunning(force: true)
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(
                for: NSWorkspace.didLaunchApplicationNotification)) { _ in
                refreshRunning()
            }
            .onDisappear { cancelTooltip() }
        }
        .frame(height: dockHeight)
    }

    /// 按格序取内容：运行来源下第 0 格是刷新按钮，其余对应应用。
    @ViewBuilder
    private func tileContent(index: Int, tile: CGFloat, anchorX: CGFloat) -> some View {
        if showsRefresh && index == 0 {
            refreshTile(tile: tile, anchorX: anchorX)
        } else {
            let appIndex = index - (showsRefresh ? 1 : 0)
            if appIndex >= 0 && appIndex < apps.count {
                tileView(apps[appIndex], anchorX: anchorX, tile: tile)
            }
        }
    }

    private var dockHeight: CGFloat {
        let count = PetDockLayout.tileCount(appCount: apps.count, hasRefresh: showsRefresh)
        return metrics.dockHeight(count: count, wrapped: wrapped)
    }


    private func tileView(_ button: ButtonConfig, anchorX: CGFloat, tile: CGFloat) -> some View {
        let isLast = settings.markLastClicked && stats.lastClickedID == button.bundleID
        let running = settings.source == .deckApps
            && settings.showRunningDot
            && runningBundleIDs.contains(button.bundleID)
        let radius = tile * 0.24
        let hovered = hoveredID == button.id
        let content = ZStack(alignment: .bottomTrailing) {
                Image(nsImage: deck.icon(for: button))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: tile, height: tile)
                    .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                if running {
                    Circle()
                        .fill(Color.green)
                        .overlay(Circle().stroke(Color.black.opacity(0.55), lineWidth: 0.8))
                        .frame(width: 5.5, height: 5.5)
                        .offset(x: 1, y: 1)
                }
            }
            .frame(width: tile, height: tile)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.white.opacity(hovered ? 0.12 : 0))
            )
            .scaleEffect(hovered ? 1.06 : 1)
            .animation(.easeOut(duration: 0.15), value: hovered)
            .opacity(isLast ? 0.45 : 1)
            .contentShape(RoundedRectangle(cornerRadius: radius))
        return content
            .onHover { inside in
                hoveredID = inside ? button.id : (hoveredID == button.id ? nil : hoveredID)
                if inside {
                    NSCursor.pointingHand.push()
                    scheduleTooltip(id: button.id, text: button.name, centerX: anchorX)
                } else {
                    NSCursor.pop()
                    cancelTooltip(if: button.id)
                }
            }
            .contextMenu {
                Text(button.name)
                Divider()
                Button("退出应用") { quitApp(button, force: false) }
                Button("强制退出") { quitApp(button, force: true) }
            }
    }

    /// 右键菜单的退出动作：Deck 来源点的是桌面应用，运行来源点的是当前进程。
    private func quitApp(_ button: ButtonConfig, force: Bool) {
        cancelTooltip()
        PetDockTerminator.quit(bundleID: button.bundleID, force: force)
        refreshRunning(force: true)
        // terminate 是异步的：进程可能几秒后才真正退出，补两次刷新兜住。
        for delay in [0.6, 1.6] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                PetDockCenter.shared.dockContentChanged()
            }
        }
    }

    /// 刷新格：与图标同尺寸同视觉，点击立即重读运行列表。
    private func refreshTile(tile: CGFloat, anchorX: CGFloat) -> some View {
        let radius = tile * 0.24
        let hovered = hoveredID == Self.refreshID
        return Image(systemName: "arrow.clockwise")
            .font(.system(size: tile * 0.5, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.85))
            .rotationEffect(.degrees(refreshSpin))
            .frame(width: tile, height: tile)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.white.opacity(hovered ? 0.12 : 0))
            )
            .scaleEffect(hovered ? 1.06 : 1)
            .animation(.easeOut(duration: 0.15), value: hovered)
            .contentShape(RoundedRectangle(cornerRadius: radius))
            .onHover { inside in
                hoveredID = inside ? Self.refreshID : (hoveredID == Self.refreshID ? nil : hoveredID)
                if inside {
                    NSCursor.pointingHand.push()
                    scheduleTooltip(id: Self.refreshID, text: "刷新运行列表", centerX: anchorX)
                } else {
                    NSCursor.pop()
                    cancelTooltip(if: Self.refreshID)
                }
            }
    }

    // MARK: - 悬停提示

    private func scheduleTooltip(id: String, text: String, centerX: CGFloat) {
        cancelTooltip()
        tooltipID = id
        let work = DispatchWorkItem {
            PetDockTooltip.shared.show(text: text, anchorX: centerX)
        }
        tooltipWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    private func cancelTooltip(if id: String? = nil) {
        if let id, tooltipID != id { return }
        tooltipWork?.cancel()
        tooltipWork = nil
        tooltipID = nil
        PetDockTooltip.shared.hide()
    }

    private func clampedOffset(_ maxScroll: CGFloat) -> CGFloat {
        guard maxScroll > 0 else { return 0 }
        return min(0, max(-maxScroll, offset))
    }

    /// 松手时按横坐标命中一格（内容坐标 = 触点 − 当前偏移），位移 <3px 视为点击。
    private func activateAt(localX: CGFloat, width: CGFloat, spacing: CGFloat, tile: CGFloat, padding: CGFloat) {
        let contentWidth = metrics.contentWidth(count: PetDockLayout.tileCount(appCount: apps.count,
                                                                              hasRefresh: showsRefresh))
        let contentX = localX - clampedOffset(max(0, contentWidth - width))
        switch PetDockLayout.target(contentX: contentX,
                                    padding: padding,
                                    tile: tile,
                                    spacing: spacing,
                                    appCount: apps.count,
                                    hasRefresh: showsRefresh) {
        case .refresh:
            refreshRunningNow()
        case .app(let index):
            activate(apps[index])
        case nil:
            break
        }
    }

    /// 换行模式按二维坐标命中一格。
    private func activateWrapped(at point: CGPoint, columns: Int, spacing: CGFloat, tile: CGFloat, padding: CGFloat) {
        switch PetDockLayout.wrappedTarget(content: point,
                                          paddingX: padding,
                                          paddingY: metrics.paddingY,
                                          tile: tile,
                                          spacing: spacing,
                                          appCount: apps.count,
                                          hasRefresh: showsRefresh,
                                          columns: columns) {
        case .refresh:
            refreshRunningNow()
        case .app(let index):
            activate(apps[index])
        case nil:
            break
        }
    }

    /// 刷新格点击：立即重读运行列表，解除排序冻结，一次点击拿到最新结果。
    private func refreshRunningNow() {
        cancelTooltip()
        withAnimation(.easeInOut(duration: 0.45)) { refreshSpin += 360 }
        ordering.resortNow()
        refreshRunning(force: true)
    }

    private func activate(_ button: ButtonConfig) {
        cancelTooltip()
        DeckState.shared.perform(button)
        ordering.recordClick(bundleID: button.bundleID, currentOrder: apps)
        refreshRunning()
    }

    private func refreshRunning(force: Bool = false) {
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        guard settings.source == .runningApps else { return }
        let latest = PetDockFeed.apps(for: .runningApps, configured: deck.appButtons)
        guard force || latest.map(\.id) != runningApps.map(\.id) else { return }
        runningApps = latest
        PetDockCenter.shared.dockContentChanged()
    }
}
