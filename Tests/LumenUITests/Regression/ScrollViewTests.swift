import XCTest
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A drag on a control stays with the control when it sits in a scroll view.
@MainActor
final class ScrollViewTests: XCTestCase {

    private let frame = CGRect(x: 0, y: 0, width: 300, height: 200)
    private let up = CGPoint(x: 2, y: -12)
    private let sideways = CGPoint(x: 12, y: 2)
    private let center = CGPoint(x: 150, y: 100)

    func testAKnobKeepsEveryDrag() throws {
        try requireMetal()
        let knob = LumenKnobView(frame: frame)
        XCTAssertTrue(knob.keepsDrag(from: center, movement: up))
        XCTAssertTrue(knob.keepsDrag(from: center, movement: sideways))
        knob.isEnabled = false
        XCTAssertFalse(knob.keepsDrag(from: center, movement: up), "A disabled control lets the page scroll")
    }

    func testAHorizontalSliderLeavesSwipesToThePage() throws {
        try requireMetal()
        let slider = LumenVariantSliderView(frame: frame)
        XCTAssertTrue(slider.keepsDrag(from: center, movement: sideways))
        XCTAssertFalse(slider.keepsDrag(from: center, movement: up))
        slider.pressedTarget = 1
        XCTAssertTrue(slider.keepsDrag(from: center, movement: up), "Once grabbed, the slider keeps the drag")
    }

    func testAVerticalSliderKeepsEveryDrag() throws {
        try requireMetal()
        let slider = LumenSliderView(frame: frame)
        slider.axis = .vertical
        XCTAssertTrue(slider.keepsDrag(from: center, movement: up))
    }

    func testAnEQKeepsOnlyItsNodes() throws {
        try requireMetal()
        let eq = LumenEQView(frame: frame)
        eq.bands = [LumenEQBand(frequency: 1000, gain: 0, q: 1)]
        let node = eq.nodePoint(0)
        XCTAssertTrue(eq.keepsDrag(from: node, movement: up))
        XCTAssertFalse(eq.keepsDrag(from: CGPoint(x: node.x, y: node.y + 60), movement: up))
    }

    func testASwitchLeavesDragsToThePage() throws {
        try requireMetal()
        XCTAssertFalse(LumenSwitchView(frame: frame).keepsDrag(from: center, movement: sideways))
    }

    #if canImport(UIKit)
    func testTheScrollViewIsRefused() throws {
        try requireMetal()
        let scroll = UIScrollView(frame: frame)
        let knob = LumenKnobView(frame: frame)
        let toggle = LumenSwitchView(frame: frame)
        let row = LumenListRowView(frame: frame)
        for view in [knob, toggle, row] as [UIView] { scroll.addSubview(view) }
        XCTAssertFalse(knob.gestureRecognizerShouldBegin(scroll.panGestureRecognizer))
        XCTAssertTrue(toggle.gestureRecognizerShouldBegin(scroll.panGestureRecognizer))
        XCTAssertTrue(row.gestureRecognizerShouldBegin(scroll.panGestureRecognizer), "A row lets the page scroll")
    }
    #endif
}
