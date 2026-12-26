import AppKit
import SwiftUI
import ServiceManagement

enum SettingsTab: Hashable {
    case general
    case menu
    case statusBar
    case hotkeys
    case modules
    case capture
    case sketch
    case calendar
    case pet
    case systemTool
    case k380
    case screen
    case buttons
    case devices
    case remoteService
    case clashShare
    case about
}

struct SettingsView: View {
    @ObservedObject private var state = DeckState.shared
    @State private var selection: SettingsTab = .general

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("应用") {
                    sidebarRow(.general, "通用", "gearshape")
                    sidebarRow(.menu, "菜单", "list.bullet.rectangle")
                    sidebarRow(.hotkeys, "快捷键", "keyboard")
                    sidebarRow(.statusBar, "状态栏", "menubar.rectangle")
                }
                Section("模块") {
                    sidebarRow(.modules, "模块", "square.stack.3d.up")
                }
                Section("电脑控制") {
                    sidebarRow(.remoteService, "服务", "network")
                    sidebarRow(.screen, "副屏", "rectangle.on.rectangle")
                    sidebarRow(.clashShare, "Clash 接入", "qrcode")
                    sidebarRow(.buttons, "按钮", "square.grid.2x2")
                    sidebarRow(.devices, "设备", "iphone")
                }
                Section("截图与录屏") {
                    sidebarRow(.capture, "截图与录屏", "camera.viewfinder")
                }
                Section("UI 草图") {
                    sidebarRow(.sketch, "UI 草图", "pencil.and.outline")
                }
                Section("万年历") {
                    sidebarRow(.calendar, "万年历", "calendar")
                }
                Section("桌面宠物") {
                    sidebarRow(.pet, "桌面宠物", "cat.fill")
                }
                Section("系统工具") {
                    sidebarRow(.systemTool, "PureMac", "trash.fill")
                }
                Section("键盘") {
                    sidebarRow(.k380, "K380 功能键", "keyboard")
                }
                Section("关于") {
                    sidebarRow(.about, "关于", "info.circle")
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
        } detail: {
            detailView
        }
        .frame(width: 840, height: 640)
        .onAppear { applyRequestedTab() }
        .onChange(of: state.requestedSettingsTab) { _, _ in
            applyRequestedTab()
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selection {
        case .general:
            GeneralSettingsView()
        case .menu:
            MenuSettingsView()
        case .statusBar:
            StatusBarSettingsView()
        case .hotkeys:
            HotKeySettingsView()
        case .modules:
            ModulesSettingsView(onOpenCaptureSettings: { selection = .capture })
        case .capture:
            CaptureSettingsView()
        case .sketch:
            SketchSettingsView()
        case .calendar:
            CalendarSettingsView()
        case .pet:
            PetModule.shared.settingsView()
        case .systemTool:
            SystemToolModule.shared.settingsView()
        case .k380:
            K380Module.shared.settingsView()
        case .screen:
            ScreenSettingsView()
        case .buttons:
            ButtonsSettingsView()
        case .devices:
            DevicesSettingsView()
        case .remoteService:
            RemoteServiceSettingsView()
        case .clashShare:
            ClashShareModule.shared.settingsView()
        case .about:
            AboutSettingsView()
        }
    }

    private func sidebarRow(_ tab: SettingsTab, _ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol).tag(tab)
    }

    private func applyRequestedTab() {
        guard let requested = state.requestedSettingsTab else { return }
        selection = requested
        state.requestedSettingsTab = nil
    }
}

// MARK: - 模块

struct ModulesSettingsView: View {
    @ObservedObject private var registry = ModuleRegistry.shared
    let onOpenCaptureSettings: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("每个功能是独立模块：自己的服务、数据、权限和生命周期。关闭一个模块不会影响另一个。")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                ForEach(Array(registry.modules.enumerated()), id: \.offset) { _, module in
                    moduleCard(module)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func moduleCard(_ module: any FeatureModule) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: module.systemImage)
                        .font(.title2)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(module.title).font(.headline)
                        Text(module.summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    Toggle("启用", isOn: Binding(
                        get: { registry.isEnabled(module.id) },
                        set: { registry.setEnabled(module.id, $0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityLabel("\(module.title)开关")
                }

                if module.supportsResidency, registry.isEnabled(module.id) {
                    HStack(spacing: 12) {
                        Toggle("常驻内存", isOn: Binding(
                            get: { module.isResident },
                            set: { module.setResident($0) }
                        ))
                        .toggleStyle(.switch)
                        Text(module.isResident
                             ? "关闭窗口后仍保留数据，再次打开更快。"
                             : "关闭窗口后释放窗口与数据；打开时再加载。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }

                if module.id == CaptureModule.id, registry.isEnabled(module.id) {
                    HStack {
                        Button("截图设置…") { onOpenCaptureSettings() }
                            .buttonStyle(.bordered)
                        Text("输出目录、剪贴板、屏幕录制权限。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }

                if module.id == SketchModule.id, registry.isEnabled(module.id) {
                    HStack {
                        Button("UI 草图设置…") {
                            MenuBarController.shared.openSettings(tab: .sketch)
                        }
                        .buttonStyle(.bordered)
                        Text("保存目录、导出倍率、背景与窗口置顶。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(module.title).font(.headline)
        }
    }
}

// MARK: - 通用

struct GeneralSettingsView: View {
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @ObservedObject private var updater = UpdateController.shared
    @State private var autoCheck = UpdateController.shared.automaticallyChecks

    private var dataDirectory: URL { ConfigStore.defaultDirectory() }
    private var logDirectory: URL { dataDirectory.appendingPathComponent("logs") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                startupCard
                updateCard
                dataCard
                Text("这些设置作用于整个应用，不依赖电脑控制、截图或草图模块。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var startupCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("登录时自动启动（菜单栏常驻）", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        updateLoginItem(enabled: newValue)
                    }
                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                Text("需要应用位于 /Applications 下，且使用稳定的代码签名。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("启动", systemImage: "power")
        }
    }

    private var updateCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("自动检查更新（每天一次）", isOn: $autoCheck)
                    .onChange(of: autoCheck) { _, newValue in
                        updater.setAutomaticallyChecks(newValue)
                    }
                HStack(spacing: 10) {
                    Button("检查更新…") { updater.checkForUpdates() }
                    Text(updater.detailText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text("新版本从 GitHub Releases 下载，安装前需要你确认重启；更新包必须用本机固定签名与更新公钥校验。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("更新", systemImage: "arrow.triangle.2.circlepath")
        }
    }

    private var dataCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                pathRow("配置与设备记录", url: dataDirectory)
                pathRow("运行日志", url: logDirectory)
                Text("按钮、设备与偏好只保存在本机；日志记录本机操作结果，不上传云端。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("数据与日志", systemImage: "folder")
        }
    }

    private func pathRow(_ title: String, url: URL) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline)
                Text(url.path)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button("显示") {
                try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            .buttonStyle(.bordered)
        }
    }

    private func updateLoginItem(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "设置失败：\(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

// MARK: - 电脑控制 · 服务

struct RemoteServiceSettingsView: View {
    @ObservedObject private var state = DeckState.shared
    @AppStorage(PanelAppSource.preferenceKey) private var appSource = PanelAppSource.configured

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("以下设置只作用于「电脑控制」模块：手机面板、跨桌面切换与设备配对。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                serviceCard
                HStack {
                    Text("副屏地址与天气凭据在「副屏」页配置。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("打开副屏设置…") {
                        MenuBarController.shared.openSettings(tab: .screen)
                    }
                }
                permissionsCard
                pairingCard
                Text("明文 HTTP 可能被同网段设备嗅探，仅建议在可信网络使用。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { state.refreshAddresses() }
    }

    private var serviceCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(state.serverStatus.running ? Color.green : Color.red)
                        .frame(width: 10, height: 10)
                    Text(state.serverStatus.running
                         ? "服务运行中 · 端口 \(String(state.serverStatus.port))"
                         : "服务未运行\(state.serverStatus.errorText.map { "（\($0)）" } ?? "")")
                        .font(.headline)
                    Spacer()
                    Button(state.serverStatus.running ? "重新启动服务" : "启动服务") {
                        state.restart()
                    }
                }

                Picker("手机面板应用来源", selection: $appSource) {
                    Text("已配置的应用").tag(PanelAppSource.configured)
                    Text("当前运行的应用").tag(PanelAppSource.running)
                }

                VStack(alignment: .leading, spacing: 8) {
                    addressRow("地址",
                               url: state.panelURL,
                               copy: { state.copyPanelURL() },
                               open: { state.openPanelInBrowser() })
                    Text("切换 Wi-Fi 后地址会自动更新；用手机相机扫码即可在新设备上打开面板。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    qrColumn("面板地址", url: state.panelURL)
                }
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("远程面板", systemImage: "network")
        }
    }

    private func addressRow(_ title: String,
                             url: URL?,
                             copy: @escaping () -> Void,
                             open: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Text(url?.absoluteString ?? "未获取到地址")
                .font(.system(size: 13, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button("复制", action: copy).disabled(url == nil)
            Button("打开", action: open).disabled(url == nil)
        }
    }

    private func qrColumn(_ title: String, url: URL?) -> some View {
        VStack(spacing: 4) {
            if let text = url?.absoluteString, let image = QRCodeImage.make(text) {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 82, height: 82)
                    .padding(12)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.12))
                    .frame(width: 106, height: 106)
            }
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var permissionsCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                permissionRow(
                    ok: state.accessibilityReady,
                    title: state.accessibilityReady
                        ? "辅助功能：已授权（跨桌面切换可用）"
                        : "辅助功能：未授权（无法自动切换到其他桌面）",
                    actionTitle: state.accessibilityReady ? nil : "去授权",
                    action: { state.openAccessibilitySettings() }
                )
                permissionRow(
                    ok: state.inputMonitoringReady,
                    title: state.inputMonitoringReady
                        ? "输入监控：已授权"
                        : "输入监控：未授权（部分第三方应用的全局热键可能收不到按键）",
                    actionTitle: state.inputMonitoringReady ? nil : "去授权",
                    action: { state.requestInputMonitoring() }
                )
                permissionRow(
                    ok: state.automationReady,
                    title: state.automationReady
                        ? "自动化：已允许控制 System Events（桌面左右切换可用）"
                        : "自动化：未允许控制 System Events（桌面左右切换不可用）",
                    actionTitle: state.automationReady ? nil : "去授权",
                    action: { state.requestAutomationPermission() }
                )
                HStack(spacing: 8) {
                    Circle()
                        .fill(state.missionControlSpaceSwitchEnabled ? Color.green : Color.orange)
                        .frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(state.missionControlSpaceSwitchEnabled
                             ? "调度中心：切换应用时跟随窗口所在空间（已开启）"
                             : "调度中心：未开启「切换到包含窗口的空间」，跨桌面切换不可用")
                            .font(.subheadline)
                        Text("系统设置 → 桌面与程序坞 → 调度中心：切换到某个应用程序时，会切换到包含该应用程序的打开窗口的空间")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("打开设置") { state.openDesktopDockSettings() }
                        .buttonStyle(.bordered)
                }
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("权限", systemImage: "lock.shield")
        }
        .onAppear { state.refreshPermissionStatus() }
    }

    private func permissionRow(ok: Bool,
                               title: String,
                               actionTitle: String?,
                               action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(ok ? Color.green : Color.orange)
                .frame(width: 10, height: 10)
            Text(title).font(.subheadline)
            Spacer()
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func pairingQRURL(_ code: String) -> URL? {
        guard let base = state.panelURL,
              var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "v", value: PanelHTML.version),
            URLQueryItem(name: "pair", value: code)
        ]
        return components.url
    }

    private func pairingQRColumn(_ title: String, url: URL?) -> some View {
        VStack(spacing: 3) {
            if let text = url?.absoluteString, let image = QRCodeImage.make(text) {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .padding(8)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.12))
                    .frame(width: 72, height: 72)
            }
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var pairingCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                if let code = state.pairingCode {
                    HStack(alignment: .center, spacing: 16) {
                        Text(code)
                            .font(.system(size: 40, weight: .bold, design: .monospaced))
                            .textSelection(.enabled)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.pairingExpiryText)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Text("错误 3 次将作废")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        pairingQRColumn("扫码配对", url: pairingQRURL(code))
                        Button("复制") { UIPasteboardLike.copy(code) }
                        Button("作废") {
                            state.pairing.invalidate()
                            state.pairingCode = nil
                        }
                    }
                    Text("用手机相机扫二维码可直接配对，也可以手动输入 6 位配对码。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack {
                        Button("生成 6 位配对码（2 分钟有效）") { state.generatePairingCode() }
                            .buttonStyle(.borderedProminent)
                        Text("配对成功后手机会获得随机凭证，可在「设备」中撤销。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Label("设备配对", systemImage: "iphone")
        }
    }
}

// MARK: - 设备

struct DevicesSettingsView: View {
    @ObservedObject private var state = DeckState.shared
    @State private var pendingRevoke: DeviceRecord?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        if state.devices.isEmpty {
                            Text("暂无已配对主屏设备。在「服务」里生成配对码，用手机面板完成配对。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                        } else {
                            ForEach(state.devices) { device in
                                let online = device.lastSeenAt.map { Date().timeIntervalSince($0) < 90 } ?? false
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(online ? Color.green : Color.secondary.opacity(0.5))
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(device.name).font(.callout)
                                        if let lastSeen = device.lastSeenAt {
                                            HStack(spacing: 4) {
                                                Text("最近活动")
                                                Text(lastSeen, style: .relative)
                                            }
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        } else {
                                            Text("配对于 \(device.pairedAt.formatted(date: .abbreviated, time: .shortened))")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Button("撤销配对") { pendingRevoke = device }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Text("主屏 · 已配对（可操作）").font(.headline)
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        if state.screenClients.isEmpty {
                            Text("暂无副屏连接。打开副屏页面后会自动登记，无需配对。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                        } else {
                            ForEach(state.screenClients) { client in
                                let online = Date().timeIntervalSince(client.lastSeenAt) < 90
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(online ? Color.green : Color.secondary.opacity(0.5))
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(client.name).font(.callout)
                                        HStack(spacing: 4) {
                                            Text("最近活动")
                                            Text(client.lastSeenAt, style: .relative)
                                        }
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("清除记录") { state.removeScreenClient(client) }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Text("副屏 · 只读（无需配对）").font(.headline)
                }

                Text("主屏设备才能执行按钮，必须配对；撤销后旧 token 立即失效。副屏是只读页面，不会接触 token，也不能执行任何操作；清除记录后若页面仍打开会重新登记。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .confirmationDialog("撤销设备「\(pendingRevoke?.name ?? "")」的配对？",
                            isPresented: Binding(
                                get: { pendingRevoke != nil },
                                set: { if !$0 { pendingRevoke = nil } }),
                            titleVisibility: .visible) {
            Button("撤销配对", role: .destructive) {
                if let device = pendingRevoke { state.revoke(device) }
                pendingRevoke = nil
            }
            Button("取消", role: .cancel) { pendingRevoke = nil }
        }
    }
}

// MARK: - 关于

struct AboutSettingsView: View {
    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short)（build \(build)）"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    AppIconView(path: Bundle.main.bundlePath).frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mac 应用快捷控制台").font(.title3.weight(.semibold))
                        Text("版本 \(version)").font(.caption).foregroundStyle(.secondary)
                        Text("局域网内用手机遥控 Mac：启动应用、注入快捷键、执行应用内置命令。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                GroupBox {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("全屏空间与多显示器可能不完全跟随调度中心设置，属系统行为。")
                        Text("应用最小化窗口的恢复由系统与目标应用决定；无法确认时面板会显示“未确认”，不会谎报成功。")
                        Text("菜单栏常驻运行，关闭设置窗口不会退出服务。")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(4)
                } label: {
                    Text("说明与限制").font(.headline)
                }
            }
            .padding(20)
        }
    }
}
