import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

final class ScopeSourceTests: XCTestCase {

    func testPointerPushNeverWaits() {
        let source = LumenScopeSource()
        let samples: [Float] = [0.1, 0.2, 0.3]
        source.lock.lock()
        samples.withUnsafeBufferPointer {
            XCTAssertFalse(source.pushSpectrum($0, sampleRate: 48_000))
            XCTAssertFalse(source.pushWaveform($0))
        }
        source.lock.unlock()
        XCTAssertEqual(source.snapshot().version, 0, "A skipped block changes nothing")
        samples.withUnsafeBufferPointer {
            XCTAssertTrue(source.pushSpectrum($0, sampleRate: 44_100))
            XCTAssertTrue(source.pushWaveform($0))
        }
        let snapshot = source.snapshot()
        XCTAssertEqual(snapshot.spectrum, samples)
        XCTAssertEqual(snapshot.waveform, samples)
        XCTAssertEqual(snapshot.sampleRate, 44_100)
        XCTAssertEqual(snapshot.version, 2)
    }

    func testBlocksOfAnySize() {
        let source = LumenScopeSource(capacity: 4)
        source.pushWaveform([1, 2, 3, 4])
        source.pushWaveform([5, 6])
        XCTAssertEqual(source.snapshot().waveform, [5, 6], "Shorter blocks leave nothing behind")
        let long = (0..<10_000).map { Float($0) }
        source.pushWaveform(long)
        XCTAssertEqual(source.snapshot().waveform, long)
        source.pushWaveform([])
        XCTAssertEqual(source.snapshot().waveform, [])
    }

    func testLevelsAndSpectrumReplaceEachOther() {
        let source = LumenScopeSource()
        source.pushLevels([0.5, 1])
        XCTAssertEqual(source.snapshot().levels, [0.5, 1])
        source.pushSpectrum([0.1], sampleRate: 48_000)
        XCTAssertNil(source.snapshot().levels)
    }

    func testSnapshotOnlyWhenNewer() {
        let source = LumenScopeSource()
        XCTAssertNotNil(source.snapshot(ifNewerThan: -1))
        XCTAssertNil(source.snapshot(ifNewerThan: 0))
        source.pushWaveform([1])
        XCTAssertEqual(source.snapshot(ifNewerThan: 0)?.version, 1)
        XCTAssertNil(source.snapshot(ifNewerThan: 1))
    }

    func testManyThreads() {
        let source = LumenScopeSource(capacity: 512)
        DispatchQueue.concurrentPerform(iterations: 2000) { i in
            if i % 2 == 0 {
                let block = [Float](repeating: Float(i), count: 256 + i % 512)
                block.withUnsafeBufferPointer { _ = source.pushWaveform($0) }
            } else {
                let waveform = source.snapshot().waveform
                XCTAssertTrue(waveform.allSatisfy { $0 == waveform.first }, "Torn block")
            }
        }
    }
}
