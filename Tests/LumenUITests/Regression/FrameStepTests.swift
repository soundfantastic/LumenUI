import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Frames that cannot change the picture are not drawn.
@MainActor
final class FrameStepTests: XCTestCase {

    private final class Probe: LumenControlView {
        var animating = true
        var unchanged = false
        var steps = 0
        override func advanceAnimations(time: CFTimeInterval) -> Bool {
            steps += 1
            contentUnchanged = unchanged
            return animating
        }
    }

    private func makeProbe() -> Probe {
        let probe = Probe(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        probe.sightOverride = true
        probe.drawRequested = false
        return probe
    }

    func testAnimatingViewInSightIsDrawn() throws {
        try requireMetal()
        XCTAssertEqual(makeProbe().stepFrame(time: 1), .init(wantsMore: true, needsDraw: true))
    }

    func testViewOutOfSightKeepsAnimatingWithoutDrawing() throws {
        try requireMetal()
        let probe = makeProbe()
        probe.sightOverride = false
        XCTAssertTrue(probe.stepFrame(time: 1).needsDraw, "Drawn until it has been out of sight for 0.5 s")
        XCTAssertTrue(probe.stepFrame(time: 1.4).needsDraw)
        XCTAssertEqual(probe.stepFrame(time: 1.6), .init(wantsMore: true, needsDraw: false))
        XCTAssertEqual(probe.steps, 3, "The animation goes on while hidden")
        probe.sightOverride = true
        probe.unchanged = true
        XCTAssertTrue(probe.stepFrame(time: 1.7).needsDraw, "Drawn once when it comes back")
    }

    func testLastFrameIsDrawnOutOfSight() throws {
        try requireMetal()
        let probe = makeProbe()
        probe.sightOverride = false
        _ = probe.stepFrame(time: 1)
        _ = probe.stepFrame(time: 2)
        probe.animating = false
        XCTAssertEqual(probe.stepFrame(time: 2.1), .init(wantsMore: false, needsDraw: true))
    }

    func testUnchangedContentIsDrawnOnlyOnRequest() throws {
        try requireMetal()
        let probe = makeProbe()
        probe.unchanged = true
        XCTAssertEqual(probe.stepFrame(time: 1), .init(wantsMore: true, needsDraw: false))
        probe.setNeedsRender()
        XCTAssertTrue(probe.stepFrame(time: 1.1).needsDraw)
    }
}
