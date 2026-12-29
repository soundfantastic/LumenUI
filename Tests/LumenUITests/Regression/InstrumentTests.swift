import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class InstrumentUpdateTests: XCTestCase {

    func testSameScaleNeedsNoRedraw() throws {
        try requireMetal()
        let piano = LumenPianoView(frame: .zero)
        piano.scale = [0, 2, 4]
        piano.root = 0
        piano.drawRequested = false
        piano.scale = [0, 2, 4]
        piano.root = 0
        XCTAssertFalse(piano.drawRequested)
        piano.root = 2
        XCTAssertTrue(piano.drawRequested)

        let board = LumenFretboardView(frame: .zero)
        board.scale = [0, 2, 4]
        board.root = 0
        board.drawRequested = false
        board.scale = [0, 2, 4]
        board.root = 0
        XCTAssertFalse(board.drawRequested)
        board.scale = [0, 3]
        XCTAssertTrue(board.drawRequested)
    }
}
