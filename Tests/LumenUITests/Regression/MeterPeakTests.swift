import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif


/// A meter shows the highest peak of all blocks since its last frame.
final class MeterPeakTests: XCTestCase {

    func testHighestPeakSinceAVersion() {
        let source = LumenMeterSource()
        source.push(peaks: [0.1, 0.2], rms: [0.05, 0.06])
        let start = source.snapshot().version
        source.push(peaks: [1.2, 0.1], rms: [0.5, 0.05])
        source.push(peaks: [0.3, 0.4], rms: [0.1, 0.2])
        for reader in 1...2 {
            let seen = source.snapshot(ifNewerThan: start)
            XCTAssertEqual(seen?.peaks, [1.2, 0.4], "Reader \(reader)")
            XCTAssertEqual(seen?.rms, [0.1, 0.2], "RMS is that of the latest block")
        }
        XCTAssertEqual(source.snapshot().peaks, [0.3, 0.4], "snapshot() is the latest block")
        XCTAssertNil(source.snapshot(ifNewerThan: start + 2))
        XCTAssertEqual(source.snapshot(ifNewerThan: start + 1)?.peaks, [0.3, 0.4])
    }

    func testANewReaderSeesOnlyTheLatestBlock() {
        let source = LumenMeterSource()
        source.push(peaks: [1.5])
        source.push(peaks: [0.2])
        XCTAssertEqual(source.snapshot(ifNewerThan: -1)?.peaks, [0.2])
    }

    func testManyBlocks() {
        let source = LumenMeterSource()
        source.push(peaks: [0.9])
        for _ in 0..<1000 { source.push(peaks: [0.1]) }
        source.push(peaks: [0.7])
        for _ in 0..<100 { source.push(peaks: [0.1]) }
        XCTAssertEqual(source.snapshot(ifNewerThan: 0)?.peaks, [0.7], "The last 256 blocks are kept")
    }

    /// A clip between two frames lights every meter on the source.
    @MainActor
    func testShortClipIsShownByEveryMeter() throws {
        try requireMetal()
        let source = LumenMeterSource()
        source.push(peaks: [0.1])
        let meters = (0..<2).map { _ in LumenMeterView(frame: CGRect(x: 0, y: 0, width: 30, height: 200)) }
        for meter in meters {
            meter.sightOverride = true
            meter.source = source
            _ = meter.stepFrame(time: 1)
            XCTAssertFalse(meter.isClipping)
        }
        source.push(peaks: [1.2])
        source.push(peaks: [0.1])
        for meter in meters {
            _ = meter.stepFrame(time: 1.02)
            XCTAssertTrue(meter.isClipping)
        }
    }
}
