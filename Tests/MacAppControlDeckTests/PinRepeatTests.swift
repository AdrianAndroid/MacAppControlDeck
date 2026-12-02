import XCTest
import AppKit
import MacShotKit

@MainActor
final class PinRepeatTests: XCTestCase {
    private func makeImage(width: Int = 80, height: Int = 60) -> CGImage? {
        let context = CGContext(data: nil,
                                width: width, height: height,
                                bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.setFillColor(NSColor.systemOrange.cgColor)
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }

    func testPinningTwiceCreatesTwoWindows() throws {
        let controller = ClipboardPinService.self
        ClipboardPinService.closeAllPins()
        let image = try XCTUnwrap(makeImage())
        ClipboardPinService.pinForTesting(image)
        XCTAssertEqual(ClipboardPinService.pinCount, 1)
        ClipboardPinService.pinForTesting(image)
        XCTAssertEqual(ClipboardPinService.pinCount, 2, "再次钉剪贴板应生成第二张钉图")
        ClipboardPinService.closeAllPins()
        XCTAssertEqual(ClipboardPinService.pinCount, 0)
    }

    func testPinWindowIsDraggableAndNonActivating() throws {
        let controller = ClipboardPinService.self
        ClipboardPinService.closeAllPins()
        let image = try XCTUnwrap(makeImage())
        ClipboardPinService.pinForTesting(image)
        defer { ClipboardPinService.closeAllPins() }
        let window = try XCTUnwrap(ClipboardPinService.lastPinWindow)
        XCTAssertTrue(window.isMovableByWindowBackground || window.styleMask.contains(.borderless))
        XCTAssertTrue(window.styleMask.contains(.nonactivatingPanel), "钉图不应抢走其它 App 焦点")
        XCTAssertGreaterThan(window.frame.width, 0)
        XCTAssertGreaterThan(window.frame.height, 0)
    }
}
