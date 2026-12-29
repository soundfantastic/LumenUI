import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class FormatterUpdateTests: XCTestCase {

    func testRangeSlider() throws {
        try requireMetal()
        let slider = LumenRangeSliderView(frame: .zero)
        slider.valueFormatter = { String(format: "%.1f dB", $0) }
        slider.steps = 5
        slider.drawRequested = false
        slider.range = 0...1
        slider.steps = 5
        slider.valueFormatter = { String(format: "%.1f dB", $0) }
        XCTAssertFalse(slider.drawRequested, "Same range, steps and texts")
        slider.valueFormatter = { String(format: "%.1f Hz", $0) }
        XCTAssertTrue(slider.drawRequested)
        slider.drawRequested = false
        slider.valueFormatter = nil
        XCTAssertTrue(slider.drawRequested)
        slider.drawRequested = false
        slider.range = 0...2
        XCTAssertTrue(slider.drawRequested)
    }

    func testStepper() throws {
        try requireMetal()
        let stepper = LumenStepperView(frame: .zero)
        stepper.value = 3
        stepper.formatter = { "\(Int($0)) x" }
        stepper.drawRequested = false
        stepper.range = 0...10
        stepper.formatter = { "\(Int($0)) x" }
        XCTAssertFalse(stepper.drawRequested)
        stepper.formatter = { "\(Int($0)) bars" }
        XCTAssertTrue(stepper.drawRequested)
        stepper.range = 0...2
        XCTAssertEqual(stepper.value, 2)
    }
}
