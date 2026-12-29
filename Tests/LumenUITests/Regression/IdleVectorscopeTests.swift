import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class IdleVectorscopeTests: XCTestCase {

    func testVectorscope() throws {
        try requireMetal()
        let source = LumenStereoSource()
        let view = LumenVectorscopeView(frame: CGRect(x: 0, y: 0, width: 220, height: 240))
        view.sightOverride = true
        view.source = source
        source.push(left: [0.5, 0.4], right: [0.5, 0.3])
        XCTAssertTrue(view.stepFrame(time: 1).needsDraw)
        XCTAssertTrue(settle(view, from: 1.1, seconds: 0.5).needsDraw, "The trace is fading")
        XCTAssertEqual(settle(view, from: 1.7, seconds: 3), .init(wantsMore: true, needsDraw: false))
        source.push(left: [0.5, 0.4], right: [-0.5, 0.3])
        XCTAssertTrue(view.stepFrame(time: 6).needsDraw)
    }
}
