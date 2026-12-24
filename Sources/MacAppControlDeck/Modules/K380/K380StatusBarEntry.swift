import AppKit

@MainActor
final class K380StatusBarEntry: StatusBarEntry {
    static let icon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let outline = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1),
                                       xRadius: 4, yRadius: 4)
            NSColor.black.setStroke()
            outline.lineWidth = 1.2
            outline.stroke()

            func drawCentered(_ text: String, size: CGFloat, centerY: CGFloat) {
                let label = NSAttributedString(string: text, attributes: [
                    .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                    .foregroundColor: NSColor.black
                ])
                let bounds = label.size()
                label.draw(at: NSPoint(x: rect.midX - bounds.width / 2,
                                       y: centerY - bounds.height / 2))
            }

            drawCentered("K380", size: 4.75, centerY: rect.midY + 3.75)
            drawCentered("Fn", size: 9, centerY: rect.midY - 2.5)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "恢复 K380 功能键"
        return image
    }()

    let id = "k380.restore"
    let moduleID = "k380"
    let groupID = "k380"
    let order = 5
    let title = "恢复 K380 功能键"
    let subtitle = "点击恢复标准 F1～F12"
    let defaultVisible = true

    var isAvailable: Bool { ModuleRegistry.shared.isEnabled(moduleID) }

    func makeView() -> NSView {
        let view = NSImageView(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
        view.image = Self.icon
        view.imageScaling = .scaleProportionallyDown
        view.toolTip = subtitle
        return view
    }

    func activate(from view: NSView) {
        K380Module.shared.restore()
    }
}
