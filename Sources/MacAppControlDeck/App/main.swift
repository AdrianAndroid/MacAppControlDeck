import AppKit

// 菜单栏应用：AppKit 主入口，启动不创建任何窗口。
// 去掉 SwiftUI App / Settings 场景，避免 SwiftUI 把 Settings 当初始窗口自动弹出。
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
