import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class AutomaticStyleTests: XCTestCase {

    func testFollowsTheAppearanceUntilAStyleIsSet() throws {
        try requireMetal()
        let slider = LumenSliderView(frame: .zero)
        XCTAssertEqual(slider.style, .default, "Outside a window nothing changes")
        XCTAssertTrue(slider.usesAutomaticStyle)
        slider.applyAutomaticStyle(isDark: false)
        XCTAssertEqual(slider.style, .light)
        XCTAssertTrue(slider.usesAutomaticStyle)
        slider.applyAutomaticStyle(isDark: true)
        XCTAssertEqual(slider.style, .default)

        slider.style = .ember
        XCTAssertFalse(slider.usesAutomaticStyle)
        slider.applyAutomaticStyle(isDark: false)
        XCTAssertEqual(slider.style, .ember)

        let fixed = LumenSliderView(frame: .zero)
        fixed.style = .default
        fixed.applyAutomaticStyle(isDark: false)
        XCTAssertEqual(fixed.style, .default, "Setting the default style is a choice too")
    }

    #if canImport(AppKit) && !canImport(UIKit)
    func testInAWindow() throws {
        try requireMetal()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        let slider = LumenSliderView(frame: CGRect(x: 0, y: 0, width: 100, height: 40))
        let field = LumenTextFieldView(frame: CGRect(x: 0, y: 40, width: 100, height: 60))
        window.contentView?.addSubview(slider)
        window.contentView?.addSubview(field)
        XCTAssertEqual(slider.style, .light)
        XCTAssertEqual(field.style, .light)
        window.appearance = NSAppearance(named: .darkAqua)
        slider.viewDidChangeEffectiveAppearance()
        XCTAssertEqual(slider.style, .default)
        slider.style = .neon
        slider.usesAutomaticStyle = true
        XCTAssertEqual(slider.style, .default)
    }
    #endif
}
