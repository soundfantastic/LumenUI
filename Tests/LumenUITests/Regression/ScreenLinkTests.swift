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
final class ScreenLinkTests: XCTestCase {

    /// Views that wait for a frame survive a change of screens.
    func testPendingViewsSurviveScreenChanges() throws {
        try requireMetal()
        try XCTSkipIf(NSScreen.main == nil, "No screen")
        let scheduler = LumenFrameScheduler.shared
        let views = (0..<3).map { _ in LumenKnobView(frame: CGRect(x: 0, y: 0, width: 40, height: 40)) }
        views.forEach { $0.setNeedsRender() }
        let before = scheduler.pendingCount
        XCTAssertGreaterThanOrEqual(before, 3)
        views[0].setNeedsRender()
        XCTAssertEqual(scheduler.pendingCount, before, "A view waits only once")
        scheduler.screensChanged()
        XCTAssertGreaterThanOrEqual(scheduler.pendingCount, 3)
        withExtendedLifetime(views) {}
    }

    func testViewsUseTheirWindowsScreen() throws {
        try requireMetal()
        let screen = try XCTUnwrap(NSScreen.screens.last, "No screen")
        let window = NSWindow(contentRect: CGRect(x: screen.frame.midX, y: screen.frame.midY, width: 80, height: 80),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let knob = LumenKnobView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
        window.contentView = knob
        let actual = try XCTUnwrap(window.screen ?? NSScreen.main)
        let number = actual.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        XCTAssertEqual(LumenFrameScheduler.shared.screenID(for: knob), number?.uint32Value)
        window.close()
    }
}
#endif
