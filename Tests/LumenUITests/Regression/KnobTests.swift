import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class KnobUpdateTests: XCTestCase {

    func testSameRangeKeepsTheLabels() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: .zero)
        knob.reduceMotion = true
        knob.labels = .values(count: 5)
        _ = try knob.renderOffscreen(size: CGSize(width: 120, height: 120))
        let drawn = LumenGlyphCache.shared.masksDrawn
        knob.drawRequested = false
        knob.range = 0...1
        XCTAssertFalse(knob.drawRequested, "The same range needs no redraw")
        _ = try knob.renderOffscreen(size: CGSize(width: 120, height: 120))
        XCTAssertEqual(LumenGlyphCache.shared.masksDrawn, drawn, "The same range needs no new labels")
        knob.range = 0...10
        XCTAssertTrue(knob.drawRequested)
        _ = try knob.renderOffscreen(size: CGSize(width: 120, height: 120))
        XCTAssertEqual(LumenGlyphCache.shared.masksDrawn, drawn + 1)
    }

    #if canImport(AppKit) && !canImport(UIKit)
    func testDisablingEndsTheDrag() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        let window = MouseWindow(knob)
        var editing: [Bool] = []
        knob.onEditingChanged = { editing.append($0) }
        window.send(.leftMouseDown, 50, 50)
        window.send(.leftMouseDragged, 50, 70)
        XCTAssertTrue(knob.isTracking)
        XCTAssertGreaterThan(knob.value, 0)
        knob.isEnabled = false
        XCTAssertFalse(knob.isTracking)
        XCTAssertEqual(editing, [true, false])
        let value = knob.value
        window.send(.leftMouseDragged, 50, 90)
        window.send(.leftMouseUp, 50, 90)
        XCTAssertEqual(knob.value, value)
        XCTAssertEqual(editing, [true, false], "The drag ends only once")
    }
    #endif
}

#if canImport(AppKit) && !canImport(UIKit)
/// Sends mouse events to a view in an invisible window.
@MainActor
final class MouseWindow {
    private let window: NSWindow
    private let view: NSView

    init(_ view: NSView) {
        self.view = view
        window = NSWindow(contentRect: CGRect(origin: .zero, size: view.frame.size),
                          styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let content = NSView(frame: CGRect(origin: .zero, size: view.frame.size))
        window.contentView = content
        content.addSubview(view)
    }

    /// x and y from the bottom left of the view.
    func send(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, time: TimeInterval = 1) {
        guard let event = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: y), modifierFlags: [],
                                             timestamp: time, windowNumber: window.windowNumber, context: nil,
                                             eventNumber: 0, clickCount: 1, pressure: 1) else { return }
        switch type {
        case .leftMouseDown: view.mouseDown(with: event)
        case .leftMouseDragged: view.mouseDragged(with: event)
        default: view.mouseUp(with: event)
        }
    }
}
#endif
