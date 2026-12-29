import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class OverlayStyleTests: XCTestCase {

    func testOverlaysTakeTheStyleOfTheirControl() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: .zero)
        knob.style = .neon
        XCTAssertEqual(LumenOverlay.style(nil, for: knob), .neon)
        XCTAssertEqual(LumenOverlay.style(.ember, for: knob), .ember)
        let plain = LumenPlatformView(frame: .zero)
        XCTAssertTrue([LumenStyle.default, .light].contains(LumenOverlay.style(nil, for: plain)))
        LumenTooltip.show("Hint", from: plain)
        LumenToastCenter.show(LumenToast("Saved"), from: plain, style: .ember)
    }
}
