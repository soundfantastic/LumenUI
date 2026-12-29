import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class IdleMeterTests: XCTestCase {

    func testMeter() throws {
        try requireMetal()
        let source = LumenMeterSource()
        source.push(peaks: [0.5], rms: [0.2])
        let meter = LumenMeterView(frame: CGRect(x: 0, y: 0, width: 30, height: 200))
        meter.sightOverride = true
        meter.source = source
        XCTAssertTrue(meter.stepFrame(time: 1).needsDraw)
        XCTAssertEqual(settle(meter, from: 1.1, seconds: 1), .init(wantsMore: true, needsDraw: false), "Steady level")

        source.push(peaks: [0.01], rms: [0.005])
        XCTAssertTrue(meter.stepFrame(time: 3).needsDraw)
        XCTAssertTrue(settle(meter, from: 3.1, seconds: 0.5).needsDraw, "Still falling")
        XCTAssertFalse(settle(meter, from: 3.7, seconds: 10).needsDraw)

        meter.warningDecibels = -20
        XCTAssertTrue(meter.stepFrame(time: 20).needsDraw)
    }

    /// A clip is reported even while nobody sees the meter.
    func testClipOutOfSight() throws {
        try requireMetal()
        let source = LumenMeterSource()
        let meter = LumenMeterView(frame: CGRect(x: 0, y: 0, width: 30, height: 200))
        meter.source = source
        meter.sightOverride = false
        var clips = 0
        meter.onClipChange = { if $0 { clips += 1 } }
        _ = meter.stepFrame(time: 1)
        XCTAssertFalse(meter.stepFrame(time: 2).needsDraw)
        source.push(peaks: [1.2])
        XCTAssertFalse(meter.stepFrame(time: 2.1).needsDraw)
        XCTAssertEqual(clips, 1)
    }
}
