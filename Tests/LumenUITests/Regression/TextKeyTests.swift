import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
final class TextKeyTests: XCTestCase {

    private var drawn: Int { LumenGlyphCache.shared.masksDrawn }

    func testCanvasIsRedrawnOnlyWhenItChanges() throws {
        try requireMetal()
        let mask = LumenTextMask()
        let size = CGSize(width: 100, height: 40)
        func update(_ texts: [String], _ x: CGFloat) {
            mask.update(texts: texts, centers: [CGPoint(x: x, y: 20), CGPoint(x: 70, y: 20)],
                        canvasSize: size, fontSize: 10, scale: 2)
        }
        var before = drawn
        update(["a", "b"], 20)
        XCTAssertEqual(drawn, before + 1)
        update(["a", "b"], 20)
        XCTAssertEqual(drawn, before + 1, "Nothing changed")
        update(["a", "c"], 20)
        XCTAssertEqual(drawn, before + 2, "Text changed")
        update(["a", "c"], 21)
        XCTAssertEqual(drawn, before + 3, "Position changed")
        before = drawn
        mask.weight = 0.5
        update(["a", "c"], 21)
        XCTAssertEqual(drawn, before + 1, "Weight changed")
        mask.update(text: "a", fontSize: 10, scale: 2)
        update(["a", "c"], 21)
        XCTAssertEqual(drawn, before + 3, "A single line in between replaces the canvas")
    }

    func testAtlasIsRedrawnOnlyWhenItChanges() throws {
        try requireMetal()
        let atlas = LumenTextAtlas()
        let before = drawn
        atlas.update(texts: ["One", "Two"], fontSize: 12, scale: 2)
        atlas.update(texts: ["One", "Two"], fontSize: 12, scale: 2)
        XCTAssertEqual(drawn, before + 1)
        atlas.update(texts: ["One", "Two"], fontSize: 12, scale: 3)
        XCTAssertEqual(drawn, before + 2)
    }

    func testIconAtlasKeepsItsTexture() throws {
        try requireMetal()
        let atlas = LumenIconAtlas()
        atlas.update(symbols: ["heart", "star"], cellSize: 20, scale: 2)
        let first = atlas.texture
        XCTAssertNotNil(first)
        atlas.update(symbols: ["heart", "star"], cellSize: 20, scale: 2)
        XCTAssertTrue(atlas.texture === first)
        atlas.update(symbols: ["star"], cellSize: 20, scale: 2)
        XCTAssertFalse(atlas.texture === first)
        XCTAssertEqual(atlas.cellCount, 1)
    }
}
