import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

#if canImport(AppKit) && !canImport(UIKit)
@MainActor
final class SlideCancelTests: XCTestCase {

    func testAnInterruptedSlideDoesNotConfirm() throws {
        try requireMetal()
        let slide = LumenSlideButtonView(frame: CGRect(x: 0, y: 0, width: 280, height: 48))
        let window = MouseWindow(slide)
        var confirmed = 0
        slide.onConfirm = { confirmed += 1 }

        window.send(.leftMouseDown, 24, 24, time: 1)
        window.send(.leftMouseDragged, 278, 24, time: 1.5)
        XCTAssertGreaterThan(slide.progress, 0.92)
        slide.isEnabled = false
        slide.isEnabled = true
        window.send(.leftMouseUp, 278, 24, time: 1.6)
        XCTAssertEqual(confirmed, 0, "Disabling ends the slide without confirming")
        XCTAssertFalse(slide.isConfirmed)

        slide.reduceMotion = true
        _ = slide.advanceAnimations(time: 2)
        window.send(.leftMouseDown, 24, 24, time: 3)
        window.send(.leftMouseDragged, 278, 24, time: 3.5)
        window.send(.leftMouseUp, 278, 24, time: 3.6)
        XCTAssertEqual(confirmed, 1, "A complete slide still confirms")
    }
}
#endif
