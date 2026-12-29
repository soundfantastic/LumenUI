import XCTest
import Metal
@testable import LumenUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif


@MainActor
final class SegmentedLightTests: XCTestCase {

    /// Red, green and blue of the track in the last segment, above its title.
    private func track(_ style: LumenStyle) throws -> [UInt8] {
        let view = LumenSegmentedView(frame: .zero)
        view.reduceMotion = true
        view.style = style
        view.titles = ["One", "Two", "Three"]
        let image = try view.renderOffscreen(size: CGSize(width: 300, height: 40))
        let offset = Int(Double(image.height) * 0.15) * image.bytesPerRow + Int(Double(image.width) * 0.83) * 4
        return [image.pixels[offset + 2], image.pixels[offset + 1], image.pixels[offset]]
    }

    func testTrackIsLightInALightStyle() throws {
        try requireMetal()
        for channel in try track(.light) { XCTAssertGreaterThan(channel, 215) }
        for channel in try track(.default) { XCTAssertLessThan(channel, 80) }
    }
}
