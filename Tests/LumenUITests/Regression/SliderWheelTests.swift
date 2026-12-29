import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class SliderWheelUpdateTests: XCTestCase {

    func testSameRangeNeedsNoRedraw() throws {
        try requireMetal()
        let slider = LumenSliderView(frame: .zero)
        slider.range = 0...4
        slider.value = 3
        slider.drawRequested = false
        slider.range = 0...4
        XCTAssertFalse(slider.drawRequested)
        slider.range = 0...2
        XCTAssertTrue(slider.drawRequested)
        XCTAssertEqual(slider.value, 2, "A smaller range still clamps")

        let wheel = LumenWheelView(frame: .zero)
        wheel.range = -1...1
        wheel.value = -0.5
        wheel.drawRequested = false
        wheel.range = -1...1
        XCTAssertFalse(wheel.drawRequested)
        wheel.range = 0...1
        XCTAssertTrue(wheel.drawRequested)
        XCTAssertEqual(wheel.value, 0)
    }

    #if canImport(AppKit) && !canImport(UIKit)
    func testDisablingEndsTheDrag() throws {
        try requireMetal()
        let slider = LumenSliderView(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        let window = MouseWindow(slider)
        var editing: [Bool] = []
        slider.onEditingChanged = { editing.append($0) }
        window.send(.leftMouseDown, 100, 20)
        XCTAssertTrue(slider.isTracking)
        slider.isEnabled = false
        XCTAssertFalse(slider.isTracking)
        let value = slider.value
        window.send(.leftMouseDragged, 190, 20)
        window.send(.leftMouseUp, 190, 20)
        XCTAssertEqual(slider.value, value)
        XCTAssertEqual(editing, [true, false])
    }
    #endif
}
