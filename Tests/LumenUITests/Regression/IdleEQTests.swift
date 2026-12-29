import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class IdleEQTests: XCTestCase {

    func testEQ() throws {
        try requireMetal()
        let source = LumenScopeSource()
        source.pushLevels([0.2, 0.9, 0.5])
        let eq = LumenEQView(frame: CGRect(x: 0, y: 0, width: 300, height: 150))
        eq.sightOverride = true
        eq.source = source
        XCTAssertTrue(eq.stepFrame(time: 1).needsDraw)
        XCTAssertEqual(settle(eq, from: 1.1, seconds: 0.5), .init(wantsMore: true, needsDraw: false))
        source.pushLevels([0.9, 0.2, 0.5])
        XCTAssertTrue(eq.stepFrame(time: 2).needsDraw)
        _ = settle(eq, from: 2.1, seconds: 0.5)
        eq.minFrequency = 30
        XCTAssertTrue(eq.stepFrame(time: 3).needsDraw)
        _ = settle(eq, from: 3.1, seconds: 0.5)
        eq.source = LumenScopeSource()
        XCTAssertTrue(eq.stepFrame(time: 4).needsDraw)
    }
}
