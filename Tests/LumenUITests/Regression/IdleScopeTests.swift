import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A live view without new data asks for frames but does not draw them.
@MainActor
func settle(_ view: LumenControlView, from start: CFTimeInterval, seconds: Double) -> LumenMetalView.FrameStep {
    var step = LumenMetalView.FrameStep(wantsMore: false, needsDraw: true)
    for i in 0..<Int(seconds * 60) {
        step = view.stepFrame(time: start + Double(i) / 60)
        view.drawRequested = false
    }
    return step
}

@MainActor
final class IdleScopeTests: XCTestCase {

    private func makeScope(_ source: LumenScopeSource) -> LumenScopeView {
        let scope = LumenScopeView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        scope.sightOverride = true
        scope.source = source
        return scope
    }

    func testBars() throws {
        try requireMetal()
        let source = LumenScopeSource()
        source.pushLevels([0.2, 0.9, 0.5])
        let scope = makeScope(source)
        XCTAssertTrue(scope.stepFrame(time: 1).needsDraw)
        XCTAssertEqual(settle(scope, from: 1.1, seconds: 8), .init(wantsMore: true, needsDraw: false))

        source.pushLevels([0.9, 0.2, 0.5])
        XCTAssertTrue(scope.stepFrame(time: 10).needsDraw, "New data is drawn at once")
        XCTAssertTrue(settle(scope, from: 10.1, seconds: 0.2).needsDraw, "Bars are still falling")
        XCTAssertFalse(settle(scope, from: 10.4, seconds: 8).needsDraw)

        scope.bandCount = 12
        XCTAssertTrue(scope.stepFrame(time: 20).needsDraw)
        XCTAssertFalse(settle(scope, from: 20.1, seconds: 8).needsDraw)
        scope.showsPeaks = false
        XCTAssertTrue(scope.stepFrame(time: 30).needsDraw)
    }

    func testWaveform() throws {
        try requireMetal()
        let source = LumenScopeSource()
        source.pushWaveform([0, 1, 0, -1])
        let scope = makeScope(source)
        scope.mode = .waveform
        XCTAssertTrue(scope.stepFrame(time: 1).needsDraw)
        XCTAssertEqual(settle(scope, from: 1.1, seconds: 0.5), .init(wantsMore: true, needsDraw: false))
        source.pushWaveform([0, 0.5, 0, -0.5])
        XCTAssertTrue(scope.stepFrame(time: 2).needsDraw)
    }

    func testAnotherSourceIsShown() throws {
        try requireMetal()
        let first = LumenScopeSource(), second = LumenScopeSource()
        first.pushLevels([0.1])
        second.pushLevels([0.9])
        let scope = makeScope(first)
        scope.reduceMotion = true
        _ = settle(scope, from: 1, seconds: 4)
        let low = try scope.renderOffscreen(size: CGSize(width: 200, height: 100), time: 6)
        scope.source = second
        let high = try scope.renderOffscreen(size: CGSize(width: 200, height: 100), time: 20)
        XCTAssertNotEqual(low.pixels, high.pixels)
    }
}
