import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif


@MainActor
final class EQRangeTests: XCTestCase {

    /// The spectrum follows a new frequency range even when no audio arrives.
    func testSpectrumFollowsTheRange() throws {
        try requireMetal()
        let bins = (0..<512).map { i in Float(0.5 * exp(-Double(i) / 60)) }
        func make(_ maximum: Double) -> (LumenEQView, LumenScopeSource) {
            let source = LumenScopeSource()
            let view = LumenEQView(frame: CGRect(x: 0, y: 0, width: 300, height: 150))
            view.reduceMotion = true
            view.sightOverride = true
            view.maxFrequency = maximum
            view.source = source
            for i in 0..<80 {
                source.pushSpectrum(bins, sampleRate: 48_000)
                _ = view.stepFrame(time: 1 + Double(i) / 60)
            }
            return (view, source)
        }
        let size = CGSize(width: 300, height: 150)
        let expected = try make(5000).0.renderOffscreen(size: size, time: 10)
        let (view, source) = make(20_000)
        view.maxFrequency = 5000
        let changed = try view.renderOffscreen(size: size, time: 10)
        withExtendedLifetime(source) {}
        let different = zip(expected.pixels, changed.pixels).filter { abs(Int($0) - Int($1)) > 6 }.count
        XCTAssertLessThan(different, expected.pixels.count / 200)
    }
}
