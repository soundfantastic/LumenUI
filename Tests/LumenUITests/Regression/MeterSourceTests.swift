import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

final class MeterSourceTests: XCTestCase {

    func testChannelData() {
        let source = LumenMeterSource()
        let a = UnsafeMutablePointer<Float>.allocate(capacity: 4)
        let b = UnsafeMutablePointer<Float>.allocate(capacity: 4)
        a.initialize(from: [0.5, -1, 0.5, -0.5], count: 4)
        b.initialize(from: [0.25, 0.25, 0.25, 0.25], count: 4)
        let channels = UnsafeMutablePointer<UnsafeMutablePointer<Float>>.allocate(capacity: 2)
        channels.initialize(to: a)
        (channels + 1).initialize(to: b)
        defer { a.deallocate(); b.deallocate(); channels.deallocate() }

        XCTAssertTrue(source.push(channelData: channels, channelCount: 2, frameCount: 4))
        let snapshot = source.snapshot()
        XCTAssertEqual(snapshot.peaks, [1, 0.25])
        XCTAssertEqual(snapshot.rms?.first ?? 0, Float(0.4375).squareRoot(), accuracy: 1e-6)
        XCTAssertEqual(snapshot.rms?.last ?? 0, 0.25, accuracy: 1e-6)

        source.lock.lock()
        XCTAssertFalse(source.push(channelData: channels, channelCount: 2, frameCount: 4))
        XCTAssertFalse(source.push(channels: [UnsafeBufferPointer(start: a, count: 4)]))
        source.lock.unlock()
        XCTAssertEqual(source.snapshot().version, 1)

        XCTAssertTrue(source.push(channelData: channels, channelCount: 2, frameCount: 0))
        XCTAssertEqual(source.snapshot().peaks, [0, 0])
    }

    func testArraysAndVersions() {
        let source = LumenMeterSource()
        source.push(peaks: [0.5, 0.4, 0.3], rms: [0.2])
        XCTAssertEqual(source.snapshot().peaks, [0.5, 0.4, 0.3])
        XCTAssertEqual(source.snapshot().rms, [0.2])
        source.push(peaks: (0..<12).map { Float($0) })
        XCTAssertEqual(source.snapshot().peaks, (0..<8).map { Float($0) }, "Up to 8 channels")
        XCTAssertNil(source.snapshot().rms)
        XCTAssertNil(source.snapshot(ifNewerThan: 2))
        XCTAssertNotNil(source.snapshot(ifNewerThan: 1))
    }
}
